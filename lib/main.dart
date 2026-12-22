import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:path_provider/path_provider.dart';

import 'app_state.dart';
import 'data/library.dart';
import 'features/consent_page.dart';
import 'features/lecture_page.dart';
import 'features/doc_page.dart';
import 'features/library_page.dart';
import 'features/progress_tab.dart';
import 'features/research_page.dart';
import 'features/review_page.dart';
import 'features/settings_page.dart';
import 'features/share.dart';
import 'features/voice_page.dart';
import 'study/plan.dart';
import 'ui/theme.dart';
import 'ui/widgets.dart';
import 'l10n.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  // I caratteri non sono pacchetti: la loro licenza va aggiunta all'elenco.
  LicenseRegistry.addLicense(() async* {
    for (final font in ['Inter', 'SourceSerif']) {
      yield LicenseEntryWithLineBreaks([
        font,
      ], await rootBundle.loadString('assets/fonts/OFL-$font.txt'));
    }
  });
  final folder = await getApplicationSupportDirectory();
  if (Platform.isIOS) await settings.clearAfterReinstall(folder);
  library = Library(folder);
  await Future.wait([library.load(), settings.load()]);
  runApp(const StudiandoApp());
}

class StudiandoApp extends StatelessWidget {
  const StudiandoApp({super.key});

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: settings,
    builder: (context, _) {
      final locale = Locale(english ? 'en' : 'it');
      return MaterialApp(
        // Cambiando lingua l'app riparte dalla schermata iniziale, tutta tradotta.
        key: ValueKey(locale),
        title: 'Studiando',
        debugShowCheckedModeBanner: false,
        theme: buildTheme(Brightness.light),
        darkTheme: buildTheme(Brightness.dark),
        locale: locale,
        supportedLocales: [locale],
        localizationsDelegates: GlobalMaterialLocalizations.delegates,
        home: settings.accepted ? const HomeShell() : const ConsentPage(),
      );
    },
  );
}

List<({IconData icon, String label, String title})> get _sections => [
  (
    icon: Icons.menu_book_outlined,
    label: tr('Materie', 'Subjects'),
    title: tr('I tuoi materiali', 'Your materials'),
  ),
  (icon: Icons.style_outlined, label: tr('Ripassa', 'Review'), title: tr('Ripasso', 'Review')),
  (icon: Icons.graphic_eq, label: tr('Voce', 'Voice'), title: tr('Voce', 'Voice')),
  (
    icon: Icons.travel_explore,
    label: tr('Ricerca', 'Search'),
    title: tr('Ricerca sul web', 'Web search'),
  ),
];

/// Barra in basso su telefono, barra laterale su schermi larghi.
class HomeShell extends StatefulWidget {
  const HomeShell({super.key});

  @override
  State<HomeShell> createState() => _HomeShellState();
}

class _HomeShellState extends State<HomeShell> {
  int _index = 0;

  /// Fuori dall'app il microfono tace: le sessioni si chiudono e si salvano.
  late final _lifecycle = AppLifecycleListener(
    onHide: () {
      unawaited(voice.stop());
      unawaited(recorder.stop());
    },
  );

  @override
  void initState() {
    super.initState();
    _lifecycle; // si mette in ascolto
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) listenForOpenedFiles(context);
    });
  }

  @override
  void dispose() {
    _lifecycle.dispose();
    super.dispose();
  }

  void _push(Widget page) => Navigator.push(context, MaterialPageRoute<void>(builder: (_) => page));

  @override
  Widget build(BuildContext context) {
    final wide = MediaQuery.sizeOf(context).width >= 800;
    final body = IndexedStack(
      index: _index,
      children: const [LibraryPage(), _DueCards(), VoicePage(), ResearchPage()],
    );
    return Scaffold(
      appBar: AppBar(
        title: Text(_sections[_index].title),
        actions: [
          ListenableBuilder(
            listenable: recorder,
            builder: (context, _) => recorder.active
                ? TextButton.icon(
                    onPressed: () => _push(const LecturePage()),
                    icon: Icon(Icons.circle, size: 12, color: Theme.of(context).colorScheme.error),
                    label: Text(tr('Registrazione', 'Recording')),
                  )
                : const SizedBox.shrink(),
          ),
          IconButton(
            tooltip: tr('Impostazioni', 'Settings'),
            icon: const Icon(Icons.settings_outlined),
            onPressed: () => _push(const SettingsPage()),
          ),
        ],
      ),
      body: wide
          ? Row(
              children: [
                NavigationRail(
                  selectedIndex: _index,
                  onDestinationSelected: (i) => setState(() => _index = i),
                  labelType: NavigationRailLabelType.all,
                  destinations: [
                    for (final s in _sections)
                      NavigationRailDestination(icon: Icon(s.icon), label: Text(s.label)),
                  ],
                ),
                const VerticalDivider(width: 1),
                Expanded(child: body),
              ],
            )
          : body,
      bottomNavigationBar: wide
          ? null
          : NavigationBar(
              selectedIndex: _index,
              onDestinationSelected: (i) => setState(() => _index = i),
              destinations: [
                for (final s in _sections)
                  NavigationDestination(icon: Icon(s.icon), label: s.label),
              ],
            ),
    );
  }
}

class _DueCards extends StatelessWidget {
  const _DueCards();

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: library,
    builder: (context, _) {
      final now = DateTime.now().toUtc();
      final due = library.docs.fold<int>(0, (n, d) => n + d.dueCards(now).length);
      final exams = [
        for (final d in library.docs)
          if (d.exam != null && daysLeft(d.exam!, now) >= 0) d,
      ]..sort((a, b) => a.exam!.compareTo(b.exam!));
      return PageBody(
        children: [
          for (final doc in exams)
            Card(
              child: ListTile(
                leading: const Icon(Icons.event_outlined),
                title: Text('${doc.title} · ${examLabel(doc, now)}'),
                subtitle: Text(todayPlan(doc, now).join(' · ')),
                onTap: () => Navigator.push(
                  context,
                  MaterialPageRoute<void>(builder: (_) => DocPage(doc.id)),
                ),
              ),
            ),
          due == 0
              ? EmptyState(
                  Icons.check_circle_outline,
                  tr('Sei in pari', 'You\'re all caught up'),
                  tr('Nessuna flashcard in scadenza.', 'No flashcards due.'),
                )
              : EmptyState(
                  Icons.style_outlined,
                  tr(
                    '${plural(due, tr('carta', 'card'), tr('carte', 'cards'))} da ripassare',
                    "${plural(due, 'card', 'cards')} to review",
                  ),
                  tr(
                    'Di tutte le materie, in ordine casuale.',
                    'From all subjects, in random order.',
                  ),
                  action: FilledButton(
                    onPressed: () => Navigator.push(
                      context,
                      MaterialPageRoute<void>(builder: (_) => const ReviewPage()),
                    ),
                    child: Text(tr('Inizia', 'Start')),
                  ),
                ),
        ],
      );
    },
  );
}
