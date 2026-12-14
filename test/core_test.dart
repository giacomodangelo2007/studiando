import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:ripasso/audio/wav.dart';
import 'package:ripasso/data/library.dart';
import 'package:ripasso/gemini/client.dart';
import 'package:ripasso/study/office_text.dart';
import 'package:ripasso/study/pdf_text.dart';
import 'package:ripasso/study/plan.dart';
import 'package:ripasso/study/search.dart';
import 'package:ripasso/study/study_ai.dart';

http.Response reply(Object body, [int status = 200]) =>
    http.Response.bytes(utf8.encode(jsonEncode(body)), status);

http.Response answer(String text) => reply({
  'candidates': [
    {
      'content': {
        'parts': [
          {'text': 'ragionamento', 'thought': true},
          {'text': text},
        ],
      },
    },
  ],
});

void main() {
  test('quiz: la risposta scritta diversamente resta tra le opzioni', () {
    const options = ['Profase', 'Metafase'];
    for (final answer in ['Metafase', 'metafase.', 'B) Metafase', 'b']) {
      expect(QuizItem('q', answer, options).answer, 'Metafase', reason: answer);
    }
    final unknown = QuizItem('q', 'Anafase', options);
    expect(unknown.options, isEmpty);
    expect(unknown.answer, 'Anafase');
  });

  test('un materiale eliminato non ritorna con un salvataggio in ritardo', () async {
    final dir = Directory.systemTemp.createTempSync('ripasso');
    addTearDown(() => dir.deleteSync(recursive: true));
    final library = Library(dir);
    await library.load();
    final doc = StudyDoc(title: 'x');
    await library.save(doc);
    await library.delete(doc.id);
    await library.save(doc);
    expect(library[doc.id], isNull);
    final reloaded = Library(dir);
    await reloaded.load();
    expect(reloaded.docs, isEmpty);
  });

  group('riserva tra modelli', () {
    Future<List<String>> run(int status, {String? expected}) async {
      final asked = <String>[];
      final client = GeminiClient(
        'k',
        httpClient: MockClient((request) async {
          asked.add(request.url.pathSegments.last.split(':').first);
          expect(request.headers['x-goog-api-key'], 'k');
          expect(request.url.query, isEmpty);
          return asked.length == 1
              ? reply({
                  'error': {'message': 'no'},
                }, status)
              : answer('ok');
        }),
      );
      final result = client.generate(['a', 'b'], 'x');
      if (expected == null) {
        await expectLater(result, throwsA(isA<GeminiException>()));
      } else {
        expect(await result, expected);
      }
      return asked;
    }

    test('passa al successivo se la quota è esaurita', () async {
      expect(await run(429, expected: 'ok'), ['a', 'b']);
      expect(await run(503, expected: 'ok'), ['a', 'b']);
    });

    test('si ferma se la richiesta è sbagliata', () async {
      expect(await run(400), ['a']);
      expect(await run(401), ['a']);
    });

    test('la rete assente dà un messaggio chiaro', () {
      final client = GeminiClient(
        'k',
        httpClient: MockClient((_) async => throw const SocketException('x')),
      );
      expect(client.generate(['a'], 'x'), throwsA(predicate((e) => '$e'.contains('Rete'))));
    });
  });

  test('audio senza intestazione viene convertito in WAV', () async {
    final pcm = Uint8List.fromList([1, 2, 3, 4, 5, 6]);
    final client = GeminiClient(
      'k',
      httpClient: MockClient(
        (_) async => reply({
          'steps': [
            {
              'type': 'model_output',
              'content': [
                {'type': 'audio', 'data': base64Encode(pcm)},
              ],
            },
          ],
        }),
      ),
    );
    final wav = await client.speak('ciao', chain: ['m']);
    expect(wav, wavFromPcm(pcm, rate: 24000));
    expect(wav.sublist(44), pcm);
    expect(ByteData.sublistView(wav).getUint32(40, Endian.little), pcm.length);
  });

  test('ripetizione spaziata', () {
    final now = DateTime.utc(2026, 1, 1);
    final card = Flashcard('d', 'r', due: now);
    card.review(2, now);
    expect(card.due, now.add(const Duration(days: 1)));
    card.review(2, now);
    expect(card.interval, 3);
    card.review(2, now);
    expect(card.interval, 8);
    card.review(0, now);
    expect(card.interval, 0);
    expect(card.due, now.add(const Duration(minutes: 10)));
    expect(card.ease, closeTo(2.3, 1e-9));
  });

  group('archivio', () {
    late Directory dir;
    setUp(() => dir = Directory.systemTemp.createTempSync('ripasso'));
    tearDown(() => dir.deleteSync(recursive: true));

    test('salva, ricarica, esporta e importa tenendo il più recente', () async {
      final library = Library(dir);
      await library.load();
      final doc = StudyDoc(title: 'Mitosi', subject: 'Biologia', text: 'testo')
        ..cards.add(Flashcard('d', 'r'));
      await library.save(doc);
      await library.save(doc); // sovrascrive lo stesso file
      final backup = library.exportJson();

      final reloaded = Library(dir);
      await reloaded.load();
      expect(reloaded[doc.id]!.cards.single.back, 'r');
      expect(await reloaded.importJson(backup), 0);

      reloaded[doc.id]!.title = 'Nuovo';
      await reloaded.save(reloaded[doc.id]!);
      expect(await reloaded.importJson(backup), 0);
      expect(reloaded[doc.id]!.title, 'Nuovo');

      await reloaded.delete(doc.id);
      expect(await reloaded.importJson(backup), 1);
      expect(reloaded[doc.id]!.title, 'Mitosi');
    });

    test('le conversazioni restano dopo il riavvio e nel backup', () async {
      final library = Library(dir);
      await library.load();
      final chat = Chat('Mitosi', 'Interroga', [Turn('ciao', mine: true)]);
      await library.saveChat(chat);
      final backup = library.exportJson();

      final reloaded = Library(dir);
      await reloaded.load();
      expect(reloaded.chats.single.turns.single.text, 'ciao');
      await reloaded.deleteChat(chat.id);
      expect(reloaded.chats, isEmpty);
      await reloaded.importJson(backup);
      expect(reloaded.chats.single.title, 'Mitosi');
    });

    test('il file per un compagno porta solo mappe, carte e quiz e non sovrascrive', () async {
      final library = Library(dir);
      await library.load();
      final mine = StudyDoc(
        title: 'Cellula',
        text: 'segreto',
        summary: 'mio riassunto',
        exam: DateTime.utc(2027),
        cards: [Flashcard('d', 'r', interval: 9)],
        quiz: [QuizItem('q', 'a')],
        maps: [MapNode('m')],
        results: [StudyResult('Quiz', 8, 'voto')],
      );
      await library.save(mine);
      final file = Library.shareJson(mine);
      for (final private in ['segreto', 'mio riassunto', 'voto', mine.id]) {
        expect(file, isNot(contains(private)));
      }
      final full = jsonDecode(Library.shareJson(mine, withText: true)) as Map<String, dynamic>;
      final sent = StudyDoc.fromJson((full['docs'] as List).single as Map<String, dynamic>);
      expect((sent.text, sent.summary), ('segreto', 'mio riassunto'));
      expect(sent.results, isEmpty);
      expect(sent.exam, isNull);
      expect(full['chats'], isEmpty);
      expect(await library.importJson(file, onlyNew: true), 1);
      expect(await library.importJson(file, onlyNew: true), 0);
      final received = library.docs.firstWhere((d) => d.id != mine.id);
      expect(received.cards.single.interval, 0);
      expect(received.exam, isNull);
      expect((received.quiz.length, received.maps.length), (1, 1));
      expect(library[mine.id]!.text, 'segreto');

      // Un backup altrui, spacciato per condivisione, non tocca ciò che è mio.
      final forged = jsonDecode(library.exportJson()) as Map<String, dynamic>;
      for (final d in forged['docs'] as List) {
        d['title'] = 'manomesso';
        d['updatedAt'] = '2099-01-01T00:00:00.000Z';
      }
      expect(await library.importJson(jsonEncode(forged), onlyNew: true), 0);
      expect(library[mine.id]!.title, 'Cellula');
    });

    test('rifiuta backup estranei o con id che escono dalla cartella', () async {
      final library = Library(dir);
      await library.load();
      final evil = StudyDoc(title: 't').toJson()..['id'] = '../../fuori';
      for (final source in [
        'ciao',
        '{}',
        jsonEncode({
          'app': 'ripasso',
          'version': 1,
          'docs': [evil],
        }),
      ]) {
        await expectLater(library.importJson(source), throwsA(isA<AppException>()));
      }
      expect(library.docs, isEmpty);
    });

    test('un file rovinato non blocca gli altri', () async {
      final library = Library(dir);
      await library.load();
      await library.save(StudyDoc(title: 'ok'));
      File('${dir.path}/docs/rotto.json').writeAsStringSync('{');
      final reloaded = Library(dir);
      await reloaded.load();
      expect(reloaded.docs, hasLength(1));
      expect(reloaded.damaged, 1);
    });
  });

  test('brani e somiglianza', () {
    final text = List.generate(200, (i) => 'parola$i').join(' ');
    final parts = chunks(text, size: 100);
    expect(parts.every((p) => p.length <= 100), isTrue);
    expect(parts.join(' '), text);
    expect(cosine([1, 0], [1, 0]), 1);
    expect(cosine([1, 0], [0, 1]), 0);
    expect(cosine([0, 0], [1, 0]), 0);
  });

  NamedFile file(String mimeType, String content) =>
      ('f', (mimeType: mimeType, bytes: utf8.encode(content)));
  http.Response page(String text, {bool handwritten = false}) => answer(
    jsonEncode({'manoscritto': handwritten, 'titolo': 't', 'testo': text, 'riassunto': 'r'}),
  );

  test('tanti file: parti da 4, testi letti senza modello, ordine conservato', () async {
    var requests = 0;
    final client = GeminiClient(
      'k',
      httpClient: MockClient((request) async => page('foto${++requests}')),
    );
    final files = [
      for (var i = 0; i < 5; i++) file('image/jpeg', 'x$i'),
      file('text/plain', 'appunti'),
    ];
    expect(splitParts(files).map((p) => p.length), [4, 1, 1]);
    final done = <int, StudyDoc>{};
    final doc = await readMaterial(client, files, done: done);
    expect(requests, 2);
    expect(doc.text.split('\n\n'), unorderedEquals(['foto1', 'foto2', 'appunti']));
    expect(doc.text, endsWith('appunti'));
    expect(doc.summary, isEmpty); // il testo non ha riassunto: sarebbe parziale
    await readMaterial(client, files, done: done);
    expect(requests, 2, reason: 'le parti riuscite non si rifanno');
  });

  test('la scrittura a mano si rilegge con più ragionamento', () async {
    final asked = <Object?>[];
    final client = GeminiClient(
      'k',
      httpClient: MockClient((request) async {
        final body = jsonDecode(request.body) as Map<String, dynamic>;
        asked.add(body['generationConfig']['thinkingConfig']?['thinkingLevel']);
        expect(body['contents'][0]['parts'][0]['inlineData']['data'], base64Encode([120]));
        return page(asked.length == 1 ? 'veloce' : 'attenta', handwritten: true);
      }),
    );
    final doc = await readMaterial(client, [file('image/jpeg', 'x')]);
    expect(asked, [null, 'high']);
    expect(doc.text, 'attenta');
  });

  test('un PDF con testo non passa dal modello', () async {
    final client = GeminiClient('k', httpClient: MockClient((_) async => fail('chiamata')));
    final doc = await readMaterial(client, [
      ('Libro.pdf', (mimeType: 'application/pdf', bytes: Uint8List(1))),
    ], pdfText: (_) async => 'testo del libro');
    expect(doc.title, 'Libro');
    expect(doc.text, 'testo del libro');
    expect(usableText(['a' * 600, 'b' * 600]), isTrue);
    expect(usableText(['a' * 600, '']), isFalse);
    expect(usableText(['diapositiva con pochissimo testo sopra una figura']), isFalse);
  });

  test('aggiungere materiale non inventa un riassunto parziale', () {
    final doc = StudyDoc(title: 't', text: 'uno')..append('due', 'solo di due');
    expect(doc.text, 'uno\n\ndue');
    expect(doc.summary, isEmpty);
  });

  test('Word e PowerPoint: testo e ordine delle diapositive', () {
    Uint8List zip(Map<String, String> files) {
      final archive = Archive();
      files.forEach((name, body) => archive.addFile(ArchiveFile.string(name, body)));
      return ZipEncoder().encodeBytes(archive);
    }

    final docx = zip({
      'word/document.xml':
          '<w:document xmlns:w="w"><w:p><w:r><w:t>Cia</w:t></w:r><w:r><w:t>o</w:t></w:r></w:p>'
          '<w:p><w:r><w:t>due</w:t></w:r></w:p></w:document>',
    });
    expect(officeText(docx, 'docx'), 'Ciao\ndue');
    final pptx = zip({
      'ppt/presentation.xml':
          '<p:presentation xmlns:p="p" xmlns:r="r"><p:sldId r:id="b"/><p:sldId r:id="a"/></p:presentation>',
      'ppt/_rels/presentation.xml.rels':
          '<Relationships><Relationship Id="a" Target="slides/slide1.xml"/>'
          '<Relationship Id="b" Target="slides/slide2.xml"/></Relationships>',
      'ppt/slides/slide1.xml': '<p:sld xmlns:p="p" xmlns:a="a"><a:p><a:t>uno</a:t></a:p></p:sld>',
      'ppt/slides/slide2.xml': '<p:sld xmlns:p="p" xmlns:a="a"><a:p><a:t>due</a:t></a:p></p:sld>',
    });
    expect(officeText(pptx, 'pptx'), '## Diapositiva 1\ndue\n\n## Diapositiva 2\nuno');
    expect(() => officeText(Uint8List(3), 'docx'), throwsA(isA<AppException>()));
  });

  test('mappa: albero senza cicli, salvata con esame e materiale', () async {
    final client = GeminiClient(
      'k',
      httpClient: MockClient(
        (_) async => answer(
          jsonEncode({
            'nodi': [
              {'id': 1, 'padre': 0, 'testo': 'radice'},
              {'id': 2, 'padre': 1, 'testo': 'figlio'},
              {'id': 3, 'padre': 2, 'testo': 'nipote'},
              {'id': 4, 'padre': 9, 'testo': 'orfano'},
            ],
          }),
        ),
      ),
    );
    final map = await makeMap(client, StudyDoc(title: 't'));
    expect(
      [for (final (n, d) in map.walk()) '$d ${n.text}'],
      ['0 radice', '1 figlio', '2 nipote', '1 orfano'],
    );
    final doc = StudyDoc(title: 't', maps: [map], exam: DateTime.utc(2027, 1, 10));
    final copy = StudyDoc.fromJson(jsonDecode(jsonEncode(doc.toJson())) as Map<String, dynamic>);
    expect(copy.maps.single.size, 4);
    expect(copy.exam, doc.exam);
    final old = doc.toJson()
      ..remove('maps')
      ..remove('exam');
    expect(StudyDoc.fromJson(old).maps, isEmpty);
  });

  test('piano di studio fino all\'esame', () {
    final now = DateTime.utc(2027, 1, 1, 12);
    final doc = StudyDoc(
      title: 't',
      summary: 's',
      exam: DateTime.utc(2027, 1, 11),
      cards: [for (var i = 0; i < 18; i++) Flashcard('$i', 'r', due: now)],
    );
    expect(daysLeft(doc.exam!, now), 10);
    expect(todayPlan(doc, now), ['Ripassa 2 flashcard']);
    expect(todayPlan(doc, DateTime.utc(2027, 1, 10, 12)), contains('Fatti interrogare a voce'));
    expect(todayPlan(doc, DateTime.utc(2027, 1, 12, 12)), isEmpty);
  });

  test('fonti citate nella risposta', () {
    final text = withSources('Vero [2]. Anche [1, 2] e [9].', ['primo passo', 'secondo']);
    expect(text, contains('> **[1]** primo passo'));
    expect(text, contains('> **[2]** secondo'));
    expect(text, isNot(contains('**[9]**')));
    expect(withSources('senza', ['p']), 'senza');
  });

  group('voto', () {
    test('in decimi', () {
      expect(outOfTen([4, 4]), 10);
      expect(outOfTen([4, 0]), 5);
      expect(outOfTen([]), 0);
    });

    test('risposta vuota vale zero senza chiamare il modello', () async {
      final client = GeminiClient('k', httpClient: MockClient((_) async => fail('chiamata')));
      expect(await grade(client, 'd', 'r', '  '), 0);
    });

    test('usa il modello di testo se le decisioni non sono disponibili', () async {
      final client = GeminiClient(
        'k',
        httpClient: MockClient(
          (request) async =>
              request.url.path.endsWith('decisions') ? reply({}, 429) : answer('{"livello": 3}'),
        ),
      );
      expect(await grade(client, 'd', 'r', 'risposta'), 3);
    });

    test('una risposta malformata diventa un errore leggibile', () {
      final client = GeminiClient('k', httpClient: MockClient((_) async => answer('non json')));
      expect(makeCards(client, 't'), throwsA(isA<AppException>()));
    });
  });
}
