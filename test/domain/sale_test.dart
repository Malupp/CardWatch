import 'package:card_watch/domain/card_price.dart';
import 'package:card_watch/domain/owned_card.dart';
import 'package:card_watch/domain/printing.dart';
import 'package:card_watch/domain/sale.dart';
import 'package:flutter_test/flutter_test.dart';

/// Carta con il prezzo di mercato come nome, vuoto se non c'e'.
OwnedCard card(int? cents, {int quantity = 1, String? condition}) => OwnedCard(
  id: '$cents $condition',
  printing: Printing(
    id: '$cents',
    gameId: GameIds.magic,
    name: '${cents ?? ''}',
    setName: 'Set',
  ),
  quantity: quantity,
  isFoil: false,
  condition: condition,
);

CardPrice? priceOf(OwnedCard card) => switch (int.tryParse(card.printing.name)) {
  final cents? => CardPrice(trend: cents),
  null => null,
};

void main() {
  test('applica condizione, commissioni e prezzo in blocco', () {
    final sale = estimateSale(
      [
        card(10, quantity: 4),
        card(1000, condition: 'Near Mint'),
        card(1000, quantity: 2, condition: 'Slightly Played'),
        card(null, quantity: 3),
      ],
      priceOf,
      const SaleTerms(),
    );
    expect([for (final line in sale.lines) line.cents], [1700, 1000, 8]);
    expect(sale.marketCents, 3040);
    expect(sale.grossCents, 2708);
    expect(sale.feeCents, 135);
    expect(sale.netCents, 2573);
    expect(sale.copies, 7);
    expect(sale.bulkCopies, 4);
    expect(sale.unpricedCopies, 3);
  });

  test('tiene le copie richieste e abbassa il prezzo chiesto', () {
    final sale = estimateSale(
      [card(1000, quantity: 3), card(500)],
      priceOf,
      const SaleTerms(marketPercent: 50, feePercent: 0, keepCopies: 1),
    );
    expect(sale.lines.single.copies, 2);
    expect(sale.netCents, 1000);
  });

  test('la soglia e esclusa e il blocco non supera il mercato', () {
    final sale = estimateSale(
      [card(25), card(1)],
      priceOf,
      const SaleTerms(feePercent: 0),
    );
    expect(sale.netCents, 26);
    expect(sale.bulkCopies, 1);
  });

  test('una raccolta vuota non rende nulla', () {
    final sale = estimateSale(const [], priceOf, const SaleTerms());
    expect(sale.netCents, 0);
    expect(sale.lines, isEmpty);
  });

  test('le condizioni salvate si rileggono, quelle rotte no', () {
    final terms = const SaleTerms().copyWith(
      feePercent: 7,
      conditionPercents: {...SaleTerms.defaultConditions, 'Poor': 10},
    );
    final read = SaleTerms.fromJson(terms.toJson());
    expect(read.feePercent, 7);
    expect(read.conditionPercents['Poor'], 10);
    expect(SaleTerms.fromJson('rotto').feePercent, 5);
    expect(SaleTerms.fromJson('{"fee":900,"market":-1}').feePercent, 5);
    expect(SaleTerms.fromJson('{"fee":900,"market":-1}').marketPercent, 100);
  });
}
