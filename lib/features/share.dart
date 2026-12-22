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
import '../l10n.dart';

Future<void> shareDoc(BuildContext context, StudyDoc doc) async {
  if (doc.text.isEmpty && doc.cards.isEmpty && doc.quiz.isEmpty && doc.maps.isEmpty) {
    return showMessage(
      context,
      tr('Non c\'è ancora niente da condividere.', 'There is nothing to share yet.'),
    );
  }
  final withText = await showDialog<bool>(
    context: context,
    builder: (context) => AlertDialog(
      title: Text(tr('Condividi con un compagno', 'Share with a classmate')),
      scrollable: true,
      content: Text(
        tr(
          'Partono ${doc.cards.length} flashcard, '
              '${plural(doc.quiz.length, tr('domanda', 'question'), tr('domande', 'questions'))} e '
              '${plural(doc.maps.length, tr('mappa', 'map'), tr('mappe', 'maps'))}. Voti e chat restano a te.\n\n'
              'Con il testo (e il riassunto) il compagno può usare chat, interrogazione e nuovi '
              'quiz. Includilo solo se sono appunti tuoi: non libri fotografati né lezioni '
              'registrate senza permesso.',
          'You will send ${doc.cards.length} flashcards, '
              '${plural(doc.quiz.length, 'question', 'questions')} and '
              '${plural(doc.maps.length, 'map', 'maps')}. Grades and chats stay with you.\n\n'
              'With the text (and summary) your classmate can use chat, oral exams and new quizzes. Include it only if these are your own notes: no photographed books and no lectures recorded without permission.',
        ),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context), child: Text(tr('Annulla', 'Cancel'))),
        TextButton(
          onPressed: () => Navigator.pop(context, false),
          child: Text(tr('Senza testo', 'Without text')),
        ),
        FilledButton(
          onPressed: () => Navigator.pop(context, true),
          child: Text(tr('Con il testo', 'With text')),
        ),
      ],
    ),
  );
  if (withText == null || !context.mounted) return;
  // Su iPad il menu di condivisione deve sapere da dove aprirsi.
  final box = context.findRenderObject() as RenderBox?;
  final origin = box == null ? null : box.localToGlobal(Offset.zero) & box.size;
  await runTask(context, tr('Preparo il file…', 'Preparing the file…'), () async {
    final safe = doc.title.replaceAll(RegExp(r'[<>:"/\\|?*\x00-\x1F]'), ' ').trim();
    final name = '${safe.length > 60 ? safe.substring(0, 60) : safe}.ripasso.json';
    final bytes = utf8.encode(Library.shareJson(doc, withText: withText));
    // Sul telefono si apre il menu di condivisione; sul computer si salva il file.
    if (Platform.isAndroid || Platform.isIOS) {
      final file = File('${(await getTemporaryDirectory()).path}/$name');
      await file.writeAsBytes(bytes);
      await SharePlus.instance.share(
        ShareParams(
          files: [XFile(file.path, mimeType: 'application/json')],
          sharePositionOrigin: origin,
        ),
      );
    } else {
      await FilePicker.saveFile(fileName: name, bytes: bytes, mimeType: 'application/json');
    }
  });
}

/// Aggiunge un materiale ricevuto da un compagno, scelto dall'app.
Future<void> importShared(BuildContext context) =>
    runTask(context, tr('Importo…', 'Importing…'), () async {
      final file = await FilePicker.pickFile(type: FileType.custom, allowedExtensions: ['json']);
      if (file == null) return;
      final source = utf8.decode(await file.xFile.readAsBytes());
      if (context.mounted) await _add(context, source);
    });

Future<void> _add(BuildContext context, String source) async {
  final count = await library.importJson(source, onlyNew: true);
  if (context.mounted) {
    showMessage(
      context,
      count == 0
          ? tr('Ce l\'hai già.', 'You already have it.')
          : tr('Materiali aggiunti: $count.', 'Materials added: $count.'),
    );
  }
}

const _opened = MethodChannel('ripasso/open');

/// Importa i file aperti da altre app, ora e finché [context] resta vivo.
void listenForOpenedFiles(BuildContext context) {
  if (!Platform.isAndroid && !Platform.isIOS) return;
  Future<void> take() async {
    try {
      final source = await _opened.invokeMethod<String>('take');
      if (source == null || !context.mounted) return;
      // Un'altra app non aggiunge nulla senza conferma.
      if (await confirm(
            context,
            tr('Aggiungere il materiale ricevuto?', 'Add the received material?'),
            tr('Aggiungi', 'Add'),
          ) &&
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
