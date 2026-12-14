/// Unica tabella compito → modelli. Il primo è il preferito, gli altri
/// subentrano se quota o servizio non sono disponibili.
abstract final class Models {
  static const study = ['gemini-3.5-flash-lite', 'gemini-3.1-flash-lite'];
  static const deep = ['gemini-4-hydrogen', 'gemini-3.8-flash', 'gemini-3.6-flash', ...study];
  static const vision = ['gemini-4-hydrogen', 'gemini-3.8-flash', 'gemini-3.6-flash', ...study];

  /// Prima lettura di foto e PDF: i modelli leggeri ragionano poco e sono rapidi.
  static const quickVision = [...study, 'gemini-3.6-flash', 'gemini-3.8-flash'];
  static const decision = 'gemini-decision-1';
  static const live = ['gemini-4-live', 'gemini-3.8-live'];
  static const transcribeLive = ['gemini-transcribe-live-1', 'gemini-3.5-transcribe-live'];
  static const transcribeFile = ['gemini-transcribe-1', 'gemini-3.5-transcribe'];

  /// Unico modo di cercare sul web gratis: l'agente include Google Search.
  static const agent = 'antigravity-preview-09-2026';
  static const agentQuick = 'gemini-3.5-flash-lite'; // circa 10 secondi
  static const agentDeep = 'gemini-3.6-flash';
  static const embedding = 'gemini-embedding-2';
  static const tts = [
    'gemini-3.8-flash-tts',
    'gemini-3.8-flash-lite-tts',
    'gemini-3.1-flash-tts-preview',
  ];
}
