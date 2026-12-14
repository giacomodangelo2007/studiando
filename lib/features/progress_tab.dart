import 'package:flutter/material.dart';

import '../app_state.dart';
import '../data/library.dart';
import '../study/plan.dart';
import '../ui/widgets.dart';
import '../l10n.dart';

/// Quando è l'esame e cosa resta da fare.
String examLabel(StudyDoc doc, DateTime now) {
  final days = daysLeft(doc.exam!, now);
  return switch (days) {
    < 0 => tr('Esame passato', 'Exam passed'),
    0 => tr('Esame oggi', 'Exam today'),
    1 => tr('Esame domani', 'Exam tomorrow'),
    _ => tr('Esame tra $days giorni', 'Exam in $days days'),
  };
}

/// Data d'esame, piano di oggi, carte imparate e voti.
class ProgressTab extends StatelessWidget {
  const ProgressTab(this.doc, {super.key});

  final StudyDoc doc;

  Future<void> _pickDate(BuildContext context) async {
    final today = DateUtils.dateOnly(DateTime.now());
    final current = doc.exam;
    final picked = await showDatePicker(
      context: context,
      initialDate: current != null && daysLeft(current, today) >= 0
          ? DateTime(current.year, current.month, current.day)
          : today,
      firstDate: today,
      lastDate: today.add(const Duration(days: 730)),
    );
    if (picked == null) return;
    doc.exam = DateTime.utc(picked.year, picked.month, picked.day);
    await library.save(doc);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final format = MaterialLocalizations.of(context);
    final now = DateTime.now().toUtc();
    final learned = learnedCards(doc);
    return PageBody(
      children: [
        Card(
          child: ListTile(
            leading: const Icon(Icons.event_outlined),
            title: Text(
              doc.exam == null ? tr('Data dell\'esame', 'Exam date') : examLabel(doc, now),
            ),
            subtitle: Text(
              doc.exam == null
                  ? tr(
                      'Impostala per avere un piano giorno per giorno',
                      'Set it to get a day-by-day plan',
                    )
                  : format.formatFullDate(doc.exam!),
            ),
            onTap: () => _pickDate(context),
            trailing: doc.exam == null
                ? null
                : IconButton(
                    tooltip: tr('Togli la data', 'Remove date'),
                    icon: const Icon(Icons.close),
                    onPressed: () {
                      doc.exam = null;
                      library.save(doc);
                    },
                  ),
          ),
        ),
        if (todayPlan(doc, now) case final tasks when tasks.isNotEmpty) ...[
          const SizedBox(height: 16),
          Text(tr('Per oggi', 'For today'), style: theme.textTheme.titleMedium),
          for (final task in tasks)
            ListTile(leading: const Icon(Icons.check_box_outline_blank), title: Text(task)),
        ],
        if (doc.cards.isNotEmpty) ...[
          const SizedBox(height: 16),
          Text(
            tr(
              'Flashcard imparate: $learned su ${doc.cards.length}',
              'Flashcards learned: $learned of ${doc.cards.length}',
            ),
          ),
          const SizedBox(height: 6),
          LinearProgressIndicator(value: learned / doc.cards.length, minHeight: 8),
        ],
        const SizedBox(height: 16),
        if (doc.results.isEmpty)
          EmptyState(
            Icons.insights_outlined,
            tr('Ancora nessun voto', 'No grades yet'),
            tr('Fai un quiz o un\'interrogazione.', 'Take a quiz or an oral exam.'),
          )
        else ...[
          Text(tr('Andamento dei voti', 'Grade trend'), style: theme.textTheme.titleMedium),
          // Dal più vecchio al più recente, gli ultimi otto.
          for (final r in doc.results.take(8).toList().reversed)
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: Row(
                children: [
                  Expanded(child: LinearProgressIndicator(value: r.score / 10, minHeight: 8)),
                  SizedBox(
                    width: 44,
                    child: Text(r.score.toStringAsFixed(1), textAlign: TextAlign.end),
                  ),
                ],
              ),
            ),
          const SizedBox(height: 12),
          for (final r in doc.results)
            Card(
              child: ExpansionTile(
                shape: const Border(),
                leading: Text(r.score.toStringAsFixed(1), style: theme.textTheme.headlineSmall),
                title: Text(r.kind),
                subtitle: Text(format.formatMediumDate(r.date.toLocal())),
                childrenPadding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
                expandedCrossAxisAlignment: CrossAxisAlignment.start,
                children: [Markdown(r.report)],
              ),
            ),
        ],
      ],
    );
  }
}
