import 'package:flutter/material.dart';

import '../app_state.dart';
import '../data/library.dart';
import '../study/study_ai.dart';
import '../ui/widgets.dart';
import '../l10n.dart';

class QuizPage extends StatefulWidget {
  const QuizPage(this.doc, {super.key});

  final StudyDoc doc;

  @override
  State<QuizPage> createState() => _QuizPageState();
}

class _QuizPageState extends State<QuizPage> {
  late final List<QuizItem> _items = List.of(widget.doc.quiz);
  final _answer = TextEditingController();
  final _levels = <double>[];
  final _report = StringBuffer();
  String? _choice;
  double? _level; // voto della domanda corrente, dopo la conferma

  QuizItem get _item => _items[_levels.length - (_level == null ? 0 : 1)];

  @override
  void dispose() {
    _answer.dispose();
    super.dispose();
  }

  Future<void> _check() async {
    final item = _item;
    final open = item.options.isEmpty;
    final given = open ? _answer.text.trim() : _choice;
    if (given == null || given.isEmpty) return;
    final level = open
        ? await runTask(
            context,
            tr('Correggo…', 'Grading…'),
            () => grade(gemini, item.question, item.answer, given),
          )
        : (given == item.answer ? 4.0 : 0.0);
    if (level == null || !mounted) return;
    setState(() {
      _level = level;
      _levels.add(level);
      _report.writeln(
        tr(
          '- **${item.question}** — ${gradeLabels[level.round()]} (hai risposto: $given)',
          '- **${item.question}** — ${gradeLabels[level.round()]} (you answered: $given)',
        ),
      );
    });
  }

  Future<void> _next() async {
    setState(() {
      _level = null;
      _choice = null;
      _answer.clear();
    });
    if (_levels.length == _items.length) {
      widget.doc.results.insert(0, StudyResult('Quiz', outOfTen(_levels), _report.toString()));
      await library.save(widget.doc);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final done = _level == null && _levels.length == _items.length;
    return Scaffold(
      appBar: AppBar(title: const Text('Quiz')),
      body: PageBody(
        children: done
            ? [
                EmptyState(
                  Icons.flag_outlined,
                  tr(
                    'Voto: ${outOfTen(_levels).toStringAsFixed(1)} su 10',
                    'Grade: ${outOfTen(_levels).toStringAsFixed(1)} out of 10',
                  ),
                  tr('Salvato tra i voti del materiale.', "Saved with this material's grades."),
                ),
                Markdown(_report.toString()),
              ]
            : [
                Text(
                  tr(
                    'Domanda ${_levels.length + (_level == null ? 1 : 0)} di ${_items.length}',
                    'Question ${_levels.length + (_level == null ? 1 : 0)} of ${_items.length}',
                  ),
                  style: theme.textTheme.bodySmall,
                ),
                const SizedBox(height: 8),
                Text(_item.question, style: theme.textTheme.headlineSmall),
                const SizedBox(height: 20),
                if (_item.options.isEmpty)
                  TextField(
                    controller: _answer,
                    enabled: _level == null,
                    minLines: 3,
                    maxLines: 8,
                    decoration: InputDecoration(
                      labelText: tr(
                        'La tua risposta, scritta o dettata',
                        'Your answer, typed or dictated',
                      ),
                      alignLabelWithHint: true,
                      suffixIcon: MicButton(_answer),
                    ),
                  )
                else
                  RadioGroup<String>(
                    groupValue: _choice,
                    onChanged: (v) {
                      if (_level == null) setState(() => _choice = v);
                    },
                    child: Column(
                      children: [
                        for (final option in _item.options)
                          Card(
                            child: RadioListTile(value: option, title: Text(option)),
                          ),
                      ],
                    ),
                  ),
                const SizedBox(height: 16),
                if (_level case final level?) ...[
                  Text(
                    level >= 3
                        ? tr('Corretta', 'Correct')
                        : tr(
                            'Risposta ${gradeLabels[level.round()]}',
                            'Answer ${gradeLabels[level.round()]}',
                          ),
                    style: theme.textTheme.titleMedium?.copyWith(
                      color: level >= 3 ? theme.colorScheme.primary : theme.colorScheme.error,
                    ),
                  ),
                  if (level < 4)
                    Text(tr('Soluzione: ${_item.answer}', 'Solution: ${_item.answer}')),
                  const SizedBox(height: 12),
                  FilledButton(onPressed: _next, child: Text(tr('Avanti', 'Next'))),
                ] else
                  FilledButton(onPressed: _check, child: Text(tr('Conferma', 'Confirm'))),
              ],
      ),
    );
  }
}
