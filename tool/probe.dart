// Prova reale dei modelli con la tua chiave. Ogni gruppo consuma poche richieste.
//   GEMINI_API_KEY=... dart run tool/probe.dart [text decision embed live tts transcribe agent]
import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:ripasso/gemini/client.dart';
import 'package:ripasso/gemini/live.dart';
import 'package:ripasso/gemini/models.dart';

Future<void> check(String label, Future<String> Function() run) async {
  final watch = Stopwatch()..start();
  try {
    final result = (await run()).replaceAll('\n', ' ');
    final short = result.length > 160 ? '${result.substring(0, 160)}…' : result;
    stdout.writeln('OK  $label (${watch.elapsedMilliseconds} ms) $short');
  } catch (e) {
    stdout.writeln('NO  $label (${watch.elapsedMilliseconds} ms) $e');
  }
}

/// Apre una sessione, invia ciò che serve e raccoglie il primo turno.
Future<String> turn(
  String key,
  String model,
  Map<String, dynamic> setup,
  Future<void> Function(LiveSession) send,
) async {
  final session = LiveSession(key, [model], setup);
  final log = <String>[];
  final said = StringBuffer(), heard = StringBuffer();
  final done = Completer<void>();
  var audio = 0;
  void finish() {
    if (!done.isCompleted) done.complete();
  }

  session.events.listen((e) {
    switch (e) {
      case UserText(:final text, interim: false):
        heard.write(text);
        if (setup == transcriptionSetup) Timer(const Duration(seconds: 3), finish);
      case ModelText(:final text):
        said.write(text);
      case ModelAudio(:final bytes):
        audio += bytes.length;
      case ToolCall():
        log.add('strumento ${e.name} ${jsonEncode(e.args)}');
        session.respond(e, {'risultato': 'Scoperte tre possibili esolune.'});
      case TurnComplete():
        if (said.isNotEmpty || audio > 0) finish();
      default:
    }
  });
  try {
    await session.connect();
    await send(session);
    await done.future.timeout(
      const Duration(seconds: 45),
      onTimeout: () {
        log.add('tempo scaduto');
      },
    );
  } finally {
    await session.close();
  }
  final result = '${log.join('; ')} audio=$audio byte testo="$said$heard"';
  if (audio == 0 && heard.isEmpty) throw result;
  return result;
}

Future<void> main(List<String> args) async {
  final key = Platform.environment['GEMINI_API_KEY'];
  if (key == null) {
    stderr.writeln('Imposta GEMINI_API_KEY.');
    exit(64);
  }
  final client = GeminiClient(key);
  bool wants(String group) => args.isEmpty || args.contains(group);

  const schema = {
    'type': 'OBJECT',
    'properties': {
      'carte': {
        'type': 'ARRAY',
        'items': {
          'type': 'OBJECT',
          'properties': {
            'domanda': {'type': 'STRING'},
            'risposta': {'type': 'STRING'},
          },
          'required': ['domanda', 'risposta'],
        },
      },
    },
    'required': ['carte'],
  };
  const png =
      'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mP8z8DwHwAFBQIAX8jx0gAAAABJRU5ErkJggg==';

  if (wants('text')) {
    for (final model in {...Models.study, ...Models.deep, ...Models.vision}) {
      await check(
        model,
        () => client.generate(
          [model],
          'Una flashcard sulla fotosintesi.',
          schema: schema,
          files: Models.vision.contains(model)
              ? [(mimeType: 'image/png', bytes: base64Decode(png))]
              : const [],
        ),
      );
    }
  }
  if (wants('decision')) {
    await check(
      Models.decision,
      () async => jsonEncode(
        await client.decide(
          'Domanda: In che anno cadde l\'Impero romano d\'Occidente?\n'
          'Risposta di riferimento: 476 d.C.\nRisposta dello studente: nel quattrocentosettantasei',
          {
            'corretta': {'type': 'noul', 'instructions': 'La risposta dello studente è corretta?'},
            'voto': {
              'type': 'score',
              'instructions': 'Valuta la risposta dello studente.',
              'criteria': ['errata', 'parziale', 'completa'],
            },
          },
        ),
      ),
    );
  }
  if (wants('embed')) {
    await check(Models.embedding, () async => '${(await client.embed('ciao')).length} valori');
  }

  Uint8List? speech;
  if (wants('tts') || wants('transcribe')) {
    for (final model in Models.tts) {
      if (speech != null && !wants('tts')) break;
      await check(model, () async {
        speech = await client.speak(
          'La mitosi è il processo con cui una cellula si divide in due cellule identiche.',
          chain: [model],
        );
        return '${speech!.length} byte';
      });
    }
  }
  if (wants('transcribe') && speech != null) {
    for (final model in Models.transcribeFile) {
      await check(
        model,
        () => client.generate([model], '', files: [(mimeType: 'audio/wav', bytes: speech!)]),
      );
    }
    for (final model in Models.transcribeLive) {
      await check(
        model,
        () => turn(key, model, transcriptionSetup, (session) async {
          // PCM a 24 kHz dopo l'intestazione WAV, in blocchi da 100 ms, poi silenzio.
          for (var i = 44; i < speech!.length; i += 4800) {
            session.sendAudio(
              Uint8List.sublistView(speech!, i, (i + 4800).clamp(0, speech!.length)),
              rate: 24000,
            );
            await Future<void>.delayed(const Duration(milliseconds: 100));
          }
          session.endAudio();
        }),
      );
    }
  }
  if (wants('live')) {
    final setup = conversationSetup(
      'Sei un tutor. Rispondi in italiano. Per notizie o fatti recenti usa sempre cerca_sul_web.',
      functions: [webSearchFunction],
    );
    for (final model in Models.live) {
      await check(
        model,
        () => turn(key, model, setup, (session) async {
          session.sendText('Quali sono le ultime notizie sul telescopio James Webb?');
        }),
      );
    }
  }
  if (wants('agent')) {
    await check(Models.agent, () async {
      final id = await client.startResearch(
        'In due frasi: ultime notizie sul telescopio James Webb.',
      );
      for (var i = 0; i < 40; i++) {
        await Future<void>.delayed(const Duration(seconds: 6));
        final r = await client.research(id);
        if (r.status != 'in_progress') {
          return '${r.status}; ${r.text}';
        }
      }
      return 'ancora in corso: $id';
    });
  }
  client.close();
}
