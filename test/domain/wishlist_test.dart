import 'package:card_watch/app/price_notifications.dart';
import 'package:card_watch/domain/card_price.dart';
import 'package:card_watch/domain/printing.dart';
import 'package:card_watch/domain/wishlist.dart';
import 'package:flutter_test/flutter_test.dart';

WishlistCard wish(String id, {int quantity = 1, int? target}) => WishlistCard(
  id: id,
  wishlistId: 'lista',
  printing: Printing(
    id: id,
    gameId: GameIds.magic,
    name: 'Carta $id',
    setName: 'Set',
  ),
  isFoil: false,
  quantity: quantity,
  targetCents: target,
);

void main() {
  test('separa costo totale e costo di quanto manca', () {
    final cost = wishlistCost(
      [wish('a', quantity: 4), wish('b'), wish('c', quantity: 2)],
      priceOf: (card) =>
          card.id == 'c' ? null : const CardPrice(trend: 100),
      // Averne piu' del necessario non riduce il costo delle altre.
      ownedOf: (card) => switch (card.id) {
        'a' => 1,
        'b' => 5,
        _ => 0,
      },
    );
    expect(cost.totalCents, 500);
    expect(cost.missingCents, 300);
    expect((cost.copies, cost.missingCopies), (7, 5));
    expect(cost.unpricedCopies, 2);
  });

  test('una notifica per carta, una sola se sono molte', () {
    List<WishlistAlert> alerts(int count) => [
      for (var i = 0; i < count; i++)
        WishlistAlert(card: wish('$i', target: 500), priceCents: 450),
    ];
    final few = PriceNotifications.messagesFor(alerts(2));
    expect(few.map((m) => m.title), ['Carta 0 a € 4,50', 'Carta 1 a € 4,50']);
    expect(few.map((m) => m.id).toSet(), hasLength(2));

    final many = PriceNotifications.messagesFor(alerts(5));
    expect(many.single.title, '5 carte al prezzo obiettivo');
  });
}
