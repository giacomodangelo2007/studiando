import 'package:flutter/material.dart';

import '../app_state.dart';
import '../data/library.dart';
import '../study/search.dart';
import '../ui/widgets.dart';
import 'doc_page.dart';
import 'import_page.dart';
import 'settings_page.dart';

class LibraryPage extends StatefulWidget {
  const LibraryPage({super.key});

  @override
  State<LibraryPage> createState() => _LibraryPageState();
}

class _LibraryPageState extends State<LibraryPage> {
  final _query = TextEditingController();
  List<Hit>? _hits;

  @override
  void dispose() {
    _query.dispose();
    super.dispose();
  }

  void _open(StudyDoc doc) =>
      Navigator.push(context, MaterialPageRoute<void>(builder: (_) => DocPage(doc.id)));

  Future<void> _searchContent() async {
    if (_query.text.trim().isEmpty) return;
    final hits = await runTask(
      context,
      'Cerco nei tuoi materiali…',
      () => searchLibrary(gemini, library, _query.text.trim()),
    );
    if (hits != null && mounted) setState(() => _hits = hits);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => addMaterial(context),
        icon: const Icon(Icons.add),
        label: const Text('Aggiungi'),
      ),
      body: ListenableBuilder(
        listenable: Listenable.merge([library, settings]),
        builder: (context, _) {
          final theme = Theme.of(context);
          final filter = _query.text.toLowerCase();
          final bySubject = <String, List<StudyDoc>>{};
          for (final d in library.docs) {
            if ('${d.title} ${d.subject}'.toLowerCase().contains(filter)) {
              bySubject.putIfAbsent(d.subject, () => []).add(d);
            }
          }
          final subjects = bySubject.keys.toList()..sort();
          return PageBody(
            bottomSpace: 96,
            children: [
              if (settings.apiKey.isEmpty)
                Card(
                  child: ListTile(
                    leading: const Icon(Icons.key_outlined),
                    title: const Text('Per iniziare serve la chiave Gemini'),
                    subtitle: const Text('Si fa una volta sola: tocca qui per le istruzioni.'),
                    trailing: const Icon(Icons.chevron_right),
                    onTap: () => Navigator.push(
                      context,
                      MaterialPageRoute<void>(builder: (_) => const SettingsPage()),
                    ),
                  ),
                ),
              if (library.docs.isNotEmpty)
                TextField(
                  controller: _query,
                  textInputAction: TextInputAction.search,
                  onChanged: (_) => setState(() => _hits = null),
                  onSubmitted: (_) => _searchContent(),
                  decoration: InputDecoration(
                    hintText: 'Cerca nei materiali',
                    prefixIcon: const Icon(Icons.search),
                    suffixIcon: IconButton(
                      tooltip: 'Cerca nel contenuto',
                      icon: const Icon(Icons.manage_search),
                      onPressed: _searchContent,
                    ),
                  ),
                ),
              if (library.damaged > 0)
                Text(
                  '${library.damaged} file non leggibili nella cartella dei dati.',
                  style: theme.textTheme.bodySmall,
                ),
              if (_hits case final hits?) ...[
                const SizedBox(height: 16),
                Text('Passi più pertinenti', style: theme.textTheme.titleMedium),
                for (final hit in hits)
                  Card(
                    child: ListTile(
                      title: Text(hit.doc.title),
                      subtitle: Text(hit.passage, maxLines: 3, overflow: TextOverflow.ellipsis),
                      onTap: () => _open(hit.doc),
                    ),
                  ),
              ] else ...[
                if (library.docs.isEmpty)
                  const EmptyState(
                    Icons.menu_book_outlined,
                    'Il tuo quaderno è vuoto',
                    'Aggiungi appunti, foto, PDF o registra una lezione.',
                  ),
                for (final subject in subjects) ...[
                  Padding(
                    padding: const EdgeInsets.fromLTRB(4, 20, 4, 4),
                    child: Text(
                      subject.isEmpty ? 'Senza materia' : subject,
                      style: theme.textTheme.titleLarge,
                    ),
                  ),
                  for (final doc in bySubject[subject]!)
                    Card(
                      child: ListTile(
                        title: Text(doc.title, style: theme.textTheme.titleMedium),
                        subtitle: Text(_describe(doc), style: theme.textTheme.bodySmall),
                        trailing: const Icon(Icons.chevron_right),
                        onTap: () => _open(doc),
                      ),
                    ),
                ],
              ],
            ],
          );
        },
      ),
    );
  }

  String _describe(StudyDoc doc) {
    final due = doc.dueCards(DateTime.now().toUtc()).length;
    return [
      if (doc.cards.isNotEmpty) '${doc.cards.length} flashcard',
      if (due > 0) '$due da ripassare',
      if (doc.results.isNotEmpty) 'ultimo voto ${doc.results.first.score.toStringAsFixed(1)}',
      if (doc.maps.isNotEmpty) 'mappe: ${doc.maps.length}',
      if (doc.cards.isEmpty && doc.results.isEmpty && doc.text.isNotEmpty)
        '${doc.text.length} caratteri',
    ].join(' · ');
  }
}
