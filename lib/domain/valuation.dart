import 'card_price.dart';
import 'owned_card.dart';

/// Valore di un gruppo di carte. Le copie senza prezzo sono contate a parte,
/// cosi' il totale non sembra completo quando non lo e'.
class Valuation {
  const Valuation({required this.cents, required this.missingCopies});

  final int cents;
  final int missingCopies;
}

typedef PriceOf = CardPrice? Function(OwnedCard card);

Valuation valuate(Iterable<OwnedCard> cards, PriceOf priceOf) {
  var cents = 0;
  var missing = 0;
  for (final card in cards) {
    final price = priceOf(card)?.main;
    if (price == null) {
      missing += card.quantity;
    } else {
      cents += price * card.quantity;
    }
  }
  return Valuation(cents: cents, missingCopies: missing);
}

/// Prezzo di riferimento di un prodotto Cardmarket in un giorno (yyyy-MM-dd).
class MarketPoint {
  const MarketPoint({
    required this.cardmarketId,
    required this.day,
    this.cents,
    this.foilCents,
  });

  final int cardmarketId;
  final String day;
  final int? cents;
  final int? foilCents;
}

/// Quanto valevano, giorno per giorno, le carte possedute oggi.
///
/// Se in un giorno manca il prezzo di una carta vale l'ultimo noto. Prima del
/// suo primo prezzo vale quello, per non creare aumenti che non ci sono stati.
List<({String day, int cents})> valueHistory(
  Iterable<OwnedCard> cards,
  Iterable<MarketPoint> points,
) {
  final byProduct = <int, List<MarketPoint>>{};
  final days = <String>{};
  for (final point in points) {
    byProduct.putIfAbsent(point.cardmarketId, () => []).add(point);
    days.add(point.day);
  }
  for (final list in byProduct.values) {
    list.sort((a, b) => a.day.compareTo(b.day));
  }
  final sortedDays = days.toList()..sort();
  final totals = List.filled(sortedDays.length, 0);

  for (final card in cards) {
    final prices = [
      for (final point in byProduct[card.printing.cardmarketId] ??
          const <MarketPoint>[])
        if ((card.isFoil ? point.foilCents : point.cents) case final cents?)
          (day: point.day, cents: cents),
    ];
    if (prices.isEmpty) continue;
    var next = 0;
    var current = prices.first.cents;
    for (var i = 0; i < sortedDays.length; i++) {
      while (next < prices.length &&
          prices[next].day.compareTo(sortedDays[i]) <= 0) {
        current = prices[next++].cents;
      }
      totals[i] += current * card.quantity;
    }
  }
  return [
    for (var i = 0; i < sortedDays.length; i++)
      (day: sortedDays[i], cents: totals[i]),
  ];
}
