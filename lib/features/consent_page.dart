import 'dart:async';

import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import '../app_state.dart';
import '../ui/widgets.dart';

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
            Text('Prima di iniziare', style: theme.textTheme.headlineMedium),
            const SizedBox(height: 16),
            const Text(
              'Per creare riassunti, quiz e interrogazioni, Studiando invia a Google (API '
              'Gemini) con la tua chiave i testi, le foto e i documenti che carichi, le '
              'domande che scrivi e l\'audio del microfono quando parli o registri.\n\n'
              'Le risposte sono scritte da un\'intelligenza artificiale e possono contenere '
              'errori: controllale. Non caricare dati sensibili e registra una lezione solo '
              'con il permesso di chi parla.',
            ),
            TextButton(
              onPressed: openPrivacy,
              child: const Text('Leggi l\'informativa sulla privacy'),
            ),
            CheckboxListTile(
              contentPadding: EdgeInsets.zero,
              controlAffinity: ListTileControlAffinity.leading,
              title: const Text('Ho almeno 18 anni'),
              value: _adult,
              onChanged: (v) => setState(() => _adult = v!),
            ),
            const SizedBox(height: 8),
            FilledButton(
              onPressed: _adult ? () => settings.save(accepted: true) : null,
              child: const Text('Accetto e continuo'),
            ),
          ],
        ),
      ),
    );
  }
}
