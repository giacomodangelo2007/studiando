import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'client.dart';
import '../l10n.dart';

sealed class LiveEvent {}

/// Parole dell'utente. Se [interim] è vero il testo è provvisorio.
class UserText extends LiveEvent {
  UserText(this.text, {this.interim = false});
  final String text;
  final bool interim;
}

class ModelText extends LiveEvent {
  ModelText(this.text);
  final String text;
}

/// PCM 16 bit mono a 24 kHz.
class ModelAudio extends LiveEvent {
  ModelAudio(this.bytes);
  final Uint8List bytes;
}

class ToolCall extends LiveEvent {
  ToolCall(this.id, this.name, this.args);
  final String id;
  final String name;
  final Map<String, dynamic> args;
}

class TurnComplete extends LiveEvent {}

class Interrupted extends LiveEvent {}

/// Stato del collegamento; [error] è valorizzato se la sessione è persa.
class Connection extends LiveEvent {
  Connection(this.online, [this.error]);
  final bool online;
  final GeminiException? error;
}

/// Sessione Live su WebSocket, con ripresa automatica se cade.
class LiveSession {
  LiveSession(this.apiKey, this.models, this.setup);

  final String apiKey;
  final List<String> models;

  /// Messaggio `setup` senza il campo `model`.
  final Map<String, dynamic> setup;

  static const _url =
      'wss://generativelanguage.googleapis.com/ws/'
      'google.ai.generativelanguage.v1beta.GenerativeService.BidiGenerateContent';

  final _events = StreamController<LiveEvent>.broadcast();
  WebSocket? _socket;
  String? _model;
  String? _handle;
  bool _closed = false;

  Stream<LiveEvent> get events => _events.stream;
  bool get online => _socket != null;

  /// Si collega al primo modello di [models] che accetta la sessione.
  Future<void> connect() async {
    GeminiException? last;
    for (final model in _model == null ? models : [_model!]) {
      try {
        await _open(model);
        _model = model;
        _emit(Connection(true));
        return;
      } on GeminiException catch (e) {
        last = e;
      }
    }
    throw last!;
  }

  Future<void> _open(String model) async {
    final ready = Completer<void>();
    final WebSocket socket;
    try {
      socket = await WebSocket.connect(
        _url,
        headers: {'x-goog-api-key': apiKey},
      ).timeout(const Duration(seconds: 15));
    } on Exception {
      throw GeminiException(tr('Rete non raggiungibile.', 'Network unreachable.'));
    }
    socket.listen(
      (data) {
        final message =
            jsonDecode(data is String ? data : utf8.decode(data as List<int>))
                as Map<String, dynamic>;
        if (message.containsKey('setupComplete')) {
          if (!ready.isCompleted) ready.complete();
        } else {
          _onMessage(message);
        }
      },
      onDone: () {
        if (!ready.isCompleted) {
          ready.completeError(
            GeminiException(
              tr(
                'Sessione rifiutata: ${socket.closeReason ?? socket.closeCode}',
                'Session refused: ${socket.closeReason ?? socket.closeCode}',
              ),
            ),
          );
        } else if (identical(socket, _socket)) {
          _reconnect();
        }
      },
      onError: (_) {},
    );
    socket.add(
      jsonEncode({
        'setup': {
          ...setup,
          'model': 'models/$model',
          if (_handle != null) 'sessionResumption': {'handle': _handle},
        },
      }),
    );
    try {
      await ready.future.timeout(const Duration(seconds: 15));
    } on TimeoutException {
      unawaited(socket.close());
      throw GeminiException(
        tr('Il modello $model non ha risposto.', 'Model $model did not respond.'),
      );
    }
    if (_closed) {
      unawaited(socket.close());
    } else {
      _socket = socket;
    }
  }

