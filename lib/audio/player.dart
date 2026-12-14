import 'dart:typed_data';

import 'package:flutter_soloud/flutter_soloud.dart';

/// Riproduce la voce del modello (PCM a flusso) e le letture in WAV.
class Player {
  AudioSource? _stream;
  SoundHandle? _handle;
  AudioSource? _file;
  DateTime _until = DateTime(0);

  SoLoud get _engine => SoLoud.instance;

  Future<void> init() async {
    if (!_engine.isInitialized) await _engine.init();
  }

  /// Vero finché c'è voce in coda o appena riprodotta.
  bool get speaking => DateTime.now().isBefore(_until.add(const Duration(milliseconds: 400)));

  /// PCM 16 bit mono a 24 kHz.
  void add(Uint8List pcm) {
    var stream = _stream;
    final fresh = stream == null;
    stream ??= _stream = _engine.setBufferStream(
      bufferingType: BufferingType.released,
      bufferingTimeNeeds: 0.2,
      autoDispose: true,
    );
    _engine.addAudioDataStream(stream, pcm);
    if (fresh) _handle = _engine.play(stream);
    final now = DateTime.now();
    _until = (_until.isAfter(now) ? _until : now).add(Duration(milliseconds: pcm.length ~/ 48));
  }

  /// Fine del turno: il flusso si chiude da solo dopo l'ultimo campione.
  void endTurn() {
    final stream = _stream;
    if (stream != null) _engine.setDataIsEnded(stream);
    _stream = null;
  }

  Future<void> playWav(Uint8List wav) async {
    await init();
    await stop();
    _file = await _engine.loadMem('lettura.wav', wav);
    _handle = _engine.play(_file!);
  }

  Future<void> stop() async {
    if (!_engine.isInitialized) return;
    // Si azzera subito: l'audio che arriva durante l'attesa apre un flusso nuovo.
    final handle = _handle;
    final file = _file;
    _handle = null;
    _file = null;
    _stream = null;
    _until = DateTime(0);
    if (handle != null && _engine.getIsValidVoiceHandle(handle)) await _engine.stop(handle);
    if (file != null) await _engine.disposeSource(file);
  }
}
