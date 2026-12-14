import 'dart:io';

import 'package:flutter/material.dart';

import '../app_state.dart';
import '../data/library.dart';
import '../gemini/client.dart';
import '../study/study_ai.dart';
import '../ui/widgets.dart';
import '../voice/voice_session.dart';
import 'chat_tab.dart';
import 'edit_page.dart';
import 'import_page.dart';
import 'map_page.dart';
import 'progress_tab.dart';
import 'quiz_page.dart';
import 'review_page.dart';
import 'share.dart';
import 'voice_page.dart';

class DocPage extends StatelessWidget {
  const DocPage(this.id, {super.key});

  final String id;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: Listenable.merge([library, recorder]),
    builder: (context, _) {
      final doc = library[id];
      if (doc == null) return const Scaffold();
      return DefaultTabController(
        length: 7,
        child: Scaffold(
          appBar: AppBar(
            title: Text(doc.title, overflow: TextOverflow.ellipsis),
            actions: [_Menu(doc)],
            bottom: const FadedTabBar(
              TabBar(
                isScrollable: true,
                tabAlignment: TabAlignment.start,
                tabs: [
                  Tab(text: 'Materiale'),
                  Tab(text: 'Chat'),
                  Tab(text: 'Mappe'),
                  Tab(text: 'Riassunto'),
                  Tab(text: 'Flashcard'),
                  Tab(text: 'Quiz'),
                  Tab(text: 'Progressi'),
                ],
              ),
            ),
          ),
          body: TabBarView(
            children: [
              _Material(doc),
              ChatTab(doc),
              MapsTab(doc),
              _Summary(doc),
              _Cards(doc),
              _Quiz(doc),
              ProgressTab(doc),
            ],
          ),
        ),
      );
    },
  );
}

/// Genera qualcosa dal testo del materiale e lo salva.
Future<void> _generate(
  BuildContext context,
  StudyDoc doc,
  String label,
  Future<void> Function() build,
) async {
  await runTask(context, label, () async {
    if (doc.text.trim().isEmpty) throw AppException('Il materiale è ancora vuoto.');
    await build();
    await library.save(doc);
  });
}

class _Menu extends StatelessWidget {
  const _Menu(this.doc);

  final StudyDoc doc;

  @override
  Widget build(BuildContext context) => PopupMenuButton<String>(
    onSelected: (choice) async {
      switch (choice) {
        case 'edit':
          await Navigator.push(
            context,
            MaterialPageRoute<void>(builder: (_) => EditPage(doc: doc)),
          );
        case 'oral':
          await openVoice(context, VoiceMode.interrogation, doc);
        case 'review':
          await openVoice(context, VoiceMode.review, doc);
        case 'share':
          await shareDoc(context, doc);
        case 'delete':
          if (await confirm(context, 'Eliminare "${doc.title}"?', 'Elimina') && context.mounted) {
            Navigator.pop(context);
            await library.delete(doc.id);
          }
      }
    },
    itemBuilder: (_) => const [
      PopupMenuItem(value: 'oral', child: Text('Interrogami a voce')),
      PopupMenuItem(value: 'review', child: Text('Ripasso a voce')),
      PopupMenuItem(value: 'edit', child: Text('Modifica')),
      PopupMenuItem(value: 'share', child: Text('Condividi con un compagno')),
      PopupMenuItem(value: 'delete', child: Text('Elimina')),
    ],
  );
}

class _Material extends StatelessWidget {
  const _Material(this.doc);

  final StudyDoc doc;

  @override
  Widget build(BuildContext context) => PageBody(
    children: [
      if (recorder.pending(doc))
        Card(
          child: ListTile(
            leading: const Icon(Icons.restore),
            title: const Text('Parte dell\'audio non è ancora trascritta'),
            trailing: TextButton(
              onPressed: () => runTask(context, 'Trascrivo…', () => recorder.recover(doc)),
              child: const Text('Recupera'),
            ),
          ),
        ),
      FilledButton.icon(
        onPressed: () => openVoice(context, VoiceMode.interrogation, doc),
        icon: const Icon(Icons.record_voice_over_outlined),
        label: const Text('Interrogami'),
      ),
      const SizedBox(height: 8),
      OutlinedButton.icon(
        onPressed: () => addMaterial(context, to: doc),
        icon: const Icon(Icons.add),
        label: const Text('Aggiungi materiale'),
      ),
      const SizedBox(height: 16),
      doc.text.isEmpty
          ? const EmptyState(Icons.notes, 'Nessun testo', 'Il materiale è vuoto.')
          : Markdown(doc.text),
    ],
  );
}

class _Summary extends StatelessWidget {
  const _Summary(this.doc);

  final StudyDoc doc;

  Future<void> _make(BuildContext context, {bool deep = false}) => _generate(
    context,
    doc,
    deep ? 'Scrivo un riassunto approfondito…' : 'Riassumo…',
    () async => doc.summary = await summarize(gemini, doc.text, deep: deep),
  );