  Future<void> _reconnect() async {
    _socket = null;
    if (_closed) return;
    _emit(Connection(false));
    GeminiException? last;
    for (var attempt = 0; attempt < 6 && !_closed; attempt++) {
      await Future<void>.delayed(Duration(seconds: 1 << attempt));
      if (_closed) return;
      try {
        await connect();
        return;
      } on GeminiException catch (e) {
        last = e;
      }
    }
    if (!_closed) _emit(Connection(false, last));
  }

  void _onMessage(Map<String, dynamic> message) {
    final resumption = message['sessionResumptionUpdate'];
    if (resumption != null && resumption['resumable'] == true) {
      _handle = resumption['newHandle'] as String?;
    }
    for (final call in message['toolCall']?['functionCalls'] as List? ?? const []) {
      _emit(
        ToolCall(
          call['id'] as String,
          call['name'] as String,
          call['args'] as Map<String, dynamic>? ?? {},
        ),
      );
    }
    final content = message['serverContent'];
    if (content == null) return;
    if (content['interrupted'] == true) _emit(Interrupted());
    if (content['interimInputTranscription']?['text'] case final String text) {
      _emit(UserText(text, interim: true));
    }
    if (content['inputTranscription']?['text'] case final String text) _emit(UserText(text));
    if (content['outputTranscription']?['text'] case final String text) _emit(ModelText(text));
    for (final part in content['modelTurn']?['parts'] as List? ?? const []) {
      if (part['inlineData']?['data'] case final String data) {
        _emit(ModelAudio(base64Decode(data)));
      }
    }
    if (content['turnComplete'] == true) _emit(TurnComplete());
  }

  void _emit(LiveEvent event) {
    if (!_events.isClosed) _events.add(event);
  }

  void _send(Map<String, dynamic> message) => _socket?.add(jsonEncode(message));

  /// PCM 16 bit mono; se offline il blocco viene scartato.
  void sendAudio(Uint8List pcm, {int rate = 16000}) => _send({
    'realtimeInput': {
      'audio': {'data': base64Encode(pcm), 'mimeType': 'audio/pcm;rate=$rate'},
    },
  });

  void endAudio() => _send({
    'realtimeInput': {'audioStreamEnd': true},
  });

  void sendText(String text) => _send({
    'realtimeInput': {'text': text},
  });

  void respond(ToolCall call, Map<String, dynamic> response) => _send({
    'toolResponse': {
      'functionResponses': [
        {'id': call.id, 'name': call.name, 'response': response},
      ],
    },
  });

  Future<void> close() async {
    _closed = true;
    final socket = _socket;
    _socket = null;
    await socket?.close();
    await _events.close();
  }
}

/// `setup` per una conversazione vocale.
Map<String, dynamic> conversationSetup(
  String instructions, {
  List<Map<String, dynamic>> functions = const [],
}) => {
  'generationConfig': {
    'responseModalities': ['AUDIO'],
  },
  'systemInstruction': {
    'parts': [
      {'text': instructions},
    ],
  },
  if (functions.isNotEmpty)
    'tools': [
      {'functionDeclarations': functions},
    ],
  'inputAudioTranscription': <String, dynamic>{},
  'outputAudioTranscription': <String, dynamic>{},
  'contextWindowCompression': {'slidingWindow': <String, dynamic>{}},
  'sessionResumption': <String, dynamic>{},
};

/// Funzione con cui il modello vocale chiede una ricerca sul web.
Map<String, dynamic> get webSearchFunction => <String, dynamic>{
  'name': 'cerca_sul_web',
  'description': tr(
    'Cerca sul web informazioni aggiornate e restituisce un riassunto.',
    'Searches the web for up-to-date information and returns a summary.',
  ),
  'parameters': {
    'type': 'OBJECT',
    'properties': {
      'domanda': {'type': 'STRING'},
    },
    'required': ['domanda'],
  },
};

/// `setup` per la sola trascrizione.
Map<String, dynamic> get transcriptionSetup => <String, dynamic>{
  'generationConfig': {
    'responseModalities': ['TEXT'],
  },
  'inputAudioTranscription': {
    'languageCodes': [tr('it-IT', 'en-US')],
  },
};
