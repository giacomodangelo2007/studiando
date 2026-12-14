import 'dart:convert';
import 'dart:io';
import 'dart:math';

import '../data/library.dart';
import '../gemini/client.dart';

typedef Hit = ({StudyDoc doc, String passage, double score});

/// Divide il testo in brani di circa [size] caratteri, preferendo i capoversi.
List<String> chunks(String text, {int size = 1500}) {
  final result = <String>[];
  var rest = text.trim();
  while (rest.length > size) {
    var cut = rest.lastIndexOf('\n', size);
    if (cut < size ~/ 2) cut = rest.lastIndexOf(' ', size);
    if (cut < size ~/ 2) cut = size;
    result.add(rest.substring(0, cut).trim());
    rest = rest.substring(cut).trim();
  }
  if (rest.isNotEmpty) result.add(rest);
  return result;
}

double cosine(List<double> a, List<double> b) {
  var dot = 0.0, na = 0.0, nb = 0.0;
  for (var i = 0; i < min(a.length, b.length); i++) {
    dot += a[i] * b[i];
    na += a[i] * a[i];
    nb += b[i] * b[i];
  }
  return na == 0 || nb == 0 ? 0 : dot / sqrt(na * nb);
}

/// Vettori dei brani di un materiale, ricalcolati solo se il testo è cambiato.
Future<List<(String, List<double>)>> indexPassages(
  GeminiClient client,
  Library library,
  StudyDoc doc,
) async {
  final file = File('${library.folder('index').path}/${doc.id}.json');
  final parts = chunks(doc.text);
  final stamp = '${doc.text.length}-${doc.text.hashCode}';
  if (await file.exists()) {
    try {
      final saved = jsonDecode(await file.readAsString()) as Map<String, dynamic>;
      if (saved['stamp'] == stamp && (saved['vectors'] as List).length == parts.length) {
        return [
          for (final (i, v) in (saved['vectors'] as List).indexed)
            (parts[i], (v as List).cast<num>().map((n) => n.toDouble()).toList()),
        ];
      }
    } on FormatException {
      // Indice rovinato: si ricalcola.
    }
  }
  final vectors = [for (final p in parts) await _embed(client, p)];
  await file.parent.create(recursive: true);
  await file.writeAsString(jsonEncode({'stamp': stamp, 'vectors': vectors}));
  return [for (final (i, v) in vectors.indexed) (parts[i], v)];
}

/// Il primo indice di una libreria grande supera il limite al minuto: si aspetta.
Future<List<double>> _embed(GeminiClient client, String text) async {
  for (var attempt = 0; ; attempt++) {
    try {
      return await client.embed(text);
    } on GeminiException catch (e) {
      if (e.status != 429 || attempt == 2) rethrow;
      await Future<void>.delayed(const Duration(seconds: 30));
    }
  }
}

/// Ricerca per significato nei propri materiali.
Future<List<Hit>> searchLibrary(GeminiClient client, Library library, String query) async {
  final target = await client.embed(query);
  final hits = <Hit>[
    for (final doc in library.docs)
      for (final (passage, vector) in await indexPassages(client, library, doc))
        (doc: doc, passage: passage, score: cosine(target, vector)),
  ]..sort((a, b) => b.score.compareTo(a.score));
  return hits.take(8).toList();
}
