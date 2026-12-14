import 'dart:convert';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import '../app_state.dart';
import '../ui/widgets.dart';
import 'consent_page.dart';

class SettingsPage extends StatefulWidget {
  const SettingsPage({super.key});

  @override
  State<SettingsPage> createState() => _SettingsPageState();
}

class _SettingsPageState extends State<SettingsPage> {
  late final _key = TextEditingController(text: settings.apiKey);

  @override
  void dispose() {
    _key.dispose();
    super.dispose();
  }

  Future<void> _export() => runTask(context, 'Esporto…', () async {
    final saved = await FilePicker.saveFile(
      fileName: 'studiando-backup.json',
      bytes: utf8.encode(library.exportJson()),
      mimeType: 'application/json',
    );
    if (saved != null && mounted) showMessage(context, 'Backup salvato.');
  });

  Future<void> _import() => runTask(context, 'Importo…', () async {
    final file = await FilePicker.pickFile(type: FileType.custom, allowedExtensions: ['json']);
    if (file == null) return;
    final count = await library.importJson(utf8.decode(await file.xFile.readAsBytes()));
    if (!mounted) return;
    showMessage(
      context,
      plural(count, 'materiale aggiunto o aggiornato.', 'materiali aggiunti o aggiornati.'),
    );
  });

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Impostazioni')),
    body: ListenableBuilder(
      listenable: settings,
      builder: (context, _) {
        final theme = Theme.of(context);
        return PageBody(
          children: [
            Text('Chiave API Gemini', style: theme.textTheme.titleMedium),
            const SizedBox(height: 8),
            const Text(
              'Serve per riassunti, flashcard, quiz e voce. È gratuita: apri AI Studio, '
              'accedi con Google, scegli "Crea chiave API", copiala e incollala qui.',
            ),
            TextButton.icon(
              onPressed: () => launchUrl(
                Uri.https('aistudio.google.com', '/apikey'),
                mode: LaunchMode.externalApplication,
              ),
              icon: const Icon(Icons.open_in_new),
              label: const Text('Apri AI Studio'),
            ),
            TextField(
              controller: _key,
              obscureText: true,
              autocorrect: false,
              enableSuggestions: false,
              decoration: const InputDecoration(labelText: 'Incolla la chiave di AI Studio'),
            ),
            const SizedBox(height: 8),
            Text(
              'Resta cifrata su questo dispositivo e non finisce nei backup.',
              style: theme.textTheme.bodySmall,
            ),
            const SizedBox(height: 8),
            FilledButton(
              onPressed: () async {
                await settings.save(apiKey: _key.text);
                if (context.mounted) showMessage(context, 'Chiave salvata.');
              },
              child: const Text('Salva chiave'),
            ),
            const SizedBox(height: 24),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text('Uso le cuffie'),
              subtitle: const Text('Il microfono resta aperto e puoi interrompere il tutor.'),
              value: settings.headphones,
              onChanged: (v) => settings.save(headphones: v),
            ),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text('Conserva l\'audio delle lezioni'),
              subtitle: const Text('Circa 115 MB per ora di registrazione.'),
              value: settings.keepAudio,
              onChanged: (v) => settings.save(keepAudio: v),
            ),
            const SizedBox(height: 16),
            Text('Backup', style: theme.textTheme.titleMedium),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                OutlinedButton(onPressed: _export, child: const Text('Esporta')),
                OutlinedButton(onPressed: _import, child: const Text('Importa')),
              ],
            ),
            const SizedBox(height: 16),
            const ListTile(
              contentPadding: EdgeInsets.zero,
              title: Text('Informativa sulla privacy'),
              trailing: Icon(Icons.open_in_new),
              onTap: openPrivacy,
            ),
            ListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text('Licenze dei componenti'),
              trailing: const Icon(Icons.chevron_right),
              onTap: () => showLicensePage(context: context, applicationName: 'Studiando'),
            ),
          ],
        );
      },
    ),
  );
}
