import 'package:sqflite/sqflite.dart';
import 'package:uuid/uuid.dart';

import '../domain/printing.dart';
import '../domain/tracked_card.dart';
import 'collection_repository.dart';

/// Carte monitorate e storico dei prezzi.
class TrackingRepository {
  TrackingRepository(this._db);

  final Database _db;

  Future<List<TrackedCard>> trackedCards() async {
    final rows = await _db.rawQuery('''
SELECT p.*, t.id AS tracked_id, t.source, t.is_foil, t.language,
       t.card_condition, t.target_cents, t.last_success_at, t.last_error
FROM tracked_cards t JOIN printings p ON p.id = t.printing_id
ORDER BY t.created_at, t.rowid''');
    return rows.map(TrackedCard.fromRow).toList();
  }

  Future<String> track({
    required Printing printing,
    required PriceSource source,
    bool isFoil = false,
    String? language,
    String? condition,
    int? targetCents,
  }) => _db.transaction((txn) async {
    await CollectionRepository.upsertPrinting(txn, printing);
    return insertTracked(
      txn,
      printingId: printing.id,
      source: source,
      isFoil: isFoil,
      language: language,
      condition: condition,
      targetCents: targetCents,
    );
  });

  Future<void> setTarget(String trackedId, int? cents) => _db.update(
    'tracked_cards',
    {'target_cents': cents},
    where: 'id = ?',
    whereArgs: [trackedId],
  );

  Future<void> untrack(String trackedId) =>
      _db.delete('tracked_cards', where: 'id = ?', whereArgs: [trackedId]);

  /// Registra un controllo riuscito. Un solo prezzo per giorno: vince l'ultimo.
  Future<void> recordPrice(String trackedId, int cents, DateTime at) =>
      _db.transaction((txn) async {
        await insertPrice(txn, trackedId, cents, at);
        await txn.update(
          'tracked_cards',
          {'last_success_at': at.toUtc().toIso8601String(), 'last_error': null},
          where: 'id = ?',
          whereArgs: [trackedId],
        );
      });

  /// Registra un controllo fallito, conservando l'ultimo prezzo valido.
  Future<void> recordFailure(String trackedId, String error) => _db.update(
    'tracked_cards',
    {'last_error': error},
    where: 'id = ?',
    whereArgs: [trackedId],
  );

  Future<List<PricePoint>> history(String trackedId) async {
    final rows = await _db.query(
      'price_points',
      where: 'tracked_id = ?',
      whereArgs: [trackedId],
      orderBy: 'day',
    );
    return [
      for (final row in rows)
        PricePoint(day: row['day']! as String, cents: row['cents']! as int),
    ];
  }

  /// Ultimo prezzo noto di ogni carta monitorata.
  Future<Map<String, int>> latestPrices() async {
    final rows = await _db.rawQuery('''
SELECT tracked_id, cents FROM price_points p
WHERE day = (SELECT MAX(day) FROM price_points WHERE tracked_id = p.tracked_id)''');
    return {
      for (final row in rows) row['tracked_id']! as String: row['cents']! as int,
    };
  }

  // --- Scritture condivise con l'import dei vecchi dati ---

  static Future<String> insertTracked(
    DatabaseExecutor db, {
    required String printingId,
    required PriceSource source,
    required bool isFoil,
    String? language,
    String? condition,
    int? targetCents,
  }) async {
    final id = const Uuid().v4();
    await db.insert('tracked_cards', {
      'id': id,
      'printing_id': printingId,
      'source': source.name,
      'language': language,
      'card_condition': condition,
      'is_foil': isFoil ? 1 : 0,
      'target_cents': targetCents,
      'created_at': DateTime.now().toUtc().toIso8601String(),
    });
    return id;
  }

  static Future<void> insertPrice(
    DatabaseExecutor db,
    String trackedId,
    int cents,
    DateTime at,
  ) => db.insert('price_points', {
    'tracked_id': trackedId,
    'day': at.toLocal().toIso8601String().substring(0, 10),
    'cents': cents,
  }, conflictAlgorithm: ConflictAlgorithm.replace);
}