  /// La lettura viene generata una volta e poi riusata (poche richieste al giorno).
  Future<void> _listen(BuildContext context) => runTask(context, 'Preparo l\'audio…', () async {
    final spoken = doc.summary.length > 8000 ? doc.summary.substring(0, 8000) : doc.summary;
    final file = library.folder('tts/${doc.id}').uri.resolve('${spoken.hashCode}.wav');
    final cached = File.fromUri(file);
    if (!await cached.exists()) {
      final audio = await gemini.speak(spoken.replaceAll(RegExp(r'[#*_`>]'), ''));
      await cached.parent.create(recursive: true);
      await cached.writeAsBytes(audio);
    }
    await player.playWav(await cached.readAsBytes());
  });

  @override
  Widget build(BuildContext context) => PageBody(
    children: [
      Wrap(
        spacing: 8,
        runSpacing: 8,
        children: [
          FilledButton(
            onPressed: () => _make(context),
            child: Text(doc.summary.isEmpty ? 'Riassumi' : 'Rigenera'),
          ),
          OutlinedButton(
            onPressed: () => _make(context, deep: true),
            child: const Text('Approfondito'),
          ),
          if (doc.summary.isNotEmpty) ...[
            OutlinedButton.icon(
              onPressed: () => _listen(context),
              icon: const Icon(Icons.volume_up_outlined),
              label: const Text('Ascolta'),
            ),
            IconButton(
              tooltip: 'Ferma la lettura',
              onPressed: player.stop,
              icon: const Icon(Icons.stop),
            ),
          ],
        ],
      ),
      const SizedBox(height: 16),
      if (doc.summary.isNotEmpty) Markdown(doc.summary),
    ],
  );
}

class _Cards extends StatelessWidget {
  const _Cards(this.doc);

  final StudyDoc doc;

  /// Scrive una carta nuova o cambia [card].
  Future<void> _write(BuildContext context, [Flashcard? card]) async {
    final sides = await askText(
      context,
      card == null ? 'Nuova carta' : 'Modifica la carta',
      ['Domanda', 'Risposta'],
      initial: [?card?.front, ?card?.back],
      dictate: true,
    );
    if (sides == null || !context.mounted) return;
    final [front, back] = sides;
    if (front.isEmpty || back.isEmpty) {
      return showMessage(context, 'Servono domanda e risposta.');
    }
    if (card == null) {
      doc.cards.add(Flashcard(front, back));
    } else {
      card
        ..front = front
        ..back = back;
    }
    await library.save(doc);
  }

  @override
  Widget build(BuildContext context) => PageBody(
    children: [
      Wrap(
        spacing: 8,
        runSpacing: 8,
        children: [
          FilledButton(
            onPressed: () => _generate(context, doc, 'Creo le flashcard…', () async {
              final known = {for (final c in doc.cards) c.front};
              final cards = await makeCards(gemini, doc.text);
              doc.cards.addAll(cards.where((c) => !known.contains(c.front)));
            }),
            child: Text(doc.cards.isEmpty ? 'Crea flashcard' : 'Aggiungine altre'),
          ),
          OutlinedButton.icon(
            onPressed: () => _write(context),
            icon: const Icon(Icons.add),
            label: const Text('Scrivi una carta'),
          ),
          if (doc.cards.isNotEmpty) ...[
            OutlinedButton(
              onPressed: () => Navigator.push(
                context,
                MaterialPageRoute<void>(builder: (_) => ReviewPage(doc: doc)),
              ),
              child: const Text('Ripassa'),
            ),
            OutlinedButton(
              onPressed: () => openVoice(context, VoiceMode.review, doc),
              child: const Text('A voce'),
            ),
          ],
        ],
      ),
      const SizedBox(height: 12),
      for (final card in doc.cards)
        Card(
          child: ListTile(
            title: Text(card.front),
            subtitle: Text(card.back),
            onTap: () => _write(context, card),
            trailing: IconButton(
              tooltip: 'Elimina la carta',
              icon: const Icon(Icons.close, size: 18),
              onPressed: () {
                doc.cards.remove(card);
                library.save(doc);
              },
            ),
          ),
        ),
    ],
  );
}

class _Quiz extends StatelessWidget {
  const _Quiz(this.doc);

  final StudyDoc doc;

  @override
  Widget build(BuildContext context) => PageBody(
    children: [
      if (doc.quiz.isEmpty)
        const EmptyState(
          Icons.quiz_outlined,
          'Nessun quiz',
          'Domande a scelta multipla e aperte, corrette automaticamente.',
        ),
      FilledButton(
        onPressed: () => _generate(context, doc, 'Preparo il quiz…', () async {
          doc.quiz = await makeQuiz(gemini, doc.text);
        }),
        child: Text(doc.quiz.isEmpty ? 'Crea quiz' : 'Nuovo quiz'),
      ),
      if (doc.quiz.isNotEmpty) ...[
        const SizedBox(height: 8),
        OutlinedButton(
          onPressed: () =>
              Navigator.push(context, MaterialPageRoute<void>(builder: (_) => QuizPage(doc))),
          child: Text('Inizia (${plural(doc.quiz.length, 'domanda', 'domande')})'),
        ),
      ],
    ],
  );
}
