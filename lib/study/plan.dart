/// Data d'esame, piano di studio e progressi: calcoli sul dispositivo, senza modello.
library;

import '../data/library.dart';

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
    if (doc.summary.isEmpty) 'Leggi il materiale e crea il riassunto',
    if (doc.cards.isEmpty) 'Crea le flashcard',
    if (perDay + due > 0) 'Ripassa ${perDay + due} flashcard',
    if (days <= 7 && !tested) 'Fai un quiz',
    if (days <= 3) 'Fatti interrogare a voce',
    if (days <= 1) 'Rivedi le domande sbagliate nei voti',
  ];
}
