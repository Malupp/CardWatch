import 'dart:convert';

import 'package:sqflite/sqflite.dart';

/// Backup completo del database in un unico testo JSON.
class BackupService {
  BackupService(this._db);

  final Database _db;

  static const _format = 'cardwatch-backup';
  static const _version = 2;

  /// In ordine di dipendenza: le tabelle riferite vengono prima.
  static const _tables = [
    'printings',
    'binders',
    'owned_cards',
    'tracked_cards',
    'price_points',
    'market_history',
    'meta',
  ];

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
    if (version != 1 && version != _version) {
      throw FormatException('Versione non supportata: $version');
    }
    final tables = root['tables'];
    if (tables is! Map) throw const FormatException('Backup incompleto');

    await _db.transaction((txn) async {
      for (final table in _tables.reversed) {
        await txn.delete(table);
      }
      for (final table in _tables) {
        // La versione 1 non aveva ancora lo storico di mercato.
        if (version == 1 && table == 'market_history') continue;
        final rows = tables[table];
        if (rows is! List) throw FormatException('Manca la tabella $table');
        final columns = await _columns(txn, table);
        for (final row in rows) {
          if (row is! Map || !columns.containsAll(row.keys)) {
            throw FormatException('Riga non valida in $table');
          }
          await txn.insert(table, Map<String, Object?>.from(row));
        }
      }
    });
  }

  static Future<Set<Object?>> _columns(DatabaseExecutor db, String table) async {
    final info = await db.rawQuery('PRAGMA table_info($table)');
    return {for (final column in info) column['name']};
  }
}
