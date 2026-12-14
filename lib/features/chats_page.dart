import 'package:flutter/material.dart';

import '../app_state.dart';
import '../data/library.dart';
import '../ui/widgets.dart';
import 'voice_page.dart';
import '../l10n.dart';

String _describe(BuildContext context, Chat chat) {
  final local = chat.date.toLocal();
  final format = MaterialLocalizations.of(context);
  return '${chat.kind} · ${format.formatMediumDate(local)} '
      '${format.formatTimeOfDay(TimeOfDay.fromDateTime(local))}';
}

/// Le conversazioni a voce salvate, dalla più recente.
class ChatsPage extends StatelessWidget {
  const ChatsPage({super.key});

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: Text(tr('Conversazioni', 'Conversations'))),
    body: ListenableBuilder(
      listenable: library,
      builder: (context, _) {
        final chats = library.chats;
        return PageBody(
          children: [
            if (chats.isEmpty)
              EmptyState(
                Icons.forum_outlined,
                tr('Nessuna conversazione', 'No conversations'),
                tr('Quelle a voce vengono salvate qui.', 'Voice conversations are saved here.'),
              ),
            for (final chat in chats)
              Card(
                child: ListTile(
                  title: Text(chat.title),
                  subtitle: Text(_describe(context, chat)),
                  trailing: IconButton(
                    tooltip: tr('Elimina la conversazione', 'Delete conversation'),
                    icon: const Icon(Icons.delete_outline),
                    onPressed: () async {
                      if (await confirm(
                        context,
                        tr('Eliminare la conversazione?', 'Delete this conversation?'),
                        tr('Elimina', 'Delete'),
                      )) {
                        await library.deleteChat(chat.id);
                      }
                    },
                  ),
                  onTap: () => Navigator.push(
                    context,
                    MaterialPageRoute<void>(builder: (_) => _ChatPage(chat)),
                  ),
                ),
              ),
          ],
        );
      },
    ),
  );
}

class _ChatPage extends StatelessWidget {
  const _ChatPage(this.chat);

  final Chat chat;

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: Text(chat.title, overflow: TextOverflow.ellipsis)),
    body: PageBody(
      children: [
        Text(_describe(context, chat), style: Theme.of(context).textTheme.bodySmall),
        for (final turn in chat.turns) Bubble(turn),
      ],
    ),
  );
}
