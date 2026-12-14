import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_markdown_plus/flutter_markdown_plus.dart';
import 'package:url_launcher/url_launcher.dart';

import '../app_state.dart';
import '../gemini/live.dart';
import '../gemini/models.dart';
import '../l10n.dart';

void showMessage(BuildContext context, Object message) {
  ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('$message')));
}

String plural(int n, String one, String many) => '$n ${n == 1 ? one : many}';

/// Esegue un lavoro lungo con un avviso di attesa; gli errori diventano un messaggio.
Future<T?> runTask<T>(BuildContext context, String label, Future<T> Function() task) async {
  final navigator = Navigator.of(context, rootNavigator: true);
  final messenger = ScaffoldMessenger.of(context);
  final dialog = DialogRoute<void>(
    context: context,
    barrierDismissible: false,
    builder: (context) => PopScope(
      canPop: false,
      child: AlertDialog(
        content: Row(
          children: [
            const SizedBox.square(
              dimension: 22,
              child: CircularProgressIndicator(strokeWidth: 2.5),
            ),
            const SizedBox(width: 18),
            Flexible(child: Text(label)),
          ],
        ),
      ),
    ),
  );
  unawaited(navigator.push(dialog));
  try {
    return await task();
  } catch (e) {
    messenger.showSnackBar(SnackBar(content: Text('$e')));
    return null;
  } finally {
    navigator.removeRoute(dialog);
  }
}

Future<bool> confirm(BuildContext context, String title, String action) async =>
    await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(title),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: Text(tr('Annulla', 'Cancel')),
          ),
          FilledButton(onPressed: () => Navigator.pop(context, true), child: Text(action)),
        ],
      ),
    ) ??
    false;

/// Colonna centrata e leggibile anche su schermi larghi.
class PageBody extends StatelessWidget {
  const PageBody({super.key, required this.children, this.bottomSpace = 24});

  final List<Widget> children;
  final double bottomSpace;

  @override
  Widget build(BuildContext context) => Align(
    alignment: Alignment.topCenter,
    child: ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: 760),
      child: ListView(padding: EdgeInsets.fromLTRB(20, 12, 20, bottomSpace), children: children),
    ),
  );
}

class EmptyState extends StatelessWidget {
  const EmptyState(this.icon, this.title, this.hint, {super.key, this.action});

  final IconData icon;
  final String title;
  final String hint;
  final Widget? action;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 56, horizontal: 16),
      child: Column(
        children: [
          Icon(icon, size: 40, color: theme.colorScheme.primary),
          const SizedBox(height: 16),
          Text(title, style: theme.textTheme.headlineSmall, textAlign: TextAlign.center),
          const SizedBox(height: 6),
          Text(hint, style: theme.textTheme.bodySmall, textAlign: TextAlign.center),
          if (action != null) ...[const SizedBox(height: 20), action!],
        ],
      ),
    );
  }
}

/// Markdown con link apribili nel browser (solo http e https). Le immagini non
/// si caricano: un testo ricevuto o generato non deve poter contattare un sito.
class Markdown extends StatelessWidget {
  const Markdown(this.data, {super.key});

  final String data;

  @override
  Widget build(BuildContext context) => MarkdownBody(
    data: data,
    selectable: true,
    imageBuilder: (_, _, alt) => Text(alt ?? ''),
    onTapLink: (_, href, _) {
      final uri = Uri.tryParse(href ?? '');
      if (uri != null && (uri.scheme == 'https' || uri.scheme == 'http')) {
        unawaited(launchUrl(uri, mode: LaunchMode.externalApplication));
      }
    },
  );
}

/// Schede scorrevoli: sfuma il bordo oltre il quale ce ne sono altre.
class FadedTabBar extends StatefulWidget implements PreferredSizeWidget {
  const FadedTabBar(this.tabBar, {super.key});

  final TabBar tabBar;

  @override
  Size get preferredSize => tabBar.preferredSize;

  @override
  State<FadedTabBar> createState() => _FadedTabBarState();
}

class _FadedTabBarState extends State<FadedTabBar> {
  bool _before = false, _after = false;

  bool _update(ScrollMetrics metrics) {
    final before = metrics.extentBefore > 1, after = metrics.extentAfter > 1;
    if (before != _before || after != _after) {
      setState(() {
        _before = before;
        _after = after;
      });
    }
    return false;
  }

  @override
  Widget build(BuildContext context) => NotificationListener<ScrollMetricsNotification>(
    onNotification: (n) => _update(n.metrics),
    child: NotificationListener<ScrollUpdateNotification>(
      onNotification: (n) => _update(n.metrics),
      child: ShaderMask(
        blendMode: BlendMode.dstIn,
        shaderCallback: (bounds) => LinearGradient(
          colors: [
            _before ? Colors.transparent : Colors.black,
            Colors.black,
            Colors.black,
            _after ? Colors.transparent : Colors.black,
          ],
          stops: const [0, 0.12, 0.85, 1],
        ).createShader(bounds),
        child: widget.tabBar,
      ),
    ),
  );
}

