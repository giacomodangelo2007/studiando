import 'package:flutter/material.dart';

import '../app_state.dart';
import '../data/library.dart';
import '../study/study_ai.dart';
import '../ui/widgets.dart';
import 'doc_page.dart';
import '../l10n.dart';

class LecturePage extends StatefulWidget {
  const LecturePage({super.key});

  @override
  State<LecturePage> createState() => _LecturePageState();
}

class _LecturePageState extends State<LecturePage> {
  final _title = TextEditingController();
  final _subject = TextEditingController();

  @override
  void dispose() {
    _title.dispose();
    _subject.dispose();
    super.dispose();
  }

  Future<void> _start() async {
    final now = DateTime.now();
    final title = _title.text.trim();
    try {
      await recorder.start(
        title.isEmpty
            ? tr('Lezione del ${now.day}/${now.month}', 'Lecture ${now.month}/${now.day}')
            : title,
        _subject.text.trim(),
      );
    } catch (e) {
      if (mounted) showMessage(context, e);
    }
  }

  /// Riassunto, flashcard e quiz della lezione appena registrata.
  Future<void> _study(StudyDoc doc) async {
    final done = await runTask(
      context,
      tr('Preparo il materiale di studio…', 'Preparing the study material…'),
      () async {
        doc.summary = await summarize(gemini, doc.text);
        doc.cards = await makeCards(gemini, doc.text);
        doc.quiz = await makeQuiz(gemini, doc.text);
        await library.save(doc);
        return true;
      },
    );
    if (done == true && mounted) {
      await Navigator.pushReplacement(
        context,
        MaterialPageRoute<void>(builder: (_) => DocPage(doc.id)),
      );
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: Text(tr('Lezione', 'Lecture'))),
    body: ListenableBuilder(
      listenable: recorder,
      builder: (context, _) {
        final theme = Theme.of(context);
        final doc = recorder.doc;
        final time = recorder.elapsed.toString().split('.').first;
        return PageBody(
          children: [
            if (recorder.active) ...[
              Text(time, style: theme.textTheme.displaySmall, textAlign: TextAlign.center),
              Semantics(
                liveRegion: true,
                child: Text(recorder.status, textAlign: TextAlign.center),
              ),
              const SizedBox(height: 16),
              FilledButton.icon(
                style: FilledButton.styleFrom(backgroundColor: theme.colorScheme.error),
                onPressed: recorder.stop,
                icon: const Icon(Icons.stop),
                label: Text(tr('Termina la lezione', 'End lecture')),
              ),
            ] else if (recorder.busy) ...[
              Semantics(
                liveRegion: true,
                child: Text(recorder.status, textAlign: TextAlign.center),
              ),
              const SizedBox(height: 12),
              const LinearProgressIndicator(),
            ] else ...[
              TextField(
                controller: _title,
                decoration: InputDecoration(labelText: tr('Titolo', 'Title')),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: _subject,
                decoration: InputDecoration(labelText: tr('Materia', 'Subject')),
              ),
              const SizedBox(height: 12),
              Text(
                tr(
                  'Chiedi il permesso prima di registrare. Con il piano gratuito Google può '
                      'usare i contenuti inviati per migliorare i suoi prodotti.',
                  'Ask permission before recording. On the free plan Google may use the content sent to improve its products.',
                ),
                style: theme.textTheme.bodySmall,
              ),
              const SizedBox(height: 12),
              FilledButton.icon(
                onPressed: _start,
                icon: const Icon(Icons.mic),
                label: Text(tr('Registra', 'Record')),
              ),
              if (doc != null && library[doc.id] != null) ...[
                const SizedBox(height: 24),
                Text(recorder.status, style: theme.textTheme.titleMedium),
                const SizedBox(height: 8),
                FilledButton(
                  onPressed: doc.text.isEmpty ? null : () => _study(doc),
                  child: Text(
                    tr('Crea riassunto, flashcard e quiz', 'Create summary, flashcards and quiz'),
                  ),
                ),
                const SizedBox(height: 8),
                OutlinedButton(
                  onPressed: () => Navigator.push(
                    context,
                    MaterialPageRoute<void>(builder: (_) => DocPage(doc.id)),
                  ),
                  child: Text(tr('Apri la trascrizione', 'Open transcript')),
                ),
              ],
            ],
            if (doc != null && (recorder.active || recorder.busy)) ...[
              const SizedBox(height: 24),
              if (doc.text.isNotEmpty) SelectableText(doc.text),
              if (recorder.preview.isNotEmpty)
                Text(recorder.preview, style: theme.textTheme.bodySmall),
            ],
          ],
        );
      },
    ),
  );
}
