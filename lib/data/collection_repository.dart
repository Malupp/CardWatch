import 'package:sqflite/sqflite.dart';
import 'package:uuid/uuid.dart';

import '../domain/binder.dart';
import '../domain/owned_card.dart';
import '../domain/printing.dart';

/// Raccoglitori e carte possedute.
class CollectionRepository {
  CollectionRepository(this._db);

  final Database _db;

  static const _selectOwned = '''
SELECT p.*, o.id AS owned_id, o.quantity, o.is_foil, o.language,
       o.card_condition, o.binder_id, o.slot
FROM owned_cards o JOIN printings p ON p.id = o.printing_id''';

  Future<List<Binder>> binders() async {
    final rows = await _db.query('binders', orderBy: 'created_at, rowid');
    return rows.map(Binder.fromRow).toList();
  }

  Future<String> createBinder({
    required String gameId,
    required String name,
    BinderFormat format = BinderFormat.grid3x3,
    BinderCover cover = BinderCover.black,
  }) => insertBinder(
    _db,
    gameId: gameId,
    name: name,
    format: format,
    cover: cover,
  );

  /// Cambiando formato le carte conservano la tasca assoluta: cambia solo
  /// l'impaginazione.
  Future<void> updateBinder(
    String binderId, {
    required String name,
    required BinderFormat format,
    required BinderCover cover,
  }) async {
    final updated = await _db.update(
      'binders',
      {'name': name, 'format': format.name, 'cover': cover.name},
      where: 'id = ?',
      whereArgs: [binderId],
    );
    if (updated == 0) throw StateError('Raccoglitore inesistente: $binderId');
  }

  /// Elimina i raccoglitori. Le carte tornano "da sistemare", oppure con
  /// [withCards] vengono eliminate anche loro.
  Future<void> deleteBinders(
    Iterable<String> binderIds, {
    bool withCards = false,
  }) => _db.transaction((txn) async {
    for (final id in binderIds) {
      if (withCards) {
        await txn.delete('owned_cards', where: 'binder_id = ?', whereArgs: [id]);
      } else {
        await txn.update(
          'owned_cards',
          {'binder_id': null, 'slot': null},
          where: 'binder_id = ?',
          whereArgs: [id],
        );
      }
      await txn.delete('binders', where: 'id = ?', whereArgs: [id]);
    }
  });

  Future<void> removeCards(Iterable<String> cardIds) =>
      _db.transaction((txn) async {
        final batch = txn.batch();
        for (final id in cardIds) {
          batch.delete('owned_cards', where: 'id = ?', whereArgs: [id]);
        }
        await batch.commit(noResult: true);
      });

  Future<List<OwnedCard>> cardsIn(String binderId) async {
    final rows = await _db.rawQuery(
      '$_selectOwned WHERE o.binder_id = ? ORDER BY o.slot',
      [binderId],
    );
    return rows.map(OwnedCard.fromRow).toList();
  }

  Future<List<OwnedCard>> unplacedCards({String? gameId}) async {
    final rows = await _db.rawQuery(
      '$_selectOwned WHERE o.binder_id IS NULL'
      '${gameId == null ? '' : ' AND p.game_id = ?'}'
      ' ORDER BY o.created_at, o.rowid',
      [?gameId],
    );
    return rows.map(OwnedCard.fromRow).toList();
  }

  /// Tutte le carte possedute, in ordine di inserimento.
  Future<List<OwnedCard>> allCards() async {
    final rows = await _db.rawQuery(
      '$_selectOwned ORDER BY o.created_at, o.rowid',
    );
    return rows.map(OwnedCard.fromRow).toList();
  }

  Future<List<OwnedCard>> cardsWithIds(List<String> ids) async {
    final marks = List.filled(ids.length, '?').join(', ');
    final rows = await _db.rawQuery(
      '$_selectOwned WHERE o.id IN ($marks)',
      ids,
    );
    return rows.map(OwnedCard.fromRow).toList();
  }

