import 'package:flutter/material.dart';

import '../app_state.dart';
import '../data/library.dart';
import '../study/study_ai.dart';
import '../ui/widgets.dart';
import '../l10n.dart';

String get _voiceHint => tr(
  'Detta o scrivi: che mappa vuoi, o cosa cambiare',
  'Dictate or type: which map you want, or what to change',
);

/// Le mappe di un materiale, con i tre modi di crearne una.
class MapsTab extends StatelessWidget {
  const MapsTab(this.doc, {super.key});

  final StudyDoc doc;

  void _open(BuildContext context, MapNode root) =>
      Navigator.push(context, MaterialPageRoute<void>(builder: (_) => MapPage(doc.id, root)));

  Future<void> _generate(BuildContext context, String request) async {
    final map = await runTask(context, tr('Disegno la mappa…', 'Drawing the map…'), () async {
      final map = await makeMap(gemini, doc, request: request);
      doc.maps.add(map);
      await library.save(doc);
      return map;
    });
    if (map != null && context.mounted) _open(context, map);
  }

  @override
  Widget build(BuildContext context) => PageBody(
    children: [
      Wrap(
        spacing: 8,
        runSpacing: 8,
        children: [
          FilledButton.icon(
            onPressed: () => _generate(context, ''),
            icon: const Icon(Icons.auto_awesome),
            label: Text(tr('Crea in automatico', 'Create automatically')),
          ),
          OutlinedButton.icon(
            onPressed: () async {
              final text = await askText(context, tr('Che mappa vuoi?', 'Which map do you want?'), [
                _voiceHint,
              ], dictate: true);
              if (text != null && text.first.isNotEmpty && context.mounted) {
                await _generate(context, text.first);
              }
            },
            icon: const Icon(Icons.mic_none),
            label: Text(tr('Crea a voce', 'Create by voice')),
          ),
          OutlinedButton.icon(
            onPressed: () async {
              final map = MapNode(doc.title);
              doc.maps.add(map);
              await library.save(doc);
              if (context.mounted) _open(context, map);
            },
            icon: const Icon(Icons.edit_outlined),
            label: Text(tr('Vuota, a mano', 'Blank, by hand')),
          ),
        ],
      ),
      const SizedBox(height: 12),
      if (doc.maps.isEmpty)
        EmptyState(
          Icons.account_tree_outlined,
          tr('Nessuna mappa', 'No maps'),
          tr(
            'Mappe mentali e schemi del materiale, tutti modificabili.',
            'Mind maps and outlines of the material, all editable.',
          ),
        ),
      for (final map in doc.maps)
        Card(
          child: ListTile(
            leading: const Icon(Icons.account_tree_outlined),
            title: Text(map.text),
            subtitle: Text(plural(map.size, tr('nodo', 'node'), tr('nodi', 'nodes'))),
            onTap: () => _open(context, map),
          ),
        ),
    ],
  );
}

/// Editor di una mappa: vista grafica o a schema; si tocca un nodo per cambiarlo.
class MapPage extends StatefulWidget {
  const MapPage(this.docId, this.root, {super.key});

  final String docId;
  final MapNode root;

  @override
  State<MapPage> createState() => _MapPageState();
}

class _MapPageState extends State<MapPage> {
  final _request = TextEditingController();
  bool _outline = false;

  MapNode get _root => widget.root;
  StudyDoc get _doc => library[widget.docId]!;

  @override
  void dispose() {
    _request.dispose();
    super.dispose();
  }

  Future<void> _change(void Function() edit) async {
    setState(edit);
    try {
      await library.save(_doc);
    } catch (e) {
      if (mounted) showMessage(context, tr('Modifica non salvata: $e', 'Change not saved: $e'));
    }
  }

