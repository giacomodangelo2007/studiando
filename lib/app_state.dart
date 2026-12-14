/// Oggetti condivisi dall'app, creati all'avvio.
library;

import 'audio/mic.dart';
import 'audio/player.dart';
import 'data/library.dart';
import 'data/settings.dart';
import 'gemini/client.dart';
import 'study/research.dart';
import 'voice/lecture_recorder.dart';
import 'voice/voice_session.dart';
import 'l10n.dart';

late Library library;
final settings = Settings();
final mic = Mic();
final player = Player();
final voice = VoiceSession();
final recorder = LectureRecorder();
final webResearch = WebResearch();

GeminiClient? _client;

GeminiClient get gemini {
  if (settings.apiKey.isEmpty) {
    throw AppException(
      tr('Inserisci la chiave API nelle Impostazioni.', 'Enter your API key in Settings.'),
    );
  }
  if (_client?.apiKey != settings.apiKey) {
    _client?.close();
    _client = GeminiClient(settings.apiKey);
  }
  return _client!;
}

/// Il microfono serve una funzione alla volta.
void claimMic() {
  if (voice.active || voice.busy || recorder.active || recorder.busy || dictating) {
    throw AppException(
      tr(
        'Il microfono è già in uso: ferma prima l\'altra attività.',
        'The microphone is already in use: stop the other activity first.',
      ),
    );
  }
}

bool dictating = false;
