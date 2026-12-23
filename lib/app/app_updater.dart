import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';

import 'device.dart';

class AppRelease {
  const AppRelease({
    required this.version,
    required this.notes,
    required this.apk,
    required this.size,
  });

  final String version;
  final String notes;
  final Uri apk;

  /// In byte.
  final int size;
}

/// Cerca nuove versioni fra le Releases di GitHub e le installa.
class AppUpdater {
  AppUpdater(
    this._device, {
    http.Client? client,
    this._preferences,
    this.version = const String.fromEnvironment('CARDWATCH_VERSION'),
    Directory? folder,
  }) : _client = client ?? http.Client(),
       _folder = folder ?? Directory('${Directory.systemTemp.path}/updates');

  static final _latest = Uri.https(
    'api.github.com',
    '/repos/Malupp/CardWatch/releases/latest',
  );
  static const _checkedKey = 'update_checked_day';

  final Device _device;
  final http.Client _client;
  final SharedPreferences? _preferences;
  final Directory _folder;

  /// Versione installata, vuota nelle build di prova.
  final String version;

  bool get isAvailable => version.isNotEmpty && _device.isAndroid;

  /// Versione piu' recente di questa, `null` se non c'e'.
  ///
  /// Con [daily] chiede a GitHub al massimo una volta al giorno.
  Future<AppRelease?> check({bool daily = false, DateTime? now}) async {
    if (!isAvailable) return null;
    final today = (now ?? DateTime.now()).toIso8601String().substring(0, 10);
    if (daily && _preferences?.getString(_checkedKey) == today) return null;
    final response = await _client
        .get(
          _latest,
          headers: {
            'User-Agent': 'CardWatch/$version',
            'Accept': 'application/vnd.github+json',
          },
        )
        .timeout(const Duration(seconds: 15));
    // 404: non c'e' ancora nessuna versione pubblicata.
    if (response.statusCode != 200 && response.statusCode != 404) {
      throw HttpException('Risposta ${response.statusCode}');
    }
    await _preferences?.setString(_checkedKey, today);
    if (response.statusCode == 404) return null;

    final json =
        jsonDecode(utf8.decode(response.bodyBytes)) as Map<String, dynamic>;
    final latest = (json['tag_name'] as String).replaceFirst('v', '');
    if (!isNewer(latest, version)) return null;
    final apk = (json['assets'] as List).cast<Map>().where(
      (asset) => (asset['name'] as String).endsWith('.apk'),
    ).firstOrNull;
    if (apk == null) return null;
    return AppRelease(
      version: latest,
      notes: (json['body'] as String? ?? '').trim(),
      apk: Uri.parse(apk['browser_download_url'] as String),
      size: apk['size'] as int,
    );
  }

  static bool isNewer(String candidate, String current) {
    List<int> parts(String version) => [
      for (final part in version.split('.')) int.tryParse(part) ?? 0,
    ];
    final first = parts(candidate);
    final second = parts(current);
    for (var i = 0; i < first.length || i < second.length; i++) {
      final a = i < first.length ? first[i] : 0;
      final b = i < second.length ? second[i] : 0;
      if (a != b) return a > b;
    }
    return false;
  }

  /// Scarica l'APK. [onProgress] va da 0 a 1 e restituisce `false` per
  /// annullare; in quel caso il risultato e' `null`.
  Future<File?> download(
    AppRelease release,
    bool Function(double value) onProgress,
  ) async {
    // Le versioni scaricate in precedenza non servono piu'.
    if (_folder.existsSync()) await _folder.delete(recursive: true);
    await _folder.create(recursive: true);
    final file = File('${_folder.path}/CardWatch-${release.version}.apk');
    final response = await _client
        .send(http.Request('GET', release.apk))
        .timeout(const Duration(seconds: 30));
    if (response.statusCode != 200) {
      throw HttpException('Risposta ${response.statusCode}');
    }
    final sink = file.openWrite();
    var received = 0;
    try {
      await for (final chunk in response.stream.timeout(
        const Duration(seconds: 30),
      )) {
        sink.add(chunk);
        received += chunk.length;
        if (!onProgress((received / release.size).clamp(0, 1))) return null;
      }
    } finally {
      await sink.close();
    }
    if (received != release.size) {
      throw const HttpException('Download incompleto');
    }
    return file;
  }

  /// Android verifica che la firma sia la stessa dell'app installata.
  Future<void> install(File apk) => _device.installApk(apk.path);
}
