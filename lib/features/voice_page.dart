import 'package:flutter/material.dart';

import '../app_state.dart';
import '../data/library.dart';
import '../ui/widgets.dart';
import '../voice/voice_session.dart';
import 'chats_page.dart';

/// Apre la conversazione su un materiale, a tutto schermo.
Future<void> openVoice(BuildContext context, VoiceMode mode, StudyDoc doc) async {
  Navigator.push(
    context,
    MaterialPageRoute<void>(
      builder: (_) => Scaffold(
        appBar: AppBar(title: Text(doc.title)),
        body: const VoicePage(),
      ),
    ),
  );
  try {
    await voice.start(mode, doc);
  } catch (e) {
    if (context.mounted) showMessage(context, e);
  }
}

class VoicePage extends StatefulWidget {
  const VoicePage({super.key});

  @override
  State<VoicePage> createState() => _VoicePageState();
}

class _VoicePageState extends State<VoicePage> {
  VoiceMode _mode = VoiceMode.tutor;
  String? _docId;

  Future<void> _start() async {
    final doc = library[_docId ?? ''];
    if (_mode != VoiceMode.tutor && doc == null) {
      return showMessage(context, 'Scegli prima il materiale.');
    }
    try {
      await voice.start(_mode, doc);
    } catch (e) {
      if (mounted) showMessage(context, e);
    }
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: Listenable.merge([voice, library]),
    builder: (context, _) {
      final theme = Theme.of(context);
      final idle = !voice.active && !voice.busy;
      return PageBody(
        children: [
          if (idle) ...[
            SegmentedButton<VoiceMode>(
              // Con il testo ingrandito le tre voci in riga si spezzano.
              direction: MediaQuery.textScalerOf(context).scale(14) > 19
                  ? Axis.vertical
                  : Axis.horizontal,
              segments: [
                for (final m in VoiceMode.values)
                  ButtonSegment(
                    value: m,
                    label: Text(m.label, textAlign: TextAlign.center),
                  ),
              ],
              selected: {_mode},
              showSelectedIcon: false,
              onSelectionChanged: (s) => setState(() => _mode = s.first),
            ),
            const SizedBox(height: 12),
            if (_mode != VoiceMode.tutor)
              DropdownMenu<String>(
                expandedInsets: EdgeInsets.zero,
                label: const Text('Materiale'),
                initialSelection: library[_docId ?? ''] == null ? null : _docId,
                onSelected: (id) => _docId = id,
                dropdownMenuEntries: [
                  for (final d in library.docs) DropdownMenuEntry(value: d.id, label: d.title),
                ],
              ),
            const SizedBox(height: 12),
          ],
          if (idle && library.chats.isNotEmpty)
            TextButton.icon(
              onPressed: () => Navigator.push(
                context,
                MaterialPageRoute<void>(builder: (_) => const ChatsPage()),
              ),
              icon: const Icon(Icons.history),
              label: const Text('Conversazioni passate'),
            ),
          if (voice.status.isNotEmpty)
            Semantics(
              liveRegion: true,
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 8),
                child: Text(
                  voice.status,
                  style: theme.textTheme.titleMedium,
                  textAlign: TextAlign.center,
                ),
              ),
            ),
          if (voice.busy) const LinearProgressIndicator(),
          const SizedBox(height: 8),
          if (voice.active)
            FilledButton.icon(
              style: FilledButton.styleFrom(backgroundColor: theme.colorScheme.error),
              onPressed: voice.stop,
              icon: const Icon(Icons.stop),
              label: const Text('Termina'),
            )
          else if (!voice.busy)
            FilledButton.icon(
              onPressed: _start,
              icon: const Icon(Icons.mic),
              label: const Text('Inizia a parlare'),
            ),
          if (voice.canEvaluate) ...[
            const SizedBox(height: 8),
            OutlinedButton(onPressed: voice.evaluate, child: const Text('Valuta le risposte')),
          ],
          if (voice.outcome case final result?)
            Card(
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      '${result.kind}: ${result.score.toStringAsFixed(1)} su 10',
                      style: theme.textTheme.headlineSmall,
                    ),
                    const SizedBox(height: 8),
                    Markdown(result.report),
                  ],
                ),
              ),
            ),
          if (voice.turns.isEmpty && idle)
            const EmptyState(
              Icons.graphic_eq,
              'Parla con il tuo tutor',
              'Tieni l\'app aperta: se esci, la conversazione termina.',
            ),
          for (final turn in voice.turns) Bubble(turn),
        ],
      );
    },
  );
}

class Bubble extends StatelessWidget {
  const Bubble(this.turn, {super.key});

  final Turn turn;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Align(
      alignment: turn.mine ? Alignment.centerRight : Alignment.centerLeft,
      child: Container(
        constraints: const BoxConstraints(maxWidth: 560),
        margin: const EdgeInsets.only(top: 10),
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
        decoration: BoxDecoration(
          color: turn.mine ? scheme.primaryContainer : scheme.surfaceContainerLow,
          borderRadius: BorderRadius.circular(14),
          border: turn.mine ? null : Border.all(color: scheme.outlineVariant),
        ),
        child: turn.markdown ? Markdown(turn.text) : SelectableText(turn.text.trim()),
      ),
    );
  }
}
