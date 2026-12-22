import 'dart:io';
import 'dart:typed_data';

import 'package:record/record.dart';

import '../gemini/client.dart';
import '../l10n.dart';

/// Microfono: blocchi PCM 16 kHz mono.
class Mic {
  AudioRecorder? _recorder;

  Future<void> ensurePermission() async {
    if (!await (_recorder ??= AudioRecorder()).hasPermission()) {
      throw AppException(tr('Permesso del microfono negato.', 'Microphone permission denied.'));
    }
  }

  /// [conversation] attiva la pulizia del segnale per parlare da vicino; per le
  /// lezioni resta spenta, altrimenti attenua le voci lontane.
  Future<Stream<Uint8List>> start({required bool conversation}) async {
    await ensurePermission();
    return _recorder!.startStream(
      RecordConfig(
        encoder: AudioEncoder.pcm16bits,
        sampleRate: 16000,
        numChannels: 1,
        // Su iOS il guadagno automatico accende l'elaborazione vocale, che
        // attenua le voci lontane: per le lezioni resta spento.
        autoGain: conversation || !Platform.isIOS,
        echoCancel: conversation,
        noiseSuppress: conversation,
        streamBufferSize: 3200,
        audioInterruption: AudioInterruptionMode.pauseResume,
        androidConfig: AndroidRecordConfig(
          audioSource: conversation
              ? AndroidAudioSource.voiceCommunication
              : AndroidAudioSource.voiceRecognition,
        ),
      ),
    );
  }

  Future<void> stop() async => _recorder?.stop();
}
