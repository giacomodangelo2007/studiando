import 'dart:typed_data';

import 'package:pdfrx/pdfrx.dart';

/// Vero se il testo estratto basta a sostituire la lettura con il modello: ogni
/// pagina ne ha, sono pagine fitte (non diapositive) e i caratteri sono leggibili.
bool usableText(List<String> pages) {
  if (pages.isEmpty || pages.any((p) => p.length < 40)) return false;
  final text = pages.join();
  final broken = RegExp('[�-]').allMatches(text).length;
  return text.length / pages.length >= 500 && broken < text.length * 0.02;
}

/// Il testo di un PDF, letto sul dispositivo. Null se è una scansione, ha poco
/// testo o non si apre: in quel caso lo legge il modello.
Future<String?> extractPdfText(Uint8List bytes) async {
  try {
    await pdfrxFlutterInitialize();
    final document = await PdfDocument.openData(bytes);
    try {
      final pages = <String>[
        for (final page in document.pages) (await page.loadText())?.fullText.trim() ?? '',
      ];
      return usableText(pages) ? pages.join('\n\n') : null;
    } finally {
      await document.dispose();
    }
  } catch (_) {
    return null;
  }
}
