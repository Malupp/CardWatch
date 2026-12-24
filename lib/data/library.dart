import 'dart:math';

import 'package:flutter/foundation.dart';
import 'package:sqflite/sqflite.dart';

import '../domain/binder.dart';
import '../domain/owned_card.dart';
import '../domain/printing.dart';
import '../domain/valuation.dart';
import '../domain/wishlist.dart';
import 'backup_service.dart';
import 'collection_repository.dart';
import 'market_history_repository.dart';
import 'price_guide.dart';
import 'wishlist_repository.dart';

/// Stato osservabile della raccolta, sempre riletto dal database.
class Library extends ChangeNotifier {
  Library(Database db)
    : _collection = CollectionRepository(db),
      _wishes = WishlistRepository(db),
      _market = MarketHistoryRepository(db),
      _backup = BackupService(db);

  final CollectionRepository _collection;
  final WishlistRepository _wishes;
  final MarketHistoryRepository _market;
  final BackupService _backup;

  List<Binder> binders = const [];
  List<OwnedCard> cards = const [];
  Map<String, OwnedCard> _cardsById = const {};
  Map<String, Map<int, OwnedCard>> _slots = const {};

  /// Copie possedute per stampa e finitura.
  Map<(String, bool), int> _owned = const {};

  /// Cresce a ogni modifica fatta senza rileggere tutto il database.
  int _revision = 0;
  List<Printing> toReview = const [];
  List<Wishlist> wishlists = const [];
  List<WishlistCard> wishlistCards = const [];

  Future<void> refresh() async {
    int revision;
    do {
      revision = _revision;
      binders = await _collection.binders();
      _setCards(await _collection.allCards());
      toReview = await _collection.printingsToReview();
      wishlists = await _wishes.wishlists();
      wishlistCards = await _wishes.cards();
      // Una modifica arrivata durante la lettura potrebbe mancare.
    } while (revision != _revision);
    notifyListeners();
  }

  /// Le pagine chiedono questi indici a ogni aggiornamento dello schermo.
  void _setCards(List<OwnedCard> value) {
    cards = value;
    _cardsById = {for (final card in value) card.id: card};
    _slots = {};
    _owned = {};
    for (final card in value) {
      if (card.binderId case final binderId?) {
        (_slots[binderId] ??= {})[card.slot!] = card;
      }
      _owned.update(
        (card.printing.id, card.isFoil),
        (copies) => copies + card.quantity,
        ifAbsent: () => card.quantity,
      );
    }
  }

  // --- Letture ---

  Binder? binder(String id) => binders.where((b) => b.id == id).firstOrNull;

  OwnedCard? card(String id) => _cardsById[id];

  /// Stampe possedute o desiderate.
  Iterable<Printing> get printings => [
    for (final card in cards) card.printing,
    for (final card in wishlistCards) card.printing,
  ];

  Wishlist? wishlist(String id) =>
      wishlists.where((w) => w.id == id).firstOrNull;

  WishlistCard? wishlistCard(String id) =>
      wishlistCards.where((c) => c.id == id).firstOrNull;

  Iterable<WishlistCard> wishesIn(String wishlistId) =>
      wishlistCards.where((c) => c.wishlistId == wishlistId);

  /// Copie possedute della stessa stampa e finitura.
  int ownedOf(WishlistCard wish) =>
      _owned[(wish.printing.id, wish.isFoil)] ?? 0;

  Iterable<OwnedCard> cardsIn(String binderId) => slotsOf(binderId).values;

  Future<List<MarketPoint>> marketHistory([int? cardmarketId]) =>
      cardmarketId == null ? _market.all() : _market.of(cardmarketId);

  /// Carte di un raccoglitore per tasca. Non va modificata.
  Map<int, OwnedCard> slotsOf(String binderId) => _slots[binderId] ?? const {};

  List<OwnedCard> unplaced({String? gameId}) => [
    for (final card in cards)
      if (!card.isPlaced && (gameId == null || card.printing.gameId == gameId))
        card,
  ];

  int copiesIn(String binderId) =>
      _copies(cardsIn(binderId));

  int copiesOf(String printingId) =>
      (_owned[(printingId, false)] ?? 0) + (_owned[(printingId, true)] ?? 0);

  int unplacedCopies({String? gameId}) => _copies(unplaced(gameId: gameId));

  int get totalCopies => _copies(cards);

  static int _copies(Iterable<OwnedCard> cards) =>
      cards.fold(0, (sum, card) => sum + card.quantity);

  /// Prima tasca libera del raccoglitore.
  int firstFreeSlot(String binderId) {
    final slots = slotsOf(binderId);
    var slot = 0;
    while (slots.containsKey(slot)) {
      slot++;
    }
    return slot;
  }

  // --- Modifiche ---

  Future<String> createBinder({
    required String gameId,
    required String name,
    required BinderFormat format,
    required BinderCover cover,
  }) => _change(
    () => _collection.createBinder(
      gameId: gameId,
      name: name,
      format: format,
      cover: cover,
    ),
  );

  Future<void> updateBinder(
    String id, {
    required String name,
    required BinderFormat format,
    required BinderCover cover,
  }) => _change(
    () => _collection.updateBinder(id, name: name, format: format, cover: cover),
  );

  Future<void> deleteBinder(String id) => deleteBinders({id});

  Future<void> deleteBinders(Set<String> ids, {bool withCards = false}) =>
      _change(() => _collection.deleteBinders(ids, withCards: withCards));

