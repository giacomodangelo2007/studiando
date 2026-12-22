import 'dart:io';

import 'package:flutter/services.dart';

/// Il microfono funziona solo con l'app a schermo: durante una sessione lo
/// schermo non deve spegnersi da solo.
Future<void> keepScreenOn(bool on) async {
  if (!Platform.isAndroid && !Platform.isIOS) return;
  await const MethodChannel('ripasso/screen').invokeMethod<void>('keep', on);
}