  /// Modifica chiesta a voce o a parole; si può annullare.
  Future<void> _apply() async {
    final request = _request.text.trim();
    if (request.isEmpty) return;
    final changed = await runTask(
      context,
      tr('Modifico la mappa…', 'Editing the map…'),
      () => makeMap(gemini, _doc, request: request, current: _root),
    );
    if (changed == null || !mounted) return;
    final before = MapNode.fromJson(_root.toJson());
    _request.clear();
    await _change(() => _root.replaceWith(changed));
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(tr('Mappa modificata', 'Map updated')),
        action: SnackBarAction(
          label: tr('Annulla', 'Undo'),
          onPressed: () => _change(() => _root.replaceWith(before)),
        ),
      ),
    );
  }

  Future<String?> _ask(String title, [String initial = '']) async {
    final text = await askText(
      context,
      title,
      [tr('Testo', 'Text')],
      initial: [initial],
      dictate: true,
    );
    return text == null || text.first.isEmpty ? null : text.first;
  }

  Future<void> _edit(MapNode node) async {
    final parent = _root.parentOf(node);
    final siblings = parent?.children;
    final index = siblings?.indexOf(node) ?? 0;
    final choice = await showModalBottomSheet<String>(
      context: context,
      showDragHandle: true,
      isScrollControlled: true,
      builder: (context) => SafeArea(
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              for (final (value, icon, label) in [
                ('rename', Icons.edit_outlined, tr('Cambia testo', 'Change text')),
                ('child', Icons.subdirectory_arrow_right, tr('Aggiungi un ramo', 'Add a branch')),
                if (parent != null) ...[
                  ('sibling', Icons.add, tr('Aggiungi accanto', 'Add alongside')),
                  if (index > 0) ('up', Icons.arrow_upward, tr('Sposta su', 'Move up')),
                  if (index < siblings!.length - 1)
                    ('down', Icons.arrow_downward, tr('Sposta giù', 'Move down')),
                  (
                    'move',
                    Icons.drive_file_move_outlined,
                    tr('Sposta sotto un altro nodo', 'Move under another node'),
                  ),
                  (
                    'delete',
                    Icons.delete_outline,
                    tr('Elimina il nodo e i suoi rami', 'Delete node and its branches'),
                  ),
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
    if (choice == null || !mounted) return;
    switch (choice) {
      case 'rename':
        final text = await _ask(tr('Cambia testo', 'Change text'), node.text);
        if (text != null) await _change(() => node.text = text);
      case 'child' || 'sibling':
        final text = await _ask(tr('Nuovo nodo', 'New node'));
        if (text == null) return;
        await _change(() {
          if (choice == 'child') {
            node.children.add(MapNode(text));
          } else {
            siblings!.insert(index + 1, MapNode(text));
          }
        });
      case 'up' || 'down':
        await _change(() {
          siblings!.removeAt(index);
          siblings.insert(index + (choice == 'up' ? -1 : 1), node);
        });
      case 'move':
        final target = await showDialog<MapNode>(
          context: context,
          builder: (context) => SimpleDialog(
            title: Text(tr('Sposta sotto…', 'Move under…')),
            children: [
              for (final (other, depth) in _root.walk())
                // Non sotto se stesso o un proprio ramo.
                if (!node.walk().any((n) => n.$1 == other) && other != parent)
                  SimpleDialogOption(
                    onPressed: () => Navigator.pop(context, other),
                    child: Padding(
                      padding: EdgeInsets.only(left: 16.0 * depth),
                      child: Text(other.text),
                    ),
                  ),
            ],
          ),
        );
        if (target == null) return;
        await _change(() {
          siblings!.remove(node);
          target.children.add(node);
        });
      case 'delete':
        await _change(() => siblings!.remove(node));
    }
  }

  Future<void> _delete() async {
    if (!await confirm(
      context,
      tr('Eliminare la mappa "${_root.text}"?', 'Delete the map "${_root.text}"?'),
      tr('Elimina', 'Delete'),
    )) {
      return;
    }
    final doc = _doc..maps.remove(_root);
    if (mounted) Navigator.pop(context);
    await library.save(doc);
  }

  Widget _box(MapNode node, int depth) {
    final scheme = Theme.of(context).colorScheme;
    return ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: 220),
      child: Material(
        color: switch (depth) {
          0 => scheme.primaryContainer,
          1 => scheme.secondaryContainer,
          _ => scheme.surfaceContainerHigh,
        },
        borderRadius: BorderRadius.circular(10),
        child: InkWell(
          borderRadius: BorderRadius.circular(10),
          onTap: () => _edit(node),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
            child: Text(node.text),
          ),
        ),
      ),
    );
  }

  /// Il nodo a sinistra, i suoi rami in colonna a destra, uniti da linee.
  Widget _branch(MapNode node, int depth) {
    final line = Theme.of(context).colorScheme.outline;
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        _box(node, depth),
        if (node.children.isNotEmpty) ...[
          Container(width: 16, height: 1.5, color: line),
          Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              for (final (i, child) in node.children.indexed)
                CustomPaint(
                  painter: _Link(line, first: i == 0, last: i == node.children.length - 1),
                  child: Padding(
                    padding: const EdgeInsets.only(left: 16, top: 4, bottom: 4),
                    child: _branch(child, depth + 1),
                  ),
                ),
            ],
          ),
        ],
      ],
    );
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      title: Text(_root.text, overflow: TextOverflow.ellipsis),
      actions: [
        IconButton(
          tooltip: _outline ? tr('Vista mappa', 'Map view') : tr('Vista schema', 'Outline view'),
          icon: Icon(_outline ? Icons.account_tree_outlined : Icons.format_list_bulleted),
          onPressed: () => setState(() => _outline = !_outline),
        ),
        IconButton(
          tooltip: tr('Elimina la mappa', 'Delete map'),
          icon: const Icon(Icons.delete_outline),
          onPressed: _delete,
        ),
      ],
    ),
    body: Column(
      children: [
        Expanded(
          child: _outline
              ? PageBody(
                  children: [
                    for (final (node, depth) in _root.walk())
                      Padding(
                        padding: EdgeInsets.only(left: 24.0 * depth, top: 6),
                        child: Align(alignment: Alignment.centerLeft, child: _box(node, depth)),
                      ),
                  ],
                )
              : InteractiveViewer(
                  constrained: false,
                  boundaryMargin: const EdgeInsets.all(400),
                  minScale: 0.3,
                  child: Padding(padding: const EdgeInsets.all(24), child: _branch(_root, 0)),
                ),
        ),
        SafeArea(
          top: false,
          child: InputBar(_request, hint: _voiceHint, onSend: _apply),
        ),
      ],
    ),
  );
}

/// Il tratto verticale e quello orizzontale che portano a un ramo.
class _Link extends CustomPainter {
  _Link(this.color, {required this.first, required this.last});

  final Color color;
  final bool first, last;

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = color
      ..strokeWidth = 1.5;
    final middle = size.height / 2;
    canvas.drawLine(Offset(0, first ? middle : 0), Offset(0, last ? middle : size.height), paint);
    canvas.drawLine(Offset(0, middle), Offset(16, middle), paint);
  }

  @override
  bool shouldRepaint(_Link old) => old.first != first || old.last != last || old.color != color;
}
