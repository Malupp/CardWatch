import 'dart:convert';

import 'package:sqflite/sqflite.dart';

import 'wishlist_repository.dart';

/// Backup completo del database in un unico testo JSON.
class BackupService {
  BackupService(this._db);

  final Database _db;

  static const _format = 'cardwatch-backup';
  static const _version = 3;

  /// In ordine di dipendenza: le tabelle riferite vengono prima.
  static const _tables = [
    'printings',
    'binders',
    'owned_cards',
    'market_history',
    'wishlists',
    'wishlist_cards',
    'meta',
  ];

  /// Versione del backup in cui e' comparsa ogni tabella aggiunta dopo la 1.
  static const _addedIn = {
    'market_history': 2,
    'wishlists': 3,
    'wishlist_cards': 3,
  };

  Future<String> export() => _db.transaction((txn) async {
    final tables = <String, Object?>{};
    for (final table in _tables) {
      tables[table] = await txn.query(table);
    }
    return jsonEncode({
      'format': _format,
      'version': _version,
      'tables': tables,
    });
  });

  /// Sostituisce tutti i dati con quelli del backup.
  ///
  /// Lancia [FormatException] se il testo non e' un backup valido. In caso di
  /// errore la transazione viene annullata e i dati attuali restano intatti.
  Future<void> restore(String text) async {
    final root = jsonDecode(text);
    if (root is! Map || root['format'] != _format) {
      throw const FormatException('Non e un backup di CardWatch');
    }
    final version = root['version'];
    if (version is! int || version < 1 || version > _version) {
      throw FormatException('Versione non supportata: $version');
    }
    final tables = root['tables'];
    if (tables is! Map) throw const FormatException('Backup incompleto');

    await _db.transaction((txn) async {
      for (final table in _tables.reversed) {
        await txn.delete(table);
      }
      for (final table in _tables) {
        if (version < (_addedIn[table] ?? 1)) continue;
        final rows = tables[table];
        if (rows is! List) throw FormatException('Manca la tabella $table');
        final columns = await _columns(txn, table);
        // Un invio solo per tabella: riga per riga richiede molti secondi.
        final batch = txn.batch();
        for (final row in rows) {
          if (row is! Map || !columns.containsAll(row.keys)) {
            throw FormatException('Riga non valida in $table');
          }
          batch.insert(table, Map<String, Object?>.from(row));
        }
        await batch.commit(noResult: true);
      }
      if (version < 3) {
        final tracked = tables['tracked_cards'];
        if (tracked is! List) {
          throw const FormatException('Manca la tabella tracked_cards');
        }
        await WishlistRepository.importTracked(txn, tracked.cast<Map>());
      }
    });
  }

  static Future<Set<Object?>> _columns(DatabaseExecutor db, String table) async {
    final info = await db.rawQuery('PRAGMA table_info($table)');
    return {for (final column in info) column['name']};
  }
}
