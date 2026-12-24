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
  List<Printing> toReview = const [];
  List<Wishlist> wishlists = const [];
  List<WishlistCard> wishlistCards = const [];

  Future<void> refresh() async {
    binders = await _collection.binders();
    cards = await _collection.allCards();
    // Le pagine li chiedono a ogni aggiornamento dello schermo.
    _cardsById = {for (final card in cards) card.id: card};
    _slots = {};
    for (final card in cards) {
      if (card.binderId case final binderId?) {
        (_slots[binderId] ??= {})[card.slot!] = card;
      }
    }
    toReview = await _collection.printingsToReview();
    wishlists = await _wishes.wishlists();
    wishlistCards = await _wishes.cards();
    notifyListeners();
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
  int ownedOf(WishlistCard wish) => _copies(
    cards.where(
      (c) => c.printing.id == wish.printing.id && c.isFoil == wish.isFoil,
    ),
  );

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
      _copies(cards.where((c) => c.printing.id == printingId));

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

  Future<void> deleteBinder(String id) =>
      _change(() => _collection.deleteBinder(id));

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

  Future<void> setQuantity(String cardId, int quantity) =>
      _change(() => _collection.setQuantity(cardId, quantity));

  Future<void> place(String cardId, String binderId, int slot) =>
      _change(() => _collection.place(cardId, binderId: binderId, slot: slot));

  Future<void> unplace(String cardId) =>
      _change(() => _collection.unplace(cardId));

  Future<void> replacePrinting(String oldId, Printing replacement) =>
      _change(() => _collection.replacePrinting(oldId, replacement));

  Future<String> createWishlist({
    required String gameId,
    required String name,
  }) => _change(() => _wishes.create(gameId: gameId, name: name));

  Future<void> renameWishlist(String id, String name) =>
      _change(() => _wishes.rename(id, name));

  Future<void> deleteWishlist(String id) => _change(() => _wishes.delete(id));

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

  Future<void> setWishQuantity(String cardId, int quantity) =>
      _change(() => _wishes.setQuantity(cardId, quantity));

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

  Future<T> _change<T>(Future<T> Function() action) async {
    final result = await action();
    await refresh();
    return result;
  }
}