  Future<void> removeCards(Set<String> ids) =>
      _change(() => _collection.removeCards(ids));

  /// Aggiunge la carta e, se non ha gia' un posto, la mette nel raccoglitore.
  ///
  /// Senza [slot], o se nel frattempo e' stata occupata, usa la prima libera.
  Future<OwnedCard> addCard({
    required Printing printing,
    required int quantity,
    required bool isFoil,
    String? language,
    String? condition,
    String? binderId,
    int? slot,
  }) async {
    final id = await _change(
      () => _collection.addCard(
        printing: printing,
        quantity: quantity,
        isFoil: isFoil,
        language: language,
        condition: condition,
      ),
    );
    if (binderId != null && !card(id)!.isPlaced) {
      final free = slot != null && !slotsOf(binderId).containsKey(slot);
      await place(id, binderId, free ? slot : firstFreeSlot(binderId));
    }
    return card(id)!;
  }

  /// Il numero cambia subito, prima del database: altrimenti tocchi ravvicinati
  /// partirebbero tutti dallo stesso valore e ne resterebbe uno solo.
  Future<void> setQuantity(String cardId, int quantity) {
    if (quantity < 1) {
      return _change(() => _collection.setQuantity(cardId, quantity));
    }
    _revision++;
    _setCards([
      for (final card in cards)
        card.id == cardId ? card.withQuantity(quantity) : card,
    ]);
    notifyListeners();
    return _orRefresh(() => _collection.setQuantity(cardId, quantity));
  }

  /// Per i pulsanti: due tocchi prima che lo schermo si aggiorni si sommano.
  Future<void> changeQuantity(String cardId, int delta) =>
      setQuantity(cardId, max(1, card(cardId)!.quantity + delta));

  Future<void> place(String cardId, String binderId, int slot) => _changeCards(
    {cardId, ?slotsOf(binderId)[slot]?.id},
    () => _collection.place(cardId, binderId: binderId, slot: slot),
  );

  Future<void> unplace(String cardId) =>
      _changeCards({cardId}, () => _collection.unplace(cardId));

  Future<void> replacePrinting(String oldId, Printing replacement) =>
      _change(() => _collection.replacePrinting(oldId, replacement));

  Future<String> createWishlist({
    required String gameId,
    required String name,
  }) => _change(() => _wishes.create(gameId: gameId, name: name));

  Future<void> renameWishlist(String id, String name) =>
      _change(() => _wishes.rename(id, name));

  Future<void> deleteWishlist(String id) => deleteWishlists({id});

  Future<void> deleteWishlists(Set<String> ids) =>
      _change(() => _wishes.delete(ids));

  Future<void> addWish(
    String wishlistId, {
    required Printing printing,
    required bool isFoil,
    int quantity = 1,
    int? targetCents,
  }) => _change(
    () => _wishes.add(
      wishlistId,
      printing: printing,
      isFoil: isFoil,
      quantity: quantity,
      targetCents: targetCents,
    ),
  );

  Future<void> addWishes(
    String wishlistId,
    Iterable<({Printing printing, bool isFoil})> cards,
  ) => _change(() => _wishes.addAll(wishlistId, cards));

  /// Come [setQuantity], il numero cambia subito.
  Future<void> setWishQuantity(String cardId, int quantity) {
    _revision++;
    wishlistCards = [
      for (final card in wishlistCards)
        card.id == cardId ? card.withQuantity(quantity) : card,
    ];
    notifyListeners();
    return _orRefresh(() => _wishes.setQuantity(cardId, quantity));
  }

  Future<void> changeWishQuantity(String cardId, int delta) => setWishQuantity(
    cardId,
    max(1, wishlistCard(cardId)!.quantity + delta),
  );

  Future<void> setWishTarget(String cardId, int? cents) =>
      _change(() => _wishes.setTarget(cardId, cents));

  Future<void> removeWish(String cardId) =>
      _change(() => _wishes.remove(cardId));

  Future<List<WishlistAlert>> collectAlerts(PriceGuide guide) =>
      _wishes.collectAlerts(guide);

  Future<void> setCardmarketIds(Map<String, int> ids) =>
      _change(() => _collection.setCardmarketIds(ids));

  /// Aggiunge allo storico i prezzi di oggi. Non cambia i dati mostrati.
  Future<void> recordMarketPrices(PriceGuide guide) =>
      _market.record(guide, printings);

  Future<String> exportBackup() => _backup.export();

  Future<void> restoreBackup(String text) =>
      _change(() => _backup.restore(text));

  /// Rilegge solo le carte [ids]: con una raccolta grande rileggerla tutta a
  /// ogni spostamento si nota.
  Future<void> _changeCards(
    Set<String> ids,
    Future<void> Function() action,
  ) async {
    await action();
    final changed = {
      for (final card in await _collection.cardsWithIds([...ids])) card.id: card,
    };
    _revision++;
    _setCards([for (final card in cards) changed[card.id] ?? card]);
    notifyListeners();
  }

  /// Se il salvataggio fallisce torna a mostrare i dati veri.
  Future<void> _orRefresh(Future<void> Function() action) async {
    try {
      await action();
    } catch (_) {
      await refresh();
      rethrow;
    }
  }

  Future<T> _change<T>(Future<T> Function() action) async {
    final result = await action();
    await refresh();
    return result;
  }
}
