/// Data d'esame, piano di studio e progressi: calcoli sul dispositivo, senza modello.
library;

import '../data/library.dart';
import '../l10n.dart';

/// Giorni di calendario da [now] all'esame (negativi se è passato).
int daysLeft(DateTime exam, DateTime now) {
  final today = now.toLocal();
  return exam.difference(DateTime.utc(today.year, today.month, today.day)).inDays;
}

/// Una carta è "imparata" quando torna dopo almeno una settimana.
int learnedCards(StudyDoc doc) => doc.cards.where((c) => c.interval >= 7).length;

/// Cosa fare oggi per arrivare preparati.
List<String> todayPlan(StudyDoc doc, DateTime now) {
  final exam = doc.exam;
  if (exam == null) return const [];
  final days = daysLeft(exam, now);
  if (days < 0) return const [];
  final fresh = doc.cards.where((c) => c.interval == 0).length;
  final due = doc.dueCards(now).where((c) => c.interval > 0).length;
  // Le carte nuove si distribuiscono sui giorni rimasti, lasciando l'ultimo al ripasso.
  final perDay = fresh == 0 ? 0 : (fresh / (days > 1 ? days - 1 : 1)).ceil();
  final tested = doc.results.any((r) => now.difference(r.date).inDays < 2);
  return [
    if (doc.summary.isEmpty)
      tr('Leggi il materiale e crea il riassunto', 'Read the material and create the summary'),
    if (doc.cards.isEmpty) tr('Crea le flashcard', 'Create the flashcards'),
    if (perDay + due > 0)
      tr('Ripassa ${perDay + due} flashcard', 'Review ${perDay + due} flashcards'),
    if (days <= 7 && !tested) tr('Fai un quiz', 'Take a quiz'),
    if (days <= 3) tr('Fatti interrogare a voce', 'Take an oral exam'),
    if (days <= 1)
      tr(
        'Rivedi le domande sbagliate nei voti',
        'Go over the questions you got wrong in your grades',
      ),
  ];
}
