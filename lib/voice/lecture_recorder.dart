import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';

import '../app_state.dart';
import '../audio/screen.dart';
import '../audio/wav.dart';
import '../data/library.dart';
import '../gemini/client.dart';
import '../gemini/live.dart';
import '../gemini/models.dart';
import '../l10n.dart';

/// Un tratto di lezione: audio su disco e, in parallelo, trascrizione dal vivo.
class _Segment {
  _Segment(Directory dir, int index) : pcm = File('${dir.path}/${'$index'.padLeft(4, '0')}.pcm') {
    _sink = pcm.openWrite();
  }

  final File pcm;
  late final IOSink _sink;
  final text = StringBuffer();
  final _waiting = <Uint8List>[];
  LiveSession? _session;
  StreamSubscription<LiveEvent>? _events;
  Future<void>? _connecting;
  DateTime _lastText = DateTime.now();
  int bytes = 0;

  /// Vero se parte dell'audio non è passata dal vivo: va ritrascritta dal file.
  bool gap = false;

  void listen(void Function(String preview) onText) {
    _connecting = () async {
      try {
        final session = _session = LiveSession(
          gemini.apiKey,
          Models.transcribeLive,
          transcriptionSetup,
        );
        _events = session.events.listen((event) {
          switch (event) {
            case UserText(:final text, :final interim):
              _lastText = DateTime.now();
              if (!interim) this.text.write('${text.trim()} ');
              onText(interim ? text : '');
            case Connection(online: false):
              gap = true;
            default:
          }
        });
        await session.connect();
        _waiting.forEach(session.sendAudio);
      } on AppException {
        gap = true;
      }
      _waiting.clear();
      _connecting = null;
    }();
  }

  void add(Uint8List chunk) {
    _sink.add(chunk);
    bytes += chunk.length;
    if (_connecting != null) {
      _waiting.add(chunk);
    } else if (_session?.online ?? false) {
      _session!.sendAudio(chunk);
    } else {
      gap = true;
    }
  }

  /// Chiude il file e attende le ultime parole (silenzio di 3 s, al massimo 15).
  Future<void> close() async {
    await _sink.close();
    await _connecting;
    if (_session?.online ?? false) {
      _session!.endAudio();
      _lastText = DateTime.now();
      final deadline = DateTime.now().add(const Duration(seconds: 15));
      while (DateTime.now().isBefore(deadline) &&
          DateTime.now().difference(_lastText) < const Duration(seconds: 3)) {
        await Future<void>.delayed(const Duration(milliseconds: 250));
      }
    }
    await _events?.cancel();
    await _session?.close();
  }
}

/// Registrazione di una lezione; continua anche nelle altre schermate dell'app.
class LectureRecorder extends ChangeNotifier {
  static const _rate = 16000 * 2; // byte al secondo
  static const _segmentBytes = _rate * 60 * 5;

  StudyDoc? doc;
  bool active = false;
  bool busy = false;
  String preview = '';
  String status = '';

  StreamSubscription<Uint8List>? _audio;
  _Segment? _segment;
  Future<void> _finishing = Future.value();
  int _index = 0;
  int _bytes = 0;

  Duration get elapsed => Duration(seconds: _bytes ~/ _rate);

  Directory _dir(StudyDoc doc) => library.folder('lectures/${doc.id}');

  /// Audio rimasto senza trascrizione (rete assente o app chiusa).
  bool pending(StudyDoc doc) {
    final dir = _dir(doc);
    if ((active || busy) && this.doc?.id == doc.id || !dir.existsSync()) return false;
    return dir.listSync().any(
      (f) => f.path.endsWith('.pcm') && !File(_textPath(f.path)).existsSync(),
    );
  }

  static String _textPath(String pcm) => '${pcm.substring(0, pcm.length - 4)}.txt';

