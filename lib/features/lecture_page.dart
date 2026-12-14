import 'package:flutter/material.dart';

import '../app_state.dart';
import '../data/library.dart';
import '../study/study_ai.dart';
import '../ui/widgets.dart';
import 'doc_page.dart';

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
        title.isEmpty ? 'Lezione del ${now.day}/${now.month}' : title,
        _subject.text.trim(),
      );
    } catch (e) {
      if (mounted) showMessage(context, e);
    }
  }

  /// Riassunto, flashcard e quiz della lezione appena registrata.
  Future<void> _study(StudyDoc doc) async {
    final done = await runTask(context, 'Preparo il materiale di studio…', () async {
      doc.summary = await summarize(gemini, doc.text);
      doc.cards = await makeCards(gemini, doc.text);
      doc.quiz = await makeQuiz(gemini, doc.text);
      await library.save(doc);
      return true;
    });
    if (done == true && mounted) {
      await Navigator.pushReplacement(
        context,
        MaterialPageRoute<void>(builder: (_) => DocPage(doc.id)),
      );
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Lezione')),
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
                label: const Text('Termina la lezione'),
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
                decoration: const InputDecoration(labelText: 'Titolo'),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: _subject,
                decoration: const InputDecoration(labelText: 'Materia'),
              ),
              const SizedBox(height: 12),
              Text(
                'Chiedi il permesso prima di registrare. Con il piano gratuito Google può '
                'usare i contenuti inviati per migliorare i suoi prodotti.',
                style: theme.textTheme.bodySmall,
              ),
              const SizedBox(height: 12),
              FilledButton.icon(
                onPressed: _start,
                icon: const Icon(Icons.mic),
                label: const Text('Registra'),
              ),
              if (doc != null && library[doc.id] != null) ...[
                const SizedBox(height: 24),
                Text(recorder.status, style: theme.textTheme.titleMedium),
                const SizedBox(height: 8),
                FilledButton(
                  onPressed: doc.text.isEmpty ? null : () => _study(doc),
                  child: const Text('Crea riassunto, flashcard e quiz'),
                ),
                const SizedBox(height: 8),
                OutlinedButton(
                  onPressed: () => Navigator.push(
                    context,
                    MaterialPageRoute<void>(builder: (_) => DocPage(doc.id)),
                  ),
                  child: const Text('Apri la trascrizione'),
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
