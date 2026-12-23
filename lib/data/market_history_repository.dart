import 'package:sqflite/sqflite.dart';

import '../domain/printing.dart';
import '../domain/valuation.dart';
import 'price_guide.dart';

/// Storico giornaliero dei prezzi Cardmarket delle carte che interessano.
class MarketHistoryRepository {
  MarketHistoryRepository(this._db);

  final Database _db;

  /// Salva il prezzo del giorno. Ripetibile: ogni giorno ha un solo valore.
  Future<void> record(PriceGuide guide, Iterable<Printing> printings) async {
    final batch = _db.batch();
    for (final id in {for (final p in printings) ?p.cardmarketId}) {
      final normal = guide.price(id, isFoil: false)?.main;
      final foil = guide.price(id, isFoil: true)?.main;
      if (normal == null && foil == null) continue;
      batch.insert('market_history', {
        'cardmarket_id': id,
        'day': guide.day,
        'cents': normal,
        'foil_cents': foil,
      }, conflictAlgorithm: ConflictAlgorithm.replace);
    }
    await batch.commit(noResult: true);
  }

  Future<List<MarketPoint>> all() => _read();

  Future<List<MarketPoint>> of(int cardmarketId) =>
      _read(where: 'cardmarket_id = ?', arguments: [cardmarketId]);

  Future<List<MarketPoint>> _read({
    String? where,
    List<Object?>? arguments,
  }) async {
    final rows = await _db.query(
      'market_history',
      where: where,
      whereArgs: arguments,
      orderBy: 'day',
    );
    return [
      for (final row in rows)
        MarketPoint(
          cardmarketId: row['cardmarket_id']! as int,
          day: row['day']! as String,
          cents: row['cents'] as int?,
          foilCents: row['foil_cents'] as int?,
        ),
    ];
  }
}
