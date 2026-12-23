import 'package:card_watch/domain/card_price.dart';
import 'package:card_watch/domain/owned_card.dart';
import 'package:card_watch/domain/printing.dart';
import 'package:card_watch/domain/valuation.dart';
import 'package:flutter_test/flutter_test.dart';

OwnedCard card(int cardmarketId, {int quantity = 1, bool isFoil = false}) =>
    OwnedCard(
      id: '$cardmarketId',
      printing: Printing(
        id: '$cardmarketId',
        gameId: GameIds.magic,
        name: 'Carta',
        setName: 'Set',
        cardmarketId: cardmarketId,
      ),
      quantity: quantity,
      isFoil: isFoil,
    );

void main() {
  test('somma le copie e conta a parte quelle senza prezzo', () {
    final value = valuate(
      [card(1, quantity: 3), card(2, quantity: 2), card(3)],
      (card) => switch (card.id) {
        '1' => const CardPrice(trend: 100, average: 900),
        '2' => null,
        // La sola offerta minima non e' un valore di mercato.
        _ => const CardPrice(lowest: 50),
      },
    );
    expect(value.cents, 300);
    expect(value.missingCopies, 3);
  });

  test('senza tendenza usa la media a 30 giorni', () {
    expect(const CardPrice(average30: 5, average: 9).main, 5);
    expect(const CardPrice(average: 9).main, 9);
  });

  test('lo storico riempie i giorni mancanti senza falsi aumenti', () {
    final history = valueHistory(
      [card(1, quantity: 2), card(2), card(3)],
      const [
        MarketPoint(cardmarketId: 1, day: '2026-12-03', cents: 300),
        MarketPoint(cardmarketId: 1, day: '2026-12-01', cents: 100),
        MarketPoint(cardmarketId: 2, day: '2026-12-02', cents: 50),
      ],
    );
    expect(history, [
      (day: '2026-12-01', cents: 250),
      (day: '2026-12-02', cents: 250),
      (day: '2026-12-03', cents: 650),
    ]);
  });

  test('le foil usano solo i prezzi foil', () {
    expect(
      valueHistory(
        [card(1, isFoil: true)],
        const [
          MarketPoint(
            cardmarketId: 1,
            day: '2026-12-01',
            cents: 100,
            foilCents: 900,
          ),
        ],
      ),
      [(day: '2026-12-01', cents: 900)],
    );
  });
}