  Future<void> setCardmarketIds(Map<String, int> ids) async {
    final batch = _db.batch();
    for (final MapEntry(:key, :value) in ids.entries) {
      batch.update(
        'printings',
        {'cardmarket_id': value},
        where: 'id = ?',
        whereArgs: [key],
      );
    }
    await batch.commit(noResult: true);
  }

  /// Stampe Magic della v1 non ancora abbinate a Scryfall.
  Future<List<Printing>> printingsToReview() async {
    final rows = await _db.query(
      'printings',
      where: "game_id = ? AND id NOT LIKE 'scryfall:%'",
      whereArgs: [GameIds.magic],
      orderBy: 'name, set_name',
    );
    return rows.map(Printing.fromRow).toList();
  }

  /// Sostituisce una stampa ovunque sia usata, nella raccolta e nelle wishlist.
  Future<void> replacePrinting(String oldId, Printing replacement) {
    if (oldId == replacement.id) {
      throw ArgumentError.value(oldId, 'oldId', 'stampa identica');
    }
    return _db.transaction((txn) async {
      await upsertPrinting(txn, replacement);
      for (final table in ['owned_cards', 'wishlist_cards']) {
        await txn.update(
          table,
          {'printing_id': replacement.id},
          where: 'printing_id = ?',
          whereArgs: [oldId],
          conflictAlgorithm: ConflictAlgorithm.ignore,
        );
      }
      // Restano solo i doppioni: la stampa giusta era gia' nella wishlist.
      await txn.delete(
        'wishlist_cards',
        where: 'printing_id = ?',
        whereArgs: [oldId],
      );
      await txn.delete('printings', where: 'id = ?', whereArgs: [oldId]);
    });
  }

  /// Aggiunge copie alla raccolta e restituisce l'id della carta.
  ///
  /// Se esiste gia' una voce identica (stampa, lingua, condizione, finitura)
  /// ne aumenta la quantita', ovunque si trovi.
  Future<String> addCard({
    required Printing printing,
    int quantity = 1,
    bool isFoil = false,
    String? language,
    String? condition,
  }) {
    if (quantity < 1) {
      throw ArgumentError.value(quantity, 'quantity', 'deve essere positiva');
    }
    return _db.transaction((txn) async {
      await upsertPrinting(txn, printing);
      final existing = await txn.query(
        'owned_cards',
        columns: ['id'],
        where:
            'printing_id = ? AND is_foil = ? '
            "AND IFNULL(language, '') = ? AND IFNULL(card_condition, '') = ?",
        whereArgs: [
          printing.id,
          isFoil ? 1 : 0,
          language ?? '',
          condition ?? '',
        ],
        limit: 1,
      );
      if (existing.isNotEmpty) {
        final id = existing.first['id']! as String;
        await txn.rawUpdate(
          'UPDATE owned_cards SET quantity = quantity + ? WHERE id = ?',
          [quantity, id],
        );
        return id;
      }
      return insertOwned(
        txn,
        printingId: printing.id,
        quantity: quantity,
        isFoil: isFoil,
        language: language,
        condition: condition,
      );
    });
  }

  /// Imposta le copie possedute; con zero la carta viene rimossa.
  Future<void> setQuantity(String cardId, int quantity) async {
    if (quantity < 0) {
      throw ArgumentError.value(quantity, 'quantity', 'non puo essere negativa');
    }
    if (quantity == 0) {
      await _db.delete('owned_cards', where: 'id = ?', whereArgs: [cardId]);
      return;
    }
    await _db.update(
      'owned_cards',
      {'quantity': quantity},
      where: 'id = ?',
      whereArgs: [cardId],
    );
  }

