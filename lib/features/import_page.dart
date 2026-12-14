import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';

import '../app_state.dart';
import '../data/library.dart';
import '../study/office_text.dart';
import '../study/study_ai.dart';
import '../ui/widgets.dart';
import 'doc_page.dart';
import 'edit_page.dart';
import 'lecture_page.dart';
import 'share.dart';

const _mimeTypes = {
  'pdf': 'application/pdf',
  'png': 'image/png',
  'jpg': 'image/jpeg',
  'jpeg': 'image/jpeg',
  'webp': 'image/webp',
};

enum _Source {
  files(Icons.upload_file, 'Foto, PDF, Word, PowerPoint, testo'),
  gallery(Icons.photo_library_outlined, 'Foto dalla galleria'),
  camera(Icons.photo_camera_outlined, 'Scatta foto');

  const _Source(this.icon, this.label);

  final IconData icon;
  final String label;

  /// Galleria e fotocamera esistono solo sul telefono.
  static List<_Source> get available => Platform.isAndroid ? values : const [files];
}

/// Chiede da dove prendere il materiale: per uno nuovo, o da aggiungere a [to].
Future<void> addMaterial(BuildContext context, {StudyDoc? to}) async {
  // Il recupero di una lezione riscrive il testo: cancellerebbe le aggiunte.
  if (to != null && (recorder.active || recorder.busy) && recorder.doc?.id == to.id) {
    return showMessage(context, 'Prima termina la registrazione della lezione.');
  }
  if (to != null && recorder.pending(to)) {
    return showMessage(context, 'Prima recupera l\'audio non trascritto.');
  }
  final choice = await showModalBottomSheet<Object>(
    context: context,
    showDragHandle: true,
    isScrollControlled: true,
    builder: (context) => SafeArea(
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            for (final (value, icon, label) in [
              ('write', Icons.edit_note, 'Scrivi, detta o incolla testo'),
              for (final s in _Source.available) (s, s.icon, s.label),
              if (to == null) ...[
                ('lecture', Icons.mic_none, 'Registra una lezione'),
                ('shared', Icons.group_outlined, 'Ricevuto da un compagno'),
              ],
            ])
              ListTile(
                leading: Icon(icon),
                title: Text(label),
                onTap: () => Navigator.pop(context, value),
              ),
          ],
        ),
      ),
    ),
  );
  if (choice == null || !context.mounted) return;
  if (choice == 'shared') return importShared(context);
  await Navigator.push(
    context,
    MaterialPageRoute<void>(
      builder: (_) => switch (choice) {
        final _Source source => _ImportPage(source, to),
        'write' => EditPage(appendTo: to),
        _ => const LecturePage(),
      },
    ),
  );
}

/// Raccoglie più file e scatti, poi li legge tutti insieme.
class _ImportPage extends StatefulWidget {
  const _ImportPage(this.source, this.to);

  final _Source source;
  final StudyDoc? to;

  @override
  State<_ImportPage> createState() => _ImportPageState();
}

class _ImportPageState extends State<_ImportPage> {
  final _files = <NamedFile>[];
  final _done = <int, StudyDoc>{};

