import 'package:flutter/material.dart';

import '../app_state.dart';
import '../data/library.dart';
import '../study/search.dart';
import '../ui/widgets.dart';
import 'doc_page.dart';
import 'import_page.dart';
import 'settings_page.dart';
import '../l10n.dart';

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
      tr('Cerco nei tuoi materiali…', 'Searching your materials…'),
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
        label: Text(tr('Aggiungi', 'Add')),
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
                    title: Text(
                      tr('Per iniziare serve la chiave Gemini', 'You need a Gemini key to start'),
                    ),
                    subtitle: Text(
                      tr(
                        'Si fa una volta sola: tocca qui per le istruzioni.',
                        'You only do it once: tap here for instructions.',
                      ),
                    ),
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
                    hintText: tr('Cerca nei materiali', 'Search materials'),
                    prefixIcon: const Icon(Icons.search),
                    suffixIcon: IconButton(
                      tooltip: tr('Cerca nel contenuto', 'Search inside content'),
                      icon: const Icon(Icons.manage_search),
                      onPressed: _searchContent,
                    ),
                  ),
                ),
              if (library.damaged > 0)
                Text(
                  tr(
                    '${library.damaged} file non leggibili nella cartella dei dati.',
                    '${library.damaged} unreadable files in the data folder.',
                  ),
                  style: theme.textTheme.bodySmall,
                ),
              if (_hits case final hits?) ...[
                const SizedBox(height: 16),
                Text(
                  tr('Passi più pertinenti', 'Most relevant passages'),
                  style: theme.textTheme.titleMedium,
                ),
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
                  EmptyState(
                    Icons.menu_book_outlined,
                    tr('Il tuo quaderno è vuoto', 'Your notebook is empty'),
                    tr(
                      'Aggiungi appunti, foto, PDF o registra una lezione.',
                      'Add notes, photos, PDFs or record a lecture.',
                    ),
                  ),
                for (final subject in subjects) ...[
                  Padding(
                    padding: const EdgeInsets.fromLTRB(4, 20, 4, 4),
                    child: Text(
                      subject.isEmpty ? tr('Senza materia', 'No subject') : subject,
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
      if (due > 0) tr('$due da ripassare', '$due to review'),
      if (doc.results.isNotEmpty)
        tr(
          'ultimo voto ${doc.results.first.score.toStringAsFixed(1)}',
          'last grade ${doc.results.first.score.toStringAsFixed(1)}',
        ),
      if (doc.maps.isNotEmpty) tr('mappe: ${doc.maps.length}', 'maps: ${doc.maps.length}'),
      if (doc.cards.isEmpty && doc.results.isEmpty && doc.text.isNotEmpty)
        tr('${doc.text.length} caratteri', '${doc.text.length} characters'),
    ].join(' · ');
  }
}
