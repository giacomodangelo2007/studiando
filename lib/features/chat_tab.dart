import 'package:flutter/material.dart';

import '../app_state.dart';
import '../data/library.dart';
import '../study/study_ai.dart';
import '../ui/widgets.dart';
import 'voice_page.dart';
import '../l10n.dart';

/// Domande scritte sul materiale, con le fonti. La conversazione resta salvata.
class ChatTab extends StatefulWidget {
  const ChatTab(this.doc, {super.key});

  final StudyDoc doc;

  @override
  State<ChatTab> createState() => _ChatTabState();
}

class _ChatTabState extends State<ChatTab> {
  final _question = TextEditingController();
  bool _busy = false;
  Chat? _fresh;

  Chat? get _chat =>
      _fresh ??
      library.chats.where((c) => c.docId == widget.doc.id && c.kind == 'Chat').firstOrNull;

  @override
  void dispose() {
    _question.dispose();
    super.dispose();
  }

  Future<void> _send() async {
    final question = _question.text.trim();
    if (question.isEmpty || _busy) return;
    final doc = widget.doc;
    final chat = _chat ?? Chat(doc.title, 'Chat', [], docId: doc.id);
    final history = [...chat.turns];
    final asked = Turn(question, mine: true);
    setState(() {
      _busy = true;
      chat.turns.add(asked);
    });
    _question.clear();
    try {
      await library.saveChat(chat);
      final answer = await askMaterial(gemini, library, doc, history, question);
      chat.turns.add(Turn(answer, mine: false, markdown: true));
      await library.saveChat(chat);
      _fresh = null;
    } catch (e) {
      chat.turns.remove(asked);
      if (chat.turns.isEmpty) await library.deleteChat(chat.id);
      if (!mounted) return;
      _question.text = question;
      showMessage(context, e);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final turns = _chat?.turns ?? const [];
    return Column(
      children: [
        Expanded(
          child: PageBody(
            children: [
              if (turns.isEmpty)
                EmptyState(
                  Icons.chat_outlined,
                  tr('Chiedi al materiale', 'Ask your material'),
                  tr(
                    'Le risposte indicano i passi da cui vengono.',
                    'Answers point to the passages they come from.',
                  ),
                )
              else
                Align(
                  alignment: Alignment.centerRight,
                  child: TextButton.icon(
                    onPressed: _busy
                        ? null
                        : () => setState(
                            () => _fresh = Chat(widget.doc.title, 'Chat', [], docId: widget.doc.id),
                          ),
                    icon: const Icon(Icons.add_comment_outlined),
                    label: Text(tr('Nuova chat', 'New chat')),
                  ),
                ),
              for (final turn in turns) Bubble(turn),
              if (_busy)
                const Padding(padding: EdgeInsets.all(12), child: LinearProgressIndicator()),
            ],
          ),
        ),
        InputBar(_question, hint: tr('Fai una domanda', 'Ask a question'), onSend: _send),
      ],
    );
  }
}
