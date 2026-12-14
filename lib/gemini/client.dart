import 'dart:async';
import 'dart:convert';
import 'dart:isolate';
import 'dart:typed_data';

import 'package:http/http.dart' as http;

import '../audio/wav.dart';
import 'models.dart';
import '../l10n.dart';

typedef Attachment = ({String mimeType, Uint8List bytes});
typedef Research = ({String status, String text});

/// Errore con un messaggio da mostrare a chi usa l'app.
class AppException implements Exception {
  AppException(this.message);

  final String message;

  @override
  String toString() => message;
}

class GeminiException extends AppException {
  GeminiException(super.message, [this.status]);

  final int? status;

  /// Errori per cui ha senso provare il modello successivo.
  bool get canFallback => const [403, 404, 429, 500, 502, 503, 504].contains(status);
}

/// Un file dentro la richiesta: diventa base64 solo quando la si codifica.
class _Inline {
  _Inline(this.bytes);

  final Uint8List bytes;

  String toJson() => base64Encode(bytes);
}

/// Codifica fuori dal thread dell'interfaccia, che con file grandi si fermerebbe.
Future<Uint8List> _encodeApart(Object body) => Isolate.run(() => utf8.encode(jsonEncode(body)));

class GeminiClient {
  GeminiClient(this.apiKey, {http.Client? httpClient}) : _http = httpClient ?? http.Client();

  final String apiKey;
  final http.Client _http;

  static const _base = 'https://generativelanguage.googleapis.com/v1beta';

  Future<Map<String, dynamic>> _send(
    String method,
    String path, [
    Object? body,
    Duration timeout = const Duration(seconds: 120),
  ]) async {
    final request = http.Request(method, Uri.parse('$_base/$path'))
      ..headers['x-goog-api-key'] = apiKey;
    if (body != null) {
      request.headers['content-type'] = 'application/json';
      request.bodyBytes = body is Uint8List ? body : utf8.encode(jsonEncode(body));
    }
    final http.Response response;
    try {
      response = await http.Response.fromStream(
        await _http.send(request).timeout(timeout),
      ).timeout(timeout);
    } on TimeoutException {
      throw GeminiException(
        tr('Il modello non ha risposto in tempo.', 'The model did not respond in time.'),
        504,
      );
    } on Exception {
      throw GeminiException(tr('Rete non raggiungibile.', 'Network unreachable.'), 503);
    }
    Object? json;
    try {
      json = jsonDecode(utf8.decode(response.bodyBytes));
    } on FormatException {
      json = null;
    }
    if (response.statusCode == 200 && json is Map<String, dynamic>) return json;
    throw GeminiException(_describe(response.statusCode, json), response.statusCode);
  }

  static String _describe(int status, Object? json) {
    final detail = json is Map && json['error'] is Map
        ? '${json['error']['message']}'
        : tr('risposta non valida', 'invalid response');
    if (status == 429) {
      return tr(
        'Quota gratuita esaurita per ora. Riprova più tardi.',
        'Free quota used up for now. Try again later.',
      );
    }
    if (status == 401 || detail.contains('API key')) {
      return tr('Chiave API non valida.', 'Invalid API key.');
    }
    return tr('Errore $status: $detail', 'Error $status: $detail');
  }

  Future<T> _withFallback<T>(List<String> chain, Future<T> Function(String model) call) async {
    for (var i = 0; ; i++) {
      try {
        return await call(chain[i]);
      } on GeminiException catch (e) {
        if (!e.canFallback || i == chain.length - 1) rethrow;
      }
    }
  }