  Future<void> start(String title, String subject) async {
    if (active || busy) return;
    claimMic();
    gemini; // fallisce subito se manca la chiave
    busy = true;
    final lecture = StudyDoc(title: title, subject: subject);
    try {
      await _dir(lecture).create(recursive: true);
      await mic.ensurePermission();
      await keepScreenOn(true);
      final stream = await mic.start(conversation: false);
      await library.save(lecture);
      doc = lecture;
      _index = 0;
      _bytes = 0;
      preview = '';
      status = tr('Registrazione in corso', 'Recording');
      active = true;
      _segment = _open();
      _audio = stream.listen(_onAudio);
    } catch (_) {
      await keepScreenOn(false);
      rethrow;
    } finally {
      busy = false;
      notifyListeners();
    }
  }

  _Segment _open() {
    final lecture = doc!;
    return _Segment(_dir(lecture), _index++)..listen((interim) {
      preview = interim;
      notifyListeners();
    });
  }

  void _onAudio(Uint8List chunk) {
    final segment = _segment!..add(chunk);
    final second = _bytes ~/ _rate;
    _bytes += chunk.length;
    if (segment.bytes >= _segmentBytes) {
      _segment = _open();
      _enqueue(segment);
    }
    if (_bytes ~/ _rate != second) notifyListeners();
  }

  /// Le chiusure avvengono una alla volta, senza fermare la registrazione.
  void _enqueue(_Segment segment) {
    final lecture = doc!;
    _finishing = _finishing.then((_) async {
      try {
        await segment.close();
        final text = segment.text.toString().trim();
        if (!segment.gap && text.isNotEmpty) {
          await _keep(segment.pcm, text);
        } else {
          await _transcribe(segment.pcm);
        }
        await _rebuild(lecture);
      } catch (e) {
        status = tr(
          'Un tratto verrà recuperato più tardi: $e',
          'A part will be recovered later: $e',
        );
        notifyListeners();
      }
    });
  }

  Future<void> stop() async {
    if (!active) return;
    active = false;
    busy = true;
    status = tr('Completo la trascrizione…', 'Finishing the transcription…');
    notifyListeners();
    await _audio?.cancel();
    await mic.stop();
    _enqueue(_segment!);
    _segment = null;
    await _finishing;
    await keepScreenOn(false);
    busy = false;
    preview = '';
    status = pending(doc!)
        ? tr('Salvata, con tratti da recuperare', 'Saved, with parts to recover')
        : tr('Lezione salvata', 'Lecture saved');
    notifyListeners();
  }

  /// Trascrive dai file i tratti mancanti di una lezione.
  Future<void> recover(StudyDoc lecture) async {
    final files = await _dir(lecture).list().where((f) => f.path.endsWith('.pcm')).toList();
    for (final file in files) {
      if (!File(_textPath(file.path)).existsSync()) await _transcribe(File(file.path));
    }
    await _rebuild(lecture);
    notifyListeners();
  }

  Future<void> _transcribe(File pcm) async {
    final audio = await pcm.readAsBytes();
    var text = '';
    // Meno di mezzo secondo non contiene parole.
    if (audio.length >= _rate ~/ 2) {
      try {
        text = await gemini.generate(
          Models.transcribeFile,
          '',
          files: [(mimeType: 'audio/wav', bytes: wavFromPcm(audio))],
        );
      } on GeminiException catch (e) {
        if (e.status != 502) rethrow; // 502: nessun parlato riconosciuto
      }
    }
    await _keep(pcm, text);
  }

  Future<void> _keep(File pcm, String text) async {
    await File(_textPath(pcm.path)).writeAsString(text, flush: true);
    if (!settings.keepAudio) await pcm.delete();
  }

  /// Il testo del materiale è l'unione dei tratti, in ordine.
  Future<void> _rebuild(StudyDoc lecture) async {
    final files = await _dir(lecture).list().where((f) => f.path.endsWith('.txt')).toList();
    files.sort((a, b) => a.path.compareTo(b.path));
    final parts = [for (final f in files) await File(f.path).readAsString()];
    lecture.text = parts.where((p) => p.isNotEmpty).join('\n\n');
    await library.save(lecture);
  }
}