  /// Mette la carta in una tasca.
  ///
  /// Se la tasca e' occupata le due carte si scambiano di posto; se la carta
  /// arrivava da "da sistemare", ci finisce quella che occupava la tasca.
  Future<void> place(String cardId, {required String binderId, required int slot}) {
    if (slot < 0) throw ArgumentError.value(slot, 'slot', 'non valida');
    return _db.transaction((txn) async {
      final cards = await txn.rawQuery('$_selectOwned WHERE o.id = ?', [cardId]);
      if (cards.isEmpty) throw StateError('Carta inesistente: $cardId');
      final card = OwnedCard.fromRow(cards.first);

      final binders = await txn.query(
        'binders',
        where: 'id = ?',
        whereArgs: [binderId],
      );
      if (binders.isEmpty) {
        throw StateError('Raccoglitore inesistente: $binderId');
      }
      if (binders.first['game_id'] != card.printing.gameId) {
        throw StateError('La carta appartiene a un altro gioco');
      }

      final occupants = await txn.query(
        'owned_cards',
        columns: ['id'],
        where: 'binder_id = ? AND slot = ?',
        whereArgs: [binderId, slot],
      );
      final occupantId = occupants.isEmpty
          ? null
          : occupants.first['id']! as String;
      if (occupantId == cardId) return;

      // Libera prima la carta: due carte non possono condividere una tasca.
      await _setPosition(txn, cardId, null, null);
      if (occupantId != null) {
        await _setPosition(txn, occupantId, card.binderId, card.slot);
      }
      await _setPosition(txn, cardId, binderId, slot);
    });
  }

  /// Toglie la carta dalla tasca senza rimuoverla dalla raccolta.
  Future<void> unplace(String cardId) => _setPosition(_db, cardId, null, null);

  static Future<void> _setPosition(
    DatabaseExecutor db,
    String cardId,
    String? binderId,
    int? slot,
  ) => db.update(
    'owned_cards',
    {'binder_id': binderId, 'slot': slot},
    where: 'id = ?',
    whereArgs: [cardId],
  );

  // --- Scritture condivise con l'import dei vecchi dati ---

  static Future<String> insertBinder(
    DatabaseExecutor db, {
    required String gameId,
    required String name,
    required BinderFormat format,
    required BinderCover cover,
  }) async {
    final id = const Uuid().v4();
    await db.insert('binders', {
      'id': id,
      'game_id': gameId,
      'name': name,
      'format': format.name,
      'cover': cover.name,
      'created_at': DateTime.now().toUtc().toIso8601String(),
    });
    return id;
  }

  static Future<String> insertOwned(
    DatabaseExecutor db, {
    required String printingId,
    required int quantity,
    required bool isFoil,
    String? language,
    String? condition,
    String? binderId,
    int? slot,
  }) async {
    final id = const Uuid().v4();
    await db.insert('owned_cards', {
      'id': id,
      'printing_id': printingId,
      'language': language,
      'card_condition': condition,
      'is_foil': isFoil ? 1 : 0,
      'quantity': quantity,
      'binder_id': binderId,
      'slot': slot,
      'created_at': DateTime.now().toUtc().toIso8601String(),
    });
    return id;
  }

  /// Inserisce o aggiorna la stampa senza toccare le carte che la usano.
  static Future<void> upsertPrinting(
    DatabaseExecutor db,
    Printing printing,
  ) {
    final batch = db.batch();
    queuePrinting(batch, printing);
    return batch.commit(noResult: true);
  }

  /// Come [upsertPrinting], per salvare molte stampe in una volta sola.
  static void queuePrinting(Batch batch, Printing printing) => batch
    ..insert(
      'printings',
      printing.toRow(),
      conflictAlgorithm: ConflictAlgorithm.ignore,
    )
    ..update(
      'printings',
      printing.toRow()
        ..remove('id')
        // Un id Cardmarket gia' noto non va perso se la ricerca non lo riporta.
        ..removeWhere((key, value) => key == 'cardmarket_id' && value == null),
      where: 'id = ?',
      whereArgs: [printing.id],
    );
}