  /// Testo (o JSON, se [schema] è dato) dal primo modello disponibile di [chain].
  Future<String> generate(
    List<String> chain,
    String prompt, {
    String? system,
    List<Attachment> files = const [],
    Map<String, dynamic>? schema,
    String? thinking,
  }) async {
    final body = <String, dynamic>{
      if (system != null)
        'systemInstruction': {
          'parts': [
            {'text': system},
          ],
        },
      'contents': [
        {
          'role': 'user',
          'parts': [
            for (final f in files)
              {
                'inlineData': {'mimeType': f.mimeType, 'data': _Inline(f.bytes)},
              },
            if (prompt.isNotEmpty) {'text': prompt},
          ],
        },
      ],
      if (schema != null || thinking != null)
        'generationConfig': {
          if (schema != null) ...{'responseMimeType': 'application/json', 'responseSchema': schema},
          if (thinking != null) 'thinkingConfig': {'thinkingLevel': thinking},
        },
    };
    final Object payload = files.isEmpty ? body : await _encodeApart(body);
    return _withFallback(chain, (model) async {
      // Con file grandi il solo invio può durare minuti.
      final json = await _send(
        'POST',
        'models/$model:generateContent',
        payload,
        Duration(seconds: files.isEmpty ? 120 : 600),
      );
      if (json['candidates']?[0]?['finishReason'] == 'MAX_TOKENS') {
        throw AppException(
          tr(
            'Materiale troppo lungo per una sola lettura: dividilo in parti.',
            'Material too long to read at once: split it into parts.',
          ),
        );
      }
      final parts = json['candidates']?[0]?['content']?['parts'] as List? ?? const [];
      final text = [
        for (final p in parts)
          if (p['thought'] != true && p['text'] != null) p['text'] as String,
      ].join();
      if (text.isEmpty) {
        throw GeminiException(
          tr('Il modello $model non ha prodotto testo.', 'Model $model produced no text.'),
          502,
        );
      }
      return text;
    });
  }

  /// Risposte calibrate dell'API Decisions, per chiave di domanda.
  Future<Map<String, dynamic>> decide(String input, Map<String, dynamic> questions) async {
    final json = await _send('POST', 'decisions', {
      'model': Models.decision,
      'input': input,
      'questions': questions,
    });
    return json['answers'] as Map<String, dynamic>;
  }

  Future<List<double>> embed(String text) async {
    final json = await _send('POST', 'models/${Models.embedding}:embedContent', {
      'content': {
        'parts': [
          {'text': text},
        ],
      },
      'outputDimensionality': 768,
    });
    return [for (final v in json['embedding']['values'] as List) (v as num).toDouble()];
  }

  /// Audio WAV della lettura di [text].
  Future<Uint8List> speak(String text, {List<String> chain = Models.tts}) {
    return _withFallback(chain, (model) async {
      final json = await _send('POST', 'interactions', {
        'model': model,
        'input': [
          {
            'type': 'user_input',
            'content': [
              {'type': 'text', 'text': text},
            ],
          },
        ],
        'response_format': {'type': 'audio'},
        'generation_config': {
          'speech_config': [
            {'voice': 'Kore'},
          ],
        },
      });
      for (final content in _contents(json)) {
        if (content['type'] != 'audio') continue;
        final audio = base64Decode(content['data'] as String);
        // Alcuni modelli restituiscono PCM a 24 kHz senza intestazione.
        final wav = audio.length > 4 && String.fromCharCodes(audio, 0, 4) == 'RIFF';
        return wav ? audio : wavFromPcm(audio, rate: 24000);
      }
      throw GeminiException(
        tr('Il modello $model non ha prodotto audio.', 'Model $model produced no audio.'),
        502,
      );
    });
  }

  /// Avvia una ricerca sul web in background e ne restituisce l'id.
  /// Le fonti sono link markdown dentro il testo del risultato.
  Future<String> startResearch(String question, {bool deep = false}) async {
    final json = await _send('POST', 'interactions', {
      'agent': Models.agent,
      'agent_config': {'type': 'antigravity', 'model': deep ? Models.agentDeep : Models.agentQuick},
      'input': tr(
        'Cerca sul web e rispondi in italiano citando le fonti con i link.\n\n$question',
        'Search the web and answer in English, citing sources with links.\n\n$question',
      ),
      'environment': 'remote',
      'background': true,
      'tools': [
        {'type': 'google_search'},
        {'type': 'url_context'},
      ],
    });
    return json['id'] as String;
  }

  Future<Research> research(String id) async {
    final json = await _send('GET', 'interactions/${Uri.encodeComponent(id)}');
    final text = [
      for (final content in _contents(json))
        if (content['type'] == 'text') content['text'] as String,
    ].join();
    return (status: json['status'] as String? ?? 'failed', text: text);
  }

  /// Contenuti prodotti dal modello in una risposta dell'API Interactions.
  static Iterable<Map> _contents(Map<String, dynamic> json) sync* {
    for (final step in json['steps'] as List? ?? const []) {
      if (step['type'] != 'model_output') continue;
      yield* (step['content'] as List? ?? const []).cast<Map>();
    }
  }

  void close() => _http.close();
}
