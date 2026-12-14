import 'dart:async';

import 'package:flutter/foundation.dart';

import '../gemini/client.dart';
import '../l10n.dart';

/// Ricerca sul web con l'agente: avvia e attende il risultato (markdown).
Future<String> runResearch(GeminiClient client, String question, {bool deep = false}) async {
  final id = await client.startResearch(question, deep: deep);
  final limit = DateTime.now().add(Duration(minutes: deep ? 10 : 2));
  while (DateTime.now().isBefore(limit)) {
    await Future<void>.delayed(const Duration(seconds: 3));
    final research = await client.research(id);
    if (research.status == 'in_progress') continue;
    if (research.text.isEmpty) break;
    return research.text;
  }
  throw AppException(
    tr('La ricerca non ha dato risultati. Riprova.', 'The search returned no results. Try again.'),
  );
}

/// Ricerca avviata dalla schermata; prosegue anche se si cambia sezione.
class WebResearch extends ChangeNotifier {
  String question = '';
  String answer = '';
  String error = '';
  bool busy = false;

  Future<void> run(GeminiClient client, String question, {required bool deep}) async {
    if (busy) return;
    busy = true;
    this.question = question;
    answer = error = '';
    notifyListeners();
    try {
      answer = await runResearch(client, question, deep: deep);
    } catch (e) {
      error = '$e';
    }
    busy = false;
    notifyListeners();
  }
}