  /// Durante la lettura: le parti e a che punto è ciascuna.
  List<List<NamedFile>>? _parts;
  List<String> _status = const [];
  final _elapsed = Stopwatch();

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _pick(widget.source));
  }

  Future<void> _pick(_Source source) async {
    try {
      final picked = switch (source) {
        _Source.files => [
          for (final f in await FilePicker.pickFiles(
            type: FileType.custom,
            allowedExtensions: [..._mimeTypes.keys, 'txt', 'md', 'docx', 'pptx'],
          ))
            f.xFile,
        ],
        _Source.gallery => await ImagePicker().pickMultiImage(maxWidth: 2048, imageQuality: 85),
        _Source.camera => [
          ?await ImagePicker().pickImage(
            source: ImageSource.camera,
            maxWidth: 2048,
            imageQuality: 85,
          ),
        ],
      };
      var tooBig = 0;
      for (final file in picked) {
        if (await file.length() > maxRequestBytes) {
          tooBig++;
          continue;
        }
        final extension = file.name.split('.').last.toLowerCase();
        final fallback = source == _Source.files ? 'text/plain' : 'image/jpeg';
        var bytes = await file.readAsBytes();
        // Di Word e PowerPoint si prende il testo, poi valgono come file di testo.
        if (extension == 'docx' || extension == 'pptx') {
          bytes = utf8.encode(officeText(bytes, extension));
        }
        _files.add((file.name, (mimeType: _mimeTypes[extension] ?? fallback, bytes: bytes)));
      }
      if (!mounted) return;
      setState(() {});
      if (tooBig > 0) {
        showMessage(context, 'File oltre i ${maxRequestBytes >> 20} MB non aggiunti: $tooBig.');
      }
    } catch (e) {
      if (mounted) showMessage(context, e);
    }
  }

  Future<void> _read() async {
    final to = widget.to;
    final parts = splitParts(_files);
    setState(() {
      _parts = parts;
      _status = List.filled(parts.length, 'In attesa');
    });
    _elapsed
      ..reset()
      ..start();
    // Il contatore si muove anche mentre si aspetta il modello.
    final tick = Timer.periodic(const Duration(seconds: 1), (_) {
      if (mounted) setState(() {});
    });
    try {
      final read = await readMaterial(
        gemini,
        _files,
        done: _done,
        onStatus: (part, status) {
          if (mounted) setState(() => _status[part] = status);
        },
      );
      to?.append(read.text, read.summary);
      final doc = to ?? read;
      await library.save(doc);
      if (!mounted) return;
      _files.clear();
      if (to != null) return Navigator.pop(context);
      await Navigator.pushReplacement(
        context,
        MaterialPageRoute<void>(builder: (_) => DocPage(doc.id)),
      );
    } catch (e) {
      if (!mounted) return;
      setState(() => _parts = null); // i file restano: si può riprovare
      showMessage(context, e);
    } finally {
      tick.cancel();
      _elapsed.stop();
    }
  }

  Future<void> _leave() async {
    if (_parts != null) return showMessage(context, 'Attendi la fine della lettura.');
    if (_files.isEmpty || await confirm(context, 'Scartare i file scelti?', 'Scarta')) {
      if (mounted) Navigator.pop(context);
    }
  }

  @override
  Widget build(BuildContext context) => PopScope(
    canPop: false,
    onPopInvokedWithResult: (didPop, _) {
      if (!didPop) _leave();
    },
    child: Scaffold(
      appBar: AppBar(title: Text(widget.to == null ? 'Nuovo materiale' : 'Aggiungi materiale')),
      body: _parts != null
          ? _progress(_parts!)
          : PageBody(
              children: [
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    for (final source in _Source.available)
                      OutlinedButton.icon(
                        onPressed: () => _pick(source),
                        icon: Icon(source.icon),
                        label: Text(source.label),
                      ),
                  ],
                ),
                const SizedBox(height: 12),
                for (final entry in _files)
                  Card(
                    key: ObjectKey(entry),
                    child: ListTile(
                      leading: entry.$2.mimeType.startsWith('image/')
                          ? Image.memory(
                              entry.$2.bytes,
                              width: 48,
                              height: 48,
                              cacheWidth: 144,
                              fit: BoxFit.cover,
                            )
                          : const Icon(Icons.description_outlined),
                      title: Text(entry.$1, maxLines: 1, overflow: TextOverflow.ellipsis),
                      trailing: IconButton(
                        tooltip: 'Togli',
                        icon: const Icon(Icons.close, size: 18),
                        onPressed: () => setState(() => _files.remove(entry)),
                      ),
                    ),
                  ),
                const SizedBox(height: 12),
                FilledButton(
                  onPressed: _files.isEmpty ? null : _read,
                  child: Text(
                    _files.isEmpty ? 'Scegli almeno un file' : 'Leggi (${_files.length})',
                  ),
                ),
              ],
            ),
    ),
  );

  Widget _progress(List<List<NamedFile>> parts) {
    final finished = _status.where((s) => s == 'Fatto').length;
    return PageBody(
      children: [
        Semantics(
          liveRegion: true,
          child: Text(
            'Lette $finished parti di ${parts.length}',
            style: Theme.of(context).textTheme.titleMedium,
          ),
        ),
        Text('${_elapsed.elapsed.inSeconds} secondi'),
        const SizedBox(height: 8),
        // Con una parte sola non c'è una percentuale: la barra scorre.
        LinearProgressIndicator(value: finished == 0 ? null : finished / parts.length),
        const SizedBox(height: 12),
        for (final (i, part) in parts.indexed)
          Card(
            child: ListTile(
              leading: switch (_status[i]) {
                'Fatto' => Icon(Icons.check_circle, color: Theme.of(context).colorScheme.primary),
                'In attesa' => const Icon(Icons.schedule),
                'Non riuscita' => const Icon(Icons.error_outline),
                _ => const SizedBox.square(
                  dimension: 22,
                  child: CircularProgressIndicator(strokeWidth: 2.5),
                ),
              },
              title: Text(
                part.length == 1 ? part.first.$1 : '${part.first.$1} e altri ${part.length - 1}',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
              subtitle: Text(_status[i]),
            ),
          ),
      ],
    );
  }
}
