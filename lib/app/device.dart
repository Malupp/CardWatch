import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/services.dart';

/// Funzioni di Android che Flutter non offre.
class Device {
  static const _channel = MethodChannel('cardwatch/device');

  bool get isAndroid => Platform.isAndroid;

  /// Chiede ad Android di installare l'APK. L'utente deve confermare.
  Future<void> installApk(String path) =>
      _channel.invokeMethod('installApk', {'path': path});

  /// Salva in `Download/CardWatch` e tiene solo gli ultimi [keep] file.
  ///
  /// Restituisce `false` se Android e' precedente alla versione 10.
  Future<bool> saveBackup(
    String name,
    Uint8List content, {
    required int keep,
  }) async =>
      await _channel.invokeMethod<bool>('saveBackup', {
        'name': name,
        'content': content,
        'keep': keep,
      }) ??
      false;
}
