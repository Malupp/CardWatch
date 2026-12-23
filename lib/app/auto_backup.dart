import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../data/library.dart';
import 'device.dart';

/// Copie automatiche della raccolta, fuori dai dati dell'app: restano sul
/// telefono anche se viene disinstallata.
class AutoBackup extends ChangeNotifier {
  AutoBackup(this._device, {this._preferences});

  static const _enabledKey = 'auto_backup';
  static const _lastKey = 'auto_backup_day';
  static const _interval = Duration(days: 7);
  static const _copies = 3;

  final Device _device;
  final SharedPreferences? _preferences;

  bool get isAvailable => _device.isAndroid;
  bool get isEnabled => _preferences?.getBool(_enabledKey) ?? true;

  /// Giorno dell'ultima copia, `yyyy-MM-dd`.
  String? get lastDay => _preferences?.getString(_lastKey);

  Future<void> setEnabled(bool value) async {
    await _preferences?.setBool(_enabledKey, value);
    notifyListeners();
  }

  /// Una copia alla settimana, se attiva.
  Future<void> saveIfDue(Library library, {DateTime? now}) async {
    if (!isEnabled) return;
    final today = now ?? DateTime.now();
    final last = DateTime.tryParse(lastDay ?? '');
    if (last != null && today.difference(last) < _interval) return;
    await save(library, now: today);
  }

  /// Restituisce `false` se la copia serviva ma non e' stata creata.
  Future<bool> save(Library library, {DateTime? now}) async {
    if (!isAvailable) return false;
    // Una raccolta vuota non deve prendere il posto di copie buone.
    if (library.cards.isEmpty &&
        library.binders.isEmpty &&
        library.wishlistCards.isEmpty) {
      return true;
    }
    final day = (now ?? DateTime.now()).toIso8601String().substring(0, 10);
    try {
      final saved = await _device.saveBackup(
        'cardwatch-auto-$day.json',
        utf8.encode(await library.exportBackup()),
        keep: _copies,
      );
      if (!saved) return false;
      await _preferences?.setString(_lastKey, day);
      notifyListeners();
      return true;
    } catch (error) {
      debugPrint('Backup automatico non riuscito: $error');
      return false;
    }
  }
}
