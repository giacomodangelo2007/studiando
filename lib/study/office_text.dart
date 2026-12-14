/// Testo di documenti Word e PowerPoint (.docx e .pptx), letto sul dispositivo.
library;

import 'dart:convert';
import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:xml/xml.dart';

import '../gemini/client.dart';
import '../l10n.dart';

/// Oltre questa misura un file interno è sospetto (archivio costruito per esplodere).
const _maxEntry = 40 * 1024 * 1024;

String officeText(Uint8List bytes, String extension) {
  try {
    final archive = ZipDecoder().decodeBytes(bytes);
    XmlDocument read(String path) {
      final file = archive.findFile(path)!;
      if (file.size > _maxEntry) throw const FormatException('troppo grande');
      return XmlDocument.parse(utf8.decode(file.content));
    }

    // Ogni capoverso è una riga, unendo i frammenti in cui l'editor lo spezza.
    String lines(XmlDocument xml, String prefix) => [
      for (final paragraph in xml.findAllElements('$prefix:p'))
        [
          for (final e in paragraph.descendantElements)
            if (e.name.qualified == '$prefix:t')
              e.innerText
            else if (e.name.qualified == '$prefix:tab' || e.name.qualified == '$prefix:br')
              ' ',
        ].join().trim(),
    ].where((line) => line.isNotEmpty).join('\n');

    final text = switch (extension) {
      'docx' => lines(read('word/document.xml'), 'w'),
      _ => () {
        // L'ordine delle diapositive è quello della presentazione, non dei nomi dei file.
        final targets = {
          for (final r in read('ppt/_rels/presentation.xml.rels').findAllElements('Relationship'))
            r.getAttribute('Id'): r.getAttribute('Target'),
        };
        final slides = [
          for (final s in read('ppt/presentation.xml').findAllElements('p:sldId'))
            lines(read('ppt/${targets[s.getAttribute('r:id')]}'), 'a'),
        ];
        return [
          for (final (i, slide) in slides.indexed)
            if (slide.isNotEmpty)
              tr('## Diapositiva ${i + 1}\n$slide', '## Slide ${i + 1}\n$slide'),
        ].join('\n\n');
      }(),
    };
    if (text.isEmpty) throw const FormatException('vuoto');
    return text;
  } catch (_) {
    throw AppException(
      tr(
        'Non riesco a leggere il testo di questo file .$extension.',
        "I can't read the text of this .$extension file.",
      ),
    );
  }
}
