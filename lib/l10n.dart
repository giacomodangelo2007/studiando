/// Italiano e inglese: ogni testo sta accanto alla sua traduzione.
library;

import 'dart:ui';

bool english = false;

/// [code] è `it`, `en` o vuoto per seguire la lingua del dispositivo.
void useLanguage(String code) {
  final language = code.isEmpty ? PlatformDispatcher.instance.locale.languageCode : code;
  english = language != 'it';
}

String tr(String it, String en) => english ? en : it;
