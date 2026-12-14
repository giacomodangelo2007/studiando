/// Condivisione di mappe, flashcard e quiz con un compagno, tramite un file.
library;

import 'dart:convert';
import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';

import '../app_state.dart';
import '../data/library.dart';
import '../ui/widgets.dart';

Future<void> shareDoc(BuildContext context, StudyDoc doc) async {
  if (doc.text.isEmpty && doc.cards.isEmpty && doc.quiz.isEmpty && doc.maps.isEmpty) {
    return showMessage(context, 'Non c\'è ancora niente da condividere.');
  }
  final withText = await showDialog<bool>(
    context: context,
    builder: (context) => AlertDialog(
      title: const Text('Condividi con un compagno'),
      scrollable: true,
      content: Text(
        'Partono ${doc.cards.length} flashcard, '
        '${plural(doc.quiz.length, 'domanda', 'domande')} e '
        '${plural(doc.maps.length, 'mappa', 'mappe')}. Voti e chat restano a te.\n\n'
        'Con il testo (e il riassunto) il compagno può usare chat, interrogazione e nuovi '
        'quiz. Includilo solo se sono appunti tuoi: non libri fotografati né lezioni '
        'registrate senza permesso.',
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context), child: const Text('Annulla')),
        TextButton(
          onPressed: () => Navigator.pop(context, false),
          child: const Text('Senza testo'),
        ),
        FilledButton(
          onPressed: () => Navigator.pop(context, true),
          child: const Text('Con il testo'),
        ),
      ],
    ),
  );
  if (withText == null || !context.mounted) return;
  await runTask(context, 'Preparo il file…', () async {
    final safe = doc.title.replaceAll(RegExp(r'[<>:"/\\|?*\x00-\x1F]'), ' ').trim();
    final name = '${safe.length > 60 ? safe.substring(0, 60) : safe}.ripasso.json';
    final bytes = utf8.encode(Library.shareJson(doc, withText: withText));
    // Sul telefono si apre il menu di condivisione; sul computer si salva il file.
    if (Platform.isAndroid) {
      final file = File('${(await getTemporaryDirectory()).path}/$name');
      await file.writeAsBytes(bytes);
      await SharePlus.instance.share(
        ShareParams(files: [XFile(file.path, mimeType: 'application/json')]),
      );
    } else {
      await FilePicker.saveFile(fileName: name, bytes: bytes, mimeType: 'application/json');
    }
  });
}

/// Aggiunge un materiale ricevuto da un compagno, scelto dall'app.
Future<void> importShared(BuildContext context) => runTask(context, 'Importo…', () async {
  final file = await FilePicker.pickFile(type: FileType.custom, allowedExtensions: ['json']);
  if (file == null) return;
  final source = utf8.decode(await file.xFile.readAsBytes());
  if (context.mounted) await _add(context, source);
});

Future<void> _add(BuildContext context, String source) async {
  final count = await library.importJson(source, onlyNew: true);
  if (context.mounted) {
    showMessage(context, count == 0 ? 'Ce l\'hai già.' : 'Materiali aggiunti: $count.');
  }
}

const _opened = MethodChannel('ripasso/open');

/// Importa i file aperti da altre app, ora e finché [context] resta vivo.
void listenForOpenedFiles(BuildContext context) {
  if (!Platform.isAndroid) return;
  Future<void> take() async {
    try {
      final source = await _opened.invokeMethod<String>('take');
      if (source == null || !context.mounted) return;
      // Un'altra app non aggiunge nulla senza conferma.
      if (await confirm(context, 'Aggiungere il materiale ricevuto?', 'Aggiungi') &&
          context.mounted) {
        await _add(context, source);
      }
    } catch (e) {
      if (context.mounted) showMessage(context, e);
    }
  }

  _opened.setMethodCallHandler((_) => take());
  take();
}
