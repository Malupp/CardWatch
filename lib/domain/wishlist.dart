import 'dart:math';

import 'card_price.dart';
import 'printing.dart';

class Wishlist {
  const Wishlist({required this.id, required this.gameId, required this.name});

  factory Wishlist.fromRow(Map<String, Object?> row) => Wishlist(
    id: row['id']! as String,
    gameId: row['game_id']! as String,
    name: row['name']! as String,
  );

  final String id;
  final String gameId;
  final String name;
}

/// Una stampa desiderata, in un certo numero di copie.
class WishlistCard {
  const WishlistCard({
    required this.id,
    required this.wishlistId,
    required this.printing,
    required this.isFoil,
    required this.quantity,
    this.targetCents,
  });

  /// [row] unisce le colonne di `wishlist_cards` e `printings`.
  factory WishlistCard.fromRow(Map<String, Object?> row) => WishlistCard(
    id: row['wish_id']! as String,
    wishlistId: row['wishlist_id']! as String,
    printing: Printing.fromRow(row),
    isFoil: row['is_foil'] == 1,
    quantity: row['quantity']! as int,
    targetCents: row['target_cents'] as int?,
  );

  final String id;
  final String wishlistId;
  final Printing printing;
  final bool isFoil;
  final int quantity;

  /// Prezzo a cui avvisare, `null` se non serve un avviso.
  final int? targetCents;

  WishlistCard withQuantity(int quantity) => WishlistCard(
    id: id,
    wishlistId: wishlistId,
    printing: printing,
    isFoil: isFoil,
    quantity: quantity,
    targetCents: targetCents,
  );

  bool isTargetReached(CardPrice? price) => switch ((price?.main, targetCents)) {
    (final price?, final target?) => price <= target,
    _ => false,
  };
}

/// Avviso da mostrare una volta sola, quando il prezzo scende all'obiettivo.
class WishlistAlert {
  const WishlistAlert({required this.card, required this.priceCents});

  final WishlistCard card;
  final int priceCents;
}

class WishlistCost {
  const WishlistCost({
    required this.totalCents,
    required this.missingCents,
    required this.copies,
    required this.missingCopies,
    required this.unpricedCopies,
  });

  /// Costo di tutte le carte, comprese quelle gia' possedute.
  final int totalCents;

  /// Costo delle sole copie che mancano.
  final int missingCents;
  final int copies;
  final int missingCopies;

  /// Copie senza prezzo, escluse dai costi.
  final int unpricedCopies;

  /// Nessuna copia ha un prezzo: un costo di zero sarebbe falso.
  bool get isUnknown => copies > 0 && unpricedCopies == copies;
}

/// Copie di [card] ancora da comprare, avendone gia' [owned].
int missingCopies(WishlistCard card, int owned) => max(0, card.quantity - owned);

WishlistCost wishlistCost(
  Iterable<WishlistCard> cards, {
  required CardPrice? Function(WishlistCard card) priceOf,
  required int Function(WishlistCard card) ownedOf,
}) {
  var total = 0;
  var toBuy = 0;
  var copies = 0;
  var missing = 0;
  var unpriced = 0;
  for (final card in cards) {
    final needed = missingCopies(card, ownedOf(card));
    copies += card.quantity;
    missing += needed;
    final price = priceOf(card)?.main;
    if (price == null) {
      unpriced += card.quantity;
    } else {
      total += price * card.quantity;
      toBuy += price * needed;
    }
  }
  return WishlistCost(
    totalCents: total,
    missingCents: toBuy,
    copies: copies,
    missingCopies: missing,
    unpricedCopies: unpriced,
  );
}
