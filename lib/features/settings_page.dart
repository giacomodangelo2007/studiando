import 'dart:convert';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import '../app_state.dart';
import '../ui/widgets.dart';
import 'consent_page.dart';
import '../l10n.dart';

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

  Future<void> _export() => runTask(context, tr('Esporto…', 'Exporting…'), () async {
    final saved = await FilePicker.saveFile(
      fileName: 'studiando-backup.json',
      bytes: utf8.encode(library.exportJson()),
      mimeType: 'application/json',
    );
    if (saved != null && mounted) showMessage(context, tr('Backup salvato.', 'Backup saved.'));
  });

  Future<void> _import() => runTask(context, tr('Importo…', 'Importing…'), () async {
    final file = await FilePicker.pickFile(type: FileType.custom, allowedExtensions: ['json']);
    if (file == null) return;
    final count = await library.importJson(utf8.decode(await file.xFile.readAsBytes()));
    if (!mounted) return;
    showMessage(
      context,
      plural(
        count,
        tr('materiale aggiunto o aggiornato.', 'material added or updated.'),
        tr('materiali aggiunti o aggiornati.', 'materials added or updated.'),
      ),
    );
  });

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: Text(tr('Impostazioni', 'Settings'))),
    body: ListenableBuilder(
      listenable: settings,
      builder: (context, _) {
        final theme = Theme.of(context);
        return PageBody(
          children: [
            Text(tr('Chiave API Gemini', 'Gemini API key'), style: theme.textTheme.titleMedium),
            const SizedBox(height: 8),
            Text(
              tr(
                'Studiando usa Gemini di Google con la tua chiave personale, che serve per '
                    'riassunti, flashcard, quiz e voce. Apri AI Studio, accedi con Google, scegli '
                    '"Crea chiave API", copiala e incollala qui. Limiti ed eventuali costi '
                    'dipendono dal tuo piano Google.',
                'Studiando uses Google Gemini with your own key, needed for summaries, flashcards, quizzes and voice. Open AI Studio, sign in with Google, choose "Create API key", copy it and paste it here. Limits and any costs depend on your Google plan.',
              ),
            ),
            TextButton.icon(
              onPressed: () => launchUrl(
                Uri.https('aistudio.google.com', '/apikey'),
                mode: LaunchMode.externalApplication,
              ),
              icon: const Icon(Icons.open_in_new),
              label: Text(tr('Apri AI Studio', 'Open AI Studio')),
            ),
            TextField(
              controller: _key,
              obscureText: true,
              autocorrect: false,
              enableSuggestions: false,
              decoration: InputDecoration(
                labelText: tr('Incolla la chiave di AI Studio', 'Paste your AI Studio key'),
              ),
            ),
            const SizedBox(height: 8),
            Text(
              tr(
                'Resta cifrata su questo dispositivo e non finisce nei backup.',
                'It stays encrypted on this device and is not included in backups.',
              ),
              style: theme.textTheme.bodySmall,
            ),
            const SizedBox(height: 8),
            FilledButton(
              onPressed: () async {
                await settings.save(apiKey: _key.text);
                if (context.mounted) showMessage(context, tr('Chiave salvata.', 'Key saved.'));
              },
              child: Text(tr('Salva chiave', 'Save key')),
            ),
            const SizedBox(height: 24),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: Text(tr('Uso le cuffie', "I'm using headphones")),
              subtitle: Text(
                tr(
                  'Il microfono resta aperto e puoi interrompere il tutor.',
                  'The microphone stays open and you can interrupt the tutor.',
                ),
              ),
              value: settings.headphones,
              onChanged: (v) => settings.save(headphones: v),
            ),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: Text(tr('Conserva l\'audio delle lezioni', 'Keep lecture audio')),
              subtitle: Text(
                tr('Circa 115 MB per ora di registrazione.', 'About 115 MB per hour of recording.'),
              ),
              value: settings.keepAudio,
              onChanged: (v) => settings.save(keepAudio: v),
            ),
            const SizedBox(height: 16),
            Text(tr('Lingua', 'Language'), style: theme.textTheme.titleMedium),
            const SizedBox(height: 8),
            SegmentedButton<String>(
              segments: [
                ButtonSegment(value: '', label: Text(tr('Automatica', 'Automatic'))),
                const ButtonSegment(value: 'it', label: Text('Italiano')),
                const ButtonSegment(value: 'en', label: Text('English')),
              ],
              selected: {settings.language},
              showSelectedIcon: false,
              onSelectionChanged: (s) => settings.save(language: s.first),
            ),
            const SizedBox(height: 16),
            Text('Backup', style: theme.textTheme.titleMedium),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                OutlinedButton(onPressed: _export, child: Text(tr('Esporta', 'Export'))),
                OutlinedButton(onPressed: _import, child: Text(tr('Importa', 'Import'))),
              ],
            ),
            const SizedBox(height: 16),
            ListTile(
              contentPadding: EdgeInsets.zero,
              title: Text(tr('Informativa sulla privacy', 'Privacy policy')),
              trailing: Icon(Icons.open_in_new),
              onTap: openPrivacy,
            ),
            ListTile(
              contentPadding: EdgeInsets.zero,
              title: Text(tr('Segnala una risposta offensiva', 'Report an offensive answer')),
              trailing: const Icon(Icons.flag_outlined),
              onTap: () => launchUrl(
                Uri(
                  scheme: 'mailto',
                  path: 'giacomo.dangelo2007@gmail.com',
                  query: 'subject=Studiando%3A%20segnalazione',
                ),
              ),
            ),
            ListTile(
              contentPadding: EdgeInsets.zero,
              title: Text(tr('Revoca il consenso', 'Withdraw consent')),
              trailing: const Icon(Icons.block),
              onTap: () async {
                if (!await confirm(
                  context,
                  tr(
                    'Revocare il consenso? L\'app non invierà più nulla finché non accetti di nuovo.',
                    'Withdraw consent? The app will send nothing until you accept again.',
                  ),
                  tr('Revoca', 'Withdraw'),
                )) {
                  return;
                }
                await voice.stop();
                await recorder.stop();
                if (!context.mounted) return;
                Navigator.popUntil(context, (route) => route.isFirst);
                await settings.save(accepted: false);
              },
            ),
            ListTile(
              contentPadding: EdgeInsets.zero,
              title: Text(tr('Licenze dei componenti', 'Component licences')),
              trailing: const Icon(Icons.chevron_right),
              onTap: () => showLicensePage(context: context, applicationName: 'Studiando'),
            ),
          ],
        );
      },
    ),
  );
}
