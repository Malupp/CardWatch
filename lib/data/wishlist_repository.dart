import 'dart:math';

import 'package:sqflite/sqflite.dart';
import 'package:uuid/uuid.dart';

import '../domain/printing.dart';
import '../domain/wishlist.dart';
import 'collection_repository.dart';
import 'price_guide.dart';

/// Wishlist, prezzi obiettivo e avvisi.
class WishlistRepository {
  WishlistRepository(this._db);

  final Database _db;

  static const _selectCards = '''
SELECT p.*, w.id AS wish_id, w.wishlist_id, w.is_foil, w.quantity,
       w.target_cents, w.alerted,
       (SELECT IFNULL(SUM(o.quantity), 0) FROM owned_cards o
        WHERE o.printing_id = w.printing_id AND o.is_foil = w.is_foil) AS owned
FROM wishlist_cards w JOIN printings p ON p.id = w.printing_id''';

  Future<List<Wishlist>> wishlists() async {
    final rows = await _db.query('wishlists', orderBy: 'created_at, rowid');
    return rows.map(Wishlist.fromRow).toList();
  }

  Future<List<WishlistCard>> cards() async {
    final rows = await _db.rawQuery(
      '$_selectCards ORDER BY w.created_at, w.rowid',
    );
    return rows.map(WishlistCard.fromRow).toList();
  }

  Future<String> create({required String gameId, required String name}) =>
      _insertWishlist(_db, gameId: gameId, name: name);

  Future<void> rename(String id, String name) => _db.update(
    'wishlists',
    {'name': name},
    where: 'id = ?',
    whereArgs: [id],
  );

  Future<void> delete(Iterable<String> ids) => _db.transaction((txn) async {
    for (final id in ids) {
      await txn.delete('wishlists', where: 'id = ?', whereArgs: [id]);
    }
  });

  /// Aggiunge copie; se la carta c'e' gia' ne aumenta il numero.
  Future<void> add(
    String wishlistId, {
    required Printing printing,
    required bool isFoil,
    int quantity = 1,
    int? targetCents,
  }) => _db.transaction((txn) async {
    await CollectionRepository.upsertPrinting(txn, printing);
    final updated = await txn.rawUpdate(
      'UPDATE wishlist_cards SET quantity = quantity + ?, '
      'target_cents = IFNULL(?, target_cents), alerted = 0 '
      'WHERE wishlist_id = ? AND printing_id = ? AND is_foil = ?',
      [quantity, targetCents, wishlistId, printing.id, isFoil ? 1 : 0],
    );
    if (updated > 0) return;
    await _insertCard(
      txn,
      wishlistId: wishlistId,
      printingId: printing.id,
      isFoil: isFoil,
      quantity: quantity,
      targetCents: targetCents,
    );
  });

  /// Aggiunge una copia di ogni carta, saltando quelle gia' in lista.
  Future<void> addAll(
    String wishlistId,
    Iterable<({Printing printing, bool isFoil})> cards,
  ) => _db.transaction((txn) async {
    // Un invio solo: un set intero, carta per carta, richiede vari secondi.
    final batch = txn.batch();
    for (final card in cards) {
      CollectionRepository.queuePrinting(batch, card.printing);
      batch.insert(
        'wishlist_cards',
        _cardRow(
          wishlistId: wishlistId,
          printingId: card.printing.id,
          isFoil: card.isFoil,
          quantity: 1,
        ),
        conflictAlgorithm: ConflictAlgorithm.ignore,
      );
    }
    await batch.commit(noResult: true);
  });

  Future<void> setQuantity(String cardId, int quantity) => _db.update(
    'wishlist_cards',
    {'quantity': quantity},
    where: 'id = ?',
    whereArgs: [cardId],
  );

  /// Un nuovo obiettivo riattiva l'avviso.
  Future<void> setTarget(String cardId, int? cents) => _db.update(
    'wishlist_cards',
    {'target_cents': cents, 'alerted': 0},
    where: 'id = ?',
    whereArgs: [cardId],
  );

