import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

import '../l10n.dart';

/// Preferenze; la chiave API resta nell'archivio cifrato del sistema.
class Settings extends ChangeNotifier {
  // Su iOS la chiave non deve passare a un altro dispositivo con i backup.
  static const _storage = FlutterSecureStorage(
    iOptions: IOSOptions(accessibility: KeychainAccessibility.first_unlock_this_device),
  );

  /// Il portachiavi di iOS sopravvive alla disinstallazione: alla prima
  /// apertura si svuota, così chiave e consenso non ritornano.
  Future<void> clearAfterReinstall(Directory folder) async {
    final marker = File('${folder.path}/installed');
    if (await marker.exists()) return;
    await _storage.deleteAll();
    await marker.create(recursive: true);
  }

  String apiKey = '';

  /// Con le cuffie il microfono resta aperto e si può interrompere il modello.
  bool headphones = false;
  bool keepAudio = false;

  /// Informativa accettata e maggiore età confermata.
  bool accepted = false;

  /// `it`, `en` o vuota per seguire il dispositivo.
  String language = '';

  Future<void> load() async {
    language = await _storage.read(key: 'language') ?? '';
    useLanguage(language);
    apiKey = await _storage.read(key: 'apiKey') ?? '';
    headphones = await _storage.read(key: 'headphones') == 'true';
    keepAudio = await _storage.read(key: 'keepAudio') == 'true';
    accepted = await _storage.read(key: 'accepted') == 'true';
  }

  Future<void> save({
    String? apiKey,
    bool? headphones,
    bool? keepAudio,
    bool? accepted,
    String? language,
  }) async {
    this.language = language ?? this.language;
    useLanguage(this.language);
    this.apiKey = apiKey?.trim() ?? this.apiKey;
    this.headphones = headphones ?? this.headphones;
    this.keepAudio = keepAudio ?? this.keepAudio;
    this.accepted = accepted ?? this.accepted;
    notifyListeners();
    await _storage.write(key: 'apiKey', value: this.apiKey);
    await _storage.write(key: 'headphones', value: '${this.headphones}');
    await _storage.write(key: 'keepAudio', value: '${this.keepAudio}');
    await _storage.write(key: 'accepted', value: '${this.accepted}');
    await _storage.write(key: 'language', value: this.language);
  }
}
