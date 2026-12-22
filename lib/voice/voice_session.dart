import 'dart:async';

import 'package:flutter/foundation.dart';

import '../app_state.dart';
import '../audio/screen.dart';
import '../data/library.dart';
import '../gemini/client.dart';
import '../gemini/live.dart';
import '../gemini/models.dart';
import '../study/research.dart';
import '../study/study_ai.dart';
import '../l10n.dart';

enum VoiceMode {
  interrogation,
  review,
  tutor;

  String get label => switch (this) {
    interrogation => tr('Interroga', 'Oral exam'),
    review => tr('Ripasso', 'Review'),
    tutor => 'Tutor',
  };
}

/// Conversazione a voce; vive oltre la schermata che la mostra.
class VoiceSession extends ChangeNotifier {
  List<Turn> turns = [];
  VoiceMode mode = VoiceMode.tutor;
  StudyDoc? doc;
  List<Flashcard> _cards = const [];
  StudyResult? outcome;
  bool active = false;
  bool busy = false;
  String status = '';

  LiveSession? _session;
  StreamSubscription<LiveEvent>? _events;
  StreamSubscription<Uint8List>? _audio;
  bool _newTurn = true;
  Chat? _chat;

  bool get canEvaluate =>
      !active && !busy && outcome == null && mode != VoiceMode.tutor && turns.any((t) => t.mine);

  Future<void> start(VoiceMode mode, StudyDoc? doc) async {
    if (active || busy) return;
    claimMic();
    this.mode = mode;
    this.doc = doc;
    turns = [];
    _chat = null;
    outcome = null;
    _newTurn = true;
    _set(tr('Collegamento…', 'Connecting…'), busy: true);
    try {
      final String instructions;
      switch (mode) {
        case VoiceMode.interrogation:
          instructions = interrogationInstructions(doc!);
        case VoiceMode.review:
          final due = doc!.dueCards(DateTime.now().toUtc());
          _cards = (due.isEmpty ? doc.cards : due).take(30).toList();
          if (_cards.isEmpty) {
            throw AppException(
              tr(
                'Questo materiale non ha ancora flashcard.',
                'This material has no flashcards yet.',
              ),
            );
          }
          instructions = reviewInstructions(_cards);
        case VoiceMode.tutor:
          instructions = tutorInstructions;
      }
      final session = _session = LiveSession(
        gemini.apiKey,
        Models.live,
        conversationSetup(
          instructions,
          functions: [if (mode == VoiceMode.tutor) webSearchFunction],
        ),
      );
      _events = session.events.listen(_onEvent);
      await session.connect();
      await mic.ensurePermission();
      await keepScreenOn(true);
      final stream = await mic.start(conversation: true);
      // Dopo il microfono: su iOS è lui a impostare la sessione audio.
      await player.init();
      _audio = stream.listen((chunk) {
        // Senza cuffie si manda silenzio mentre il modello parla, per non sentirsi da solo.
        final mute = !settings.headphones && player.speaking;
        session.sendAudio(mute ? Uint8List(chunk.length) : chunk);
      });
      active = true;
      _chat = Chat(mode == VoiceMode.tutor ? 'Tutor' : doc!.title, mode.label, turns);
      session.sendText(
        mode == VoiceMode.tutor ? tr('Ciao!', 'Hi!') : tr('Iniziamo.', "Let's start."),
      );
      _set(tr('In ascolto', 'Listening'), busy: false);
    } catch (e) {
      await _shutdown();
      _set('$e', busy: false);
    }
  }

  Future<void> stop() async {
    if (!active) return;
    await _shutdown();
    _set(tr('Conversazione terminata', 'Conversation ended'));
    _keep();
    if (canEvaluate) await evaluate();
  }

  Future<void> evaluate() async {
    final doc = this.doc!;
    _set(tr('Valuto le risposte…', 'Grading your answers…'), busy: true);
    try {
      final transcript = turns
          .map(
            (t) =>
                '${t.mine ? tr('Studente', 'Student') : tr('Professore', 'Teacher')}: ${t.text.trim()}',
          )
          .join('\n');
      final result = mode == VoiceMode.review
          ? await gradeReview(gemini, transcript, _cards)
          : await gradeInterrogation(gemini, transcript, doc);
      doc.results.insert(0, result);
      await library.save(doc);
      outcome = result;
      _set(tr('Valutazione salvata', 'Grade saved'), busy: false);
    } catch (e) {
      _set('$e', busy: false);
    }
  }

  Future<void> _shutdown() async {
    active = false;
    await _audio?.cancel();
    _audio = null;
    await mic.stop();
    await _events?.cancel();
    _events = null;
    await _session?.close();
    _session = null;
    await player.stop();
    await keepScreenOn(false);
  }

  void _set(String status, {bool? busy}) {
    this.status = status;
    this.busy = busy ?? this.busy;
    notifyListeners();
  }

  /// Salva la conversazione a ogni battuta, se chi studia ha detto qualcosa.
  void _keep() {
    final chat = _chat;
    if (chat == null || !chat.turns.any((t) => t.mine)) return;
    unawaited(
      library
          .saveChat(chat)
          .catchError(
            (Object e) => _set(tr('Conversazione non salvata: $e', 'Conversation not saved: $e')),
          ),
    );
  }

  void _say(String text, {required bool mine}) {
    if (_newTurn || turns.isEmpty || turns.last.mine != mine || turns.last.markdown) {
      turns.add(Turn(text, mine: mine));
    } else {
      turns.last.text += text;
    }
    _newTurn = false;
    notifyListeners();
  }

  void _onEvent(LiveEvent event) {
    switch (event) {
      case UserText(:final text, interim: false):
        _say(text, mine: true);
      case ModelText(:final text):
        _say(text, mine: false);
      case ModelAudio(:final bytes):
        player.add(bytes);
      case Interrupted():
        unawaited(player.stop());
        _newTurn = true;
        _keep();
      case TurnComplete():
        player.endTurn();
        _newTurn = true;
        _keep();
      case ToolCall():
        unawaited(_search(event));
      case Connection(:final online, :final error):
        if (error != null) {
          unawaited(stop());
        } else {
          _set(online ? tr('In ascolto', 'Listening') : tr('Riconnessione…', 'Reconnecting…'));
        }
      case UserText():
        break;
    }
  }

  Future<void> _search(ToolCall call) async {
    final question = call.args['domanda'] as String? ?? '';
    _set(tr('Cerco sul web…', 'Searching the web…'));
    Map<String, dynamic> response;
    try {
      final answer = await runResearch(gemini, question);
      turns.add(Turn(answer, mine: false, markdown: true));
      _keep();
      response = {'risultato': answer};
    } catch (e) {
      response = {'errore': '$e'};
    }
    _session?.respond(call, response);
    if (active) _set(tr('In ascolto', 'Listening'));
  }
}
