import 'package:flutter/material.dart';

import '../app_state.dart';
import '../data/library.dart';
import '../ui/widgets.dart';
import '../l10n.dart';

class ResearchPage extends StatefulWidget {
  const ResearchPage({super.key});

  @override
  State<ResearchPage> createState() => _ResearchPageState();
}

class _ResearchPageState extends State<ResearchPage> {
  late final _question = TextEditingController(text: webResearch.question);
  bool _deep = false;

  @override
  void dispose() {
    _question.dispose();
    super.dispose();
  }

  Future<void> _run() async {
    final question = _question.text.trim();
    if (question.isEmpty) return;
    try {
      await webResearch.run(gemini, question, deep: _deep);
    } catch (e) {
      if (mounted) showMessage(context, e);
    }
  }

  Future<void> _save() async {
    await library.save(
      StudyDoc(
        title: webResearch.question,
        subject: tr('Ricerche', 'Research'),
        text: webResearch.answer,
      ),
    );
    if (mounted) showMessage(context, tr('Salvata tra i materiali.', 'Saved to your materials.'));
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: webResearch,
    builder: (context, _) => PageBody(
      children: [
        TextField(
          controller: _question,
          minLines: 2,
          maxLines: 6,
          decoration: InputDecoration(
            labelText: tr('Cosa vuoi cercare sul web?', 'What do you want to search the web for?'),
            alignLabelWithHint: true,
            suffixIcon: MicButton(_question),
          ),
        ),
        const SizedBox(height: 8),
        SwitchListTile(
          contentPadding: EdgeInsets.zero,
          title: Text(tr('Ricerca approfondita', 'Deep search')),
          subtitle: Text(
            tr('Più completa, ma richiede più tempo.', 'More thorough, but takes longer.'),
          ),
          value: _deep,
          onChanged: (v) => setState(() => _deep = v),
        ),
        FilledButton.icon(
          onPressed: webResearch.busy ? null : _run,
          icon: const Icon(Icons.travel_explore),
          label: Text(webResearch.busy ? tr('Sto cercando…', 'Searching…') : tr('Cerca', 'Search')),
        ),
        const SizedBox(height: 16),
        if (webResearch.busy) const LinearProgressIndicator(),
        if (webResearch.error.isNotEmpty)
          Text(webResearch.error, style: TextStyle(color: Theme.of(context).colorScheme.error)),
        if (webResearch.answer.isNotEmpty) ...[
          Markdown(webResearch.answer),
          const SizedBox(height: 16),
          OutlinedButton.icon(
            onPressed: _save,
            icon: const Icon(Icons.bookmark_add_outlined),
            label: Text(tr('Salva tra i materiali', 'Save to materials')),
          ),
        ],
      ],
    ),
  );
}
