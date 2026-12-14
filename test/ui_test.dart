import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ripasso/app_state.dart';
import 'package:ripasso/data/library.dart';
import 'package:ripasso/features/consent_page.dart';
import 'package:ripasso/features/doc_page.dart';
import 'package:ripasso/features/map_page.dart';
import 'package:ripasso/l10n.dart';
import 'package:ripasso/study/study_ai.dart';
import 'package:ripasso/ui/widgets.dart';
import 'package:ripasso/voice/voice_session.dart';

void main() {
  testWidgets('senza conferma dei 18 anni non si prosegue', (tester) async {
    await tester.pumpWidget(const MaterialApp(home: ConsentPage()));
    FilledButton button() => tester.widget(find.byType(FilledButton));
    expect(button().onPressed, isNull);
    await tester.tap(find.byType(Checkbox));
    await tester.pump();
    expect(button().onPressed, isNotNull);
  });

  testWidgets('in inglese i testi sono tradotti', (tester) async {
    useLanguage('en');
    addTearDown(() => english = false);
    await tester.pumpWidget(const MaterialApp(home: ConsentPage()));
    expect(find.text('Before you start'), findsOneWidget);
    expect(find.text('I am at least 18'), findsOneWidget);
    expect(VoiceMode.interrogation.label, 'Oral exam');
    expect(gradeLabels.last, 'complete');
  });

  testWidgets('le immagini nei testi non vengono caricate', (tester) async {
    await tester.pumpWidget(const MaterialApp(home: Markdown('![x](https://example.com/a.png)')));
    expect(find.byType(Image), findsNothing);
  });

  testWidgets('mappa grafica, schema, menu del nodo e schede del materiale', (tester) async {
    library = Library(Directory('non-usata'));
    final map = MapNode('Cellula', [
      MapNode('Nucleo', [MapNode('DNA'), MapNode('RNA')]),
      MapNode('Membrana'),
    ]);
    final doc = StudyDoc(title: 'Biologia', text: 'testo', maps: [map]);
    library.save(doc).ignore(); // qui non interessa la scrittura su disco

    await tester.pumpWidget(MaterialApp(home: MapPage(doc.id, map)));
    for (final label in ['Nucleo', 'DNA', 'RNA', 'Membrana']) {
      expect(find.text(label), findsOneWidget);
    }
    // Il ramo sta a destra del padre.
    expect(
      tester.getCenter(find.text('DNA')).dx,
      greaterThan(tester.getCenter(find.text('Nucleo')).dx),
    );
    await tester.tap(find.text('Nucleo'));
    await tester.pumpAndSettle();
    expect(find.text('Sposta sotto un altro nodo'), findsOneWidget);
    await tester.tapAt(const Offset(10, 10));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Vista schema'));
    await tester.pumpAndSettle();
    expect(find.text('Membrana'), findsOneWidget);

    await tester.pumpWidget(MaterialApp(home: DocPage(doc.id)));
    for (final tab in ['Chat', 'Mappe', 'Riassunto', 'Flashcard', 'Quiz', 'Progressi']) {
      await tester.ensureVisible(find.widgetWithText(Tab, tab));
      await tester.tap(find.widgetWithText(Tab, tab));
      await tester.pumpAndSettle();
    }
    expect(tester.takeException(), isNull);
  });
}
