import 'dart:convert';
import 'dart:math';

import 'owned_card.dart';
import 'valuation.dart';

/// Ipotesi con cui stimare il ricavo di una vendita, scelte dall'utente.
class SaleTerms {
  const SaleTerms({
    this.marketPercent = 100,
    this.feePercent = 5,
    this.conditionPercents = defaultConditions,
    this.keepCopies = 0,
    this.bulkBelowCents = 25,
    this.bulkCents = 2,
  });

  /// Rilegge quanto scritto da [toJson]. I valori assenti o non validi
  /// tornano a quelli iniziali.
  factory SaleTerms.fromJson(String text) {
    const defaults = SaleTerms();
    final Object? json;
    try {
      json = jsonDecode(text);
    } on FormatException {
      return defaults;
    }
    if (json is! Map<String, Object?>) return defaults;

    int read(Object? value, int fallback, [int? limit]) =>
        value is int && value >= 0 && (limit == null || value <= limit)
        ? value
        : fallback;
    final conditions = switch (json['conditions']) {
      final Map<String, Object?> map => map,
      _ => const <String, Object?>{},
    };
    return SaleTerms(
      marketPercent: read(
        json['market'],
        defaults.marketPercent,
        maxMarketPercent,
      ),
      feePercent: read(json['fee'], defaults.feePercent, 100),
      conditionPercents: {
        for (final MapEntry(:key, :value) in defaultConditions.entries)
          key: read(conditions[key], value, 100),
      },
      keepCopies: read(json['keep'], defaults.keepCopies),
      bulkBelowCents: read(json['bulkBelow'], defaults.bulkBelowCents),
      bulkCents: read(json['bulk'], defaults.bulkCents),
    );
  }

  static const maxMarketPercent = 200;

  /// Punto di partenza, non dati di mercato: Cardmarket non pubblica prezzi
  /// distinti per condizione.
  static const defaultConditions = {
    'Slightly Played': 85,
    'Moderately Played': 70,
    'Heavily Played': 50,
    'Poor': 30,
  };

  /// Prezzo chiesto rispetto a quello di mercato.
  final int marketPercent;

  /// Commissione trattenuta sul ricavo.
  final int feePercent;

  /// Valore rispetto a una copia Near Mint. Chi manca vale il 100%.
  final Map<String, int> conditionPercents;

  /// Copie da non vendere per ogni voce della raccolta.
  final int keepCopies;

  /// Sotto questo prezzo di mercato le carte si vendono in blocco.
  final int bulkBelowCents;

  /// Prezzo di una carta venduta in blocco.
  final int bulkCents;

  SaleTerms copyWith({
    int? marketPercent,
    int? feePercent,
    Map<String, int>? conditionPercents,
    int? keepCopies,
    int? bulkBelowCents,
    int? bulkCents,
  }) => SaleTerms(
    marketPercent: marketPercent ?? this.marketPercent,
    feePercent: feePercent ?? this.feePercent,
    conditionPercents: conditionPercents ?? this.conditionPercents,
    keepCopies: keepCopies ?? this.keepCopies,
    bulkBelowCents: bulkBelowCents ?? this.bulkBelowCents,
    bulkCents: bulkCents ?? this.bulkCents,
  );

  String toJson() => jsonEncode({
    'market': marketPercent,
    'fee': feePercent,
    'conditions': conditionPercents,
    'keep': keepCopies,
    'bulkBelow': bulkBelowCents,
    'bulk': bulkCents,
  });
}

/// Una voce della raccolta messa in vendita.
class SaleLine {
  const SaleLine({
    required this.card,
    required this.copies,
    required this.unitCents,
    required this.isBulk,
  });

  final OwnedCard card;
  final int copies;

  /// Prezzo stimato di una copia, prima delle commissioni.
  final int unitCents;
  final bool isBulk;

  int get cents => unitCents * copies;
}

class SaleEstimate {
  const SaleEstimate({
    required this.lines,
    required this.marketCents,
    required this.grossCents,
    required this.feeCents,
    required this.unpricedCopies,
  });

  /// Dalla voce che rende di piu'.
  final List<SaleLine> lines;

  /// Valore di mercato delle copie vendute.
  final int marketCents;
  final int grossCents;
  final int feeCents;

  /// Copie da vendere senza prezzo, escluse dalla stima.
  final int unpricedCopies;

  int get netCents => grossCents - feeCents;
  int get copies => lines.fold(0, (sum, line) => sum + line.copies);
  int get bulkCopies =>
      lines.fold(0, (sum, line) => sum + (line.isBulk ? line.copies : 0));
}

SaleEstimate estimateSale(
  Iterable<OwnedCard> cards,
  PriceOf priceOf,
  SaleTerms terms,
) {
  final lines = <SaleLine>[];
  var market = 0;
  var gross = 0;
  var unpriced = 0;
  for (final card in cards) {
    final copies = max(0, card.quantity - terms.keepCopies);
    if (copies == 0) continue;
    final price = priceOf(card)?.main;
    if (price == null) {
      unpriced += copies;
      continue;
    }
    final isBulk = price < terms.bulkBelowCents;
    final condition = terms.conditionPercents[card.condition] ?? 100;
    final line = SaleLine(
      card: card,
      copies: copies,
      isBulk: isBulk,
      unitCents: isBulk
          // In blocco non si guadagna piu' del prezzo di mercato.
          ? min(terms.bulkCents, price)
          : (price * terms.marketPercent * condition / 10000).round(),
    );
    lines.add(line);
    market += price * copies;
    gross += line.cents;
  }
  lines.sort((a, b) => b.cents.compareTo(a.cents));
  return SaleEstimate(
    lines: lines,
    marketCents: market,
    grossCents: gross,
    feeCents: (gross * terms.feePercent / 100).round(),
    unpricedCopies: unpriced,
  );
}