/// Dettatura in un campo di testo con la trascrizione dal vivo.
class MicButton extends StatefulWidget {
  const MicButton(this.controller, {super.key});

  final TextEditingController controller;

  @override
  State<MicButton> createState() => _MicButtonState();
}

class _MicButtonState extends State<MicButton> {
  LiveSession? _session;
  StreamSubscription<Object>? _audio, _events;

  bool get _on => _session != null;

  Future<void> _start() async {
    try {
      claimMic();
      final session = LiveSession(gemini.apiKey, Models.transcribeLive, transcriptionSetup);
      dictating = true;
      setState(() => _session = session);
      _events = session.events.listen((event) {
        if (event case UserText(:final text, interim: false)) {
          final current = widget.controller.text;
          final space = current.isEmpty || current.endsWith(' ') ? '' : ' ';
          widget.controller.text = '$current$space${text.trim()}';
        }
      });
      await session.connect();
      final stream = await mic.start(conversation: true);
      if (!mounted || _session != session) return mic.stop();
      _audio = stream.listen(session.sendAudio);
    } catch (e) {
      if (!mounted) return;
      if (_on) await _stop(wait: false);
      if (mounted) showMessage(context, e);
    }
  }

  Future<void> _stop({bool wait = true}) async {
    final session = _session;
    if (session == null) return;
    _session = null;
    if (mounted) setState(() {});
    await _audio?.cancel();
    await mic.stop();
    dictating = false;
    session.endAudio();
    // Lascia arrivare le ultime parole.
    if (wait) await Future<void>.delayed(const Duration(seconds: 2));
    await _events?.cancel();
    await session.close();
  }

  @override
  void dispose() {
    unawaited(_stop(wait: false));
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => IconButton(
    tooltip: _on ? tr('Ferma la dettatura', 'Stop dictation') : tr('Detta', 'Dictate'),
    isSelected: _on,
    icon: const Icon(Icons.mic_none),
    selectedIcon: Icon(Icons.stop_circle, color: Theme.of(context).colorScheme.error),
    onPressed: _on ? _stop : _start,
  );
}

/// Chiede uno o più testi; null se si annulla.
Future<List<String>?> askText(
  BuildContext context,
  String title,
  List<String> labels, {
  List<String> initial = const [],
  bool dictate = false,
}) => showDialog<List<String>>(
  context: context,
  builder: (_) => _TextDialog(title, labels, initial, dictate),
);

class _TextDialog extends StatefulWidget {
  const _TextDialog(this.title, this.labels, this.initial, this.dictate);

  final String title;
  final List<String> labels, initial;
  final bool dictate;

  @override
  State<_TextDialog> createState() => _TextDialogState();
}

class _TextDialogState extends State<_TextDialog> {
  late final _fields = [
    for (var i = 0; i < widget.labels.length; i++)
      TextEditingController(text: i < widget.initial.length ? widget.initial[i] : ''),
  ];

  @override
  void dispose() {
    for (final field in _fields) {
      field.dispose();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: Text(widget.title),
    scrollable: true,
    content: SizedBox(
      width: 420,
      child: Column(
        children: [
          for (final (i, field) in _fields.indexed)
            TextField(
              controller: field,
              autofocus: i == 0,
              minLines: 1,
              maxLines: 5,
              decoration: InputDecoration(
                labelText: widget.labels[i],
                suffixIcon: widget.dictate ? MicButton(field) : null,
              ),
            ),
        ],
      ),
    ),
    actions: [
      TextButton(onPressed: () => Navigator.pop(context), child: Text(tr('Annulla', 'Cancel'))),
      FilledButton(
        onPressed: () => Navigator.pop(context, [for (final f in _fields) f.text.trim()]),
        child: const Text('OK'),
      ),
    ],
  );
}

/// Campo in fondo alla schermata, con dettatura e invio.
class InputBar extends StatelessWidget {
  const InputBar(this.controller, {super.key, required this.hint, required this.onSend});

  final TextEditingController controller;
  final String hint;
  final VoidCallback onSend;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(12, 4, 12, 8),
    child: Row(
      children: [
        Expanded(
          child: TextField(
            controller: controller,
            minLines: 1,
            maxLines: 4,
            textInputAction: TextInputAction.send,
            onSubmitted: (_) => onSend(),
            decoration: InputDecoration(hintText: hint),
          ),
        ),
        MicButton(controller),
        IconButton(tooltip: tr('Invia', 'Send'), icon: const Icon(Icons.send), onPressed: onSend),
      ],
    ),
  );
}