  Future<void> remove(String cardId) =>
      _db.delete('wishlist_cards', where: 'id = ?', whereArgs: [cardId]);

  /// Carte appena scese al prezzo obiettivo.
  ///
  /// Ognuna compare una volta sola, finche' il prezzo non risale sopra
  /// l'obiettivo. Quelle gia' possedute non generano avvisi.
  Future<List<WishlistAlert>> collectAlerts(PriceGuide guide) =>
      _db.transaction((txn) async {
        final alerts = <WishlistAlert>[];
        final rows = await txn.rawQuery(
          '$_selectCards WHERE w.target_cents IS NOT NULL',
        );
        for (final row in rows) {
          final card = WishlistCard.fromRow(row);
          final id = card.printing.cardmarketId;
          final price = id == null
              ? null
              : guide.price(id, isFoil: card.isFoil);
          // Senza prezzo non si sa nulla: lo stato dell'avviso resta com'e'.
          if (price?.main == null) continue;
          final reached = card.isTargetReached(price);
          final alerted = row['alerted'] == 1;
          if (reached == alerted) continue;
          if (reached && missingCopies(card, row['owned']! as int) == 0) {
            continue;
          }
          await txn.update(
            'wishlist_cards',
            {'alerted': reached ? 1 : 0},
            where: 'id = ?',
            whereArgs: [card.id],
          );
          if (reached) {
            alerts.add(WishlistAlert(card: card, priceCents: price!.main!));
          }
        }
        return alerts;
      });

  /// Porta in una wishlist le carte monitorate dalle versioni precedenti.
  ///
  /// La stessa stampa poteva comparire piu' volte, per lingua e condizione:
  /// resta una voce sola, con l'obiettivo piu' alto.
  static Future<void> importTracked(
    DatabaseExecutor db,
    Iterable<Map<Object?, Object?>> rows,
  ) async {
    final targets = <(String, bool), int?>{};
    for (final row in rows) {
      final key = (row['printing_id']! as String, row['is_foil'] == 1);
      final target = row['target_cents'] as int?;
      final current = targets[key];
      targets[key] = target == null || current == null
          ? target ?? current
          : max(target, current);
    }
    if (targets.isEmpty) return;
    final wishlistId = await _insertWishlist(
      db,
      gameId: GameIds.magic,
      name: 'Monitorate',
    );
    for (final MapEntry(key: (printingId, isFoil), :value) in targets.entries) {
      await _insertCard(
        db,
        wishlistId: wishlistId,
        printingId: printingId,
        isFoil: isFoil,
        quantity: 1,
        targetCents: value,
      );
    }
  }

  static Future<String> _insertWishlist(
    DatabaseExecutor db, {
    required String gameId,
    required String name,
  }) async {
    final id = const Uuid().v4();
    await db.insert('wishlists', {
      'id': id,
      'game_id': gameId,
      'name': name,
      'created_at': DateTime.now().toUtc().toIso8601String(),
    });
    return id;
  }

  static Future<void> _insertCard(
    DatabaseExecutor db, {
    required String wishlistId,
    required String printingId,
    required bool isFoil,
    required int quantity,
    int? targetCents,
  }) => db.insert(
    'wishlist_cards',
    _cardRow(
      wishlistId: wishlistId,
      printingId: printingId,
      isFoil: isFoil,
      quantity: quantity,
      targetCents: targetCents,
    ),
    conflictAlgorithm: ConflictAlgorithm.ignore,
  );

  static Map<String, Object?> _cardRow({
    required String wishlistId,
    required String printingId,
    required bool isFoil,
    required int quantity,
    int? targetCents,
  }) => {
    'id': const Uuid().v4(),
    'wishlist_id': wishlistId,
    'printing_id': printingId,
    'is_foil': isFoil ? 1 : 0,
    'quantity': quantity,
    'target_cents': targetCents,
    'created_at': DateTime.now().toUtc().toIso8601String(),
  };
}
