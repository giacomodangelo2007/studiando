import 'dart:async';

import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import '../app_state.dart';
import '../ui/widgets.dart';
import '../l10n.dart';

void openPrivacy() => unawaited(
  launchUrl(Uri.https('studiando-f7009.web.app', '/privacy'), mode: LaunchMode.externalApplication),
);

/// Prima di tutto il resto: cosa esce dal dispositivo, età e consenso.
class ConsentPage extends StatefulWidget {
  const ConsentPage({super.key});

  @override
  State<ConsentPage> createState() => _ConsentPageState();
}

class _ConsentPageState extends State<ConsentPage> {
  bool _adult = false;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Scaffold(
      body: SafeArea(
        child: PageBody(
          children: [
            const SizedBox(height: 24),
            Text(
              tr('Prima di iniziare', 'Before you start'),
              style: theme.textTheme.headlineMedium,
            ),
            const SizedBox(height: 16),
            Text(
              tr(
                'Per creare riassunti, quiz e interrogazioni, Studiando invia a Google (API '
                    'Gemini) con la tua chiave i testi, le foto e i documenti che carichi, le '
                    'domande che scrivi e l\'audio del microfono quando parli o registri.\n\n'
                    'Le risposte sono scritte da un\'intelligenza artificiale e possono contenere '
                    'errori: controllale. Non caricare dati sensibili e registra una lezione solo '
                    'con il permesso di chi parla.',
                'To create summaries, quizzes and oral exams, Studiando sends Google (Gemini API), using your key, the texts, photos and documents you upload, the questions you type and the microphone audio when you talk or record.\n\n'
                    'Answers are written by an artificial intelligence and may contain mistakes: check them. Do not upload sensitive data, and record a lecture only with the permission of the speaker.',
              ),
            ),
            TextButton(
              onPressed: openPrivacy,
              child: Text(tr('Leggi l\'informativa sulla privacy', 'Read the privacy policy')),
            ),
            CheckboxListTile(
              contentPadding: EdgeInsets.zero,
              controlAffinity: ListTileControlAffinity.leading,
              title: Text(tr('Ho almeno 18 anni', 'I am at least 18')),
              value: _adult,
              onChanged: (v) => setState(() => _adult = v!),
            ),
            const SizedBox(height: 8),
            FilledButton(
              onPressed: _adult ? () => settings.save(accepted: true) : null,
              child: Text(tr('Accetto e continuo', 'Accept and continue')),
            ),
          ],
        ),
      ),
    );
  }
}
