import 'package:flutter/material.dart';

import '../app_state.dart';
import '../data/library.dart';
import '../ui/widgets.dart';
import '../l10n.dart';

/// Carte in scadenza di un materiale, o di tutti; con un materiale senza
/// scadenze si ripassano tutte le sue carte.
class ReviewPage extends StatefulWidget {
  const ReviewPage({super.key, this.doc});

  final StudyDoc? doc;

  @override
  State<ReviewPage> createState() => _ReviewPageState();
}

class _ReviewPageState extends State<ReviewPage> {
  late final List<(StudyDoc, Flashcard)> _queue = _load();
  late final int _total;
  bool _flipped = false;

  @override
  void initState() {
    super.initState();
    _total = _queue.length;
  }

  List<(StudyDoc, Flashcard)> _load() {
    final now = DateTime.now().toUtc();
    final one = widget.doc;
    final docs = one == null ? library.docs : [one];
    final due = [
      for (final d in docs)
        for (final c in d.dueCards(now)) (d, c),
    ];
    if (due.isEmpty && one != null) return [for (final c in one.cards) (one, c)];
    return due..shuffle();
  }

  Future<void> _rate(int grade) async {
    final (doc, card) = _queue.removeAt(0);
    card.review(grade, DateTime.now().toUtc());
    // Le carte sbagliate tornano in fondo alla stessa sessione.
    if (grade == 0) _queue.add((doc, card));
    setState(() => _flipped = false);
    await library.save(doc);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Scaffold(
      appBar: AppBar(title: Text(tr('Ripasso', 'Review'))),
      body: PageBody(
        children: [
          if (_queue.isEmpty)
            EmptyState(
              Icons.check_circle_outline,
              tr('Fatto', 'Done'),
              tr(
                '${plural(_total, tr('carta ripassata', 'card reviewed'), tr('carte ripassate', 'cards reviewed'))}.',
                "${plural(_total, 'card reviewed', 'cards reviewed')}.",
              ),
              action: FilledButton(
                onPressed: () => Navigator.pop(context),
                child: Text(tr('Chiudi', 'Close')),
              ),
            )
          else ...[
            Text(
              tr(
                'Rimaste: ${_queue.length} · ${_queue.first.$1.title}',
                'Left: ${_queue.length} · ${_queue.first.$1.title}',
              ),
              style: theme.textTheme.bodySmall,
            ),
            const SizedBox(height: 12),
            Card(
              child: InkWell(
                onTap: () => setState(() => _flipped = !_flipped),
                child: ConstrainedBox(
                  constraints: const BoxConstraints(minHeight: 280),
                  child: Padding(
                    padding: const EdgeInsets.all(28),
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Text(
                          _queue.first.$2.front,
                          style: theme.textTheme.headlineSmall,
                          textAlign: TextAlign.center,
                        ),
                        if (_flipped) ...[
                          const Padding(
                            padding: EdgeInsets.symmetric(vertical: 24),
                            child: Divider(),
                          ),
                          Text(
                            _queue.first.$2.back,
                            style: theme.textTheme.bodyLarge,
                            textAlign: TextAlign.center,
                          ),
                        ],
                      ],
                    ),
                  ),
                ),
              ),
            ),
            const SizedBox(height: 16),
            if (!_flipped)
              FilledButton(
                onPressed: () => setState(() => _flipped = true),
                child: Text(tr('Mostra risposta', 'Show answer')),
              )
            else
              Row(
                children: [
                  for (final (grade, label) in [
                    (0, tr('Sbagliata', 'Wrong')),
                    (1, tr('Difficile', 'Hard')),
                  ]) ...[
                    Expanded(
                      child: OutlinedButton(onPressed: () => _rate(grade), child: Text(label)),
                    ),
                    const SizedBox(width: 8),
                  ],
                  Expanded(
                    child: FilledButton(
                      onPressed: () => _rate(2),
                      child: Text(tr('Giusta', 'Right')),
                    ),
                  ),
                ],
              ),
          ],
        ],
      ),
    );
  }
}
