import 'package:flutter/material.dart';

import '../app_state.dart';
import '../data/library.dart';
import '../ui/widgets.dart';
import '../l10n.dart';

/// Crea un materiale a mano, ne modifica uno o aggiunge testo in coda.
class EditPage extends StatefulWidget {
  const EditPage({super.key, this.doc, this.appendTo});

  final StudyDoc? doc;
  final StudyDoc? appendTo;

  @override
  State<EditPage> createState() => _EditPageState();
}

class _EditPageState extends State<EditPage> {
  late final _title = TextEditingController(text: widget.doc?.title);
  late final _subject = TextEditingController(text: widget.doc?.subject);
  late final _text = TextEditingController(text: widget.doc?.text);

  @override
  void dispose() {
    _title.dispose();
    _subject.dispose();
    _text.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (widget.appendTo case final target?) {
      target.append(_text.text.trim());
      await library.save(target);
      if (mounted) Navigator.pop(context);
      return;
    }
    final title = _title.text.trim();
    if (title.isEmpty) {
      return showMessage(context, tr('Dai un titolo al materiale.', 'Give the material a title.'));
    }
    final doc = widget.doc ?? StudyDoc(title: title);
    doc
      ..title = title
      ..subject = _subject.text.trim()
      ..text = _text.text.trim();
    await library.save(doc);
    if (mounted) Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      title: Text(
        widget.appendTo != null
            ? tr('Aggiungi testo', 'Add text')
            : widget.doc == null
            ? tr('Nuovo materiale', 'New material')
            : tr('Modifica', 'Edit'),
      ),
      actions: [
        MicButton(_text),
        TextButton(onPressed: _save, child: Text(tr('Salva', 'Save'))),
      ],
    ),
    body: PageBody(
      children: [
        if (widget.appendTo == null) ...[
          TextField(
            controller: _title,
            decoration: InputDecoration(labelText: tr('Titolo', 'Title')),
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _subject,
            decoration: InputDecoration(labelText: tr('Materia', 'Subject')),
          ),
          const SizedBox(height: 12),
        ],
        TextField(
          controller: _text,
          minLines: 14,
          maxLines: null,
          decoration: InputDecoration(labelText: tr('Testo', 'Text'), alignLabelWithHint: true),
        ),
      ],
    ),
  );
}
