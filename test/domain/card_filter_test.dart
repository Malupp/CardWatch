import 'package:card_watch/domain/card_filter.dart';
import 'package:card_watch/domain/owned_card.dart';
import 'package:card_watch/domain/printing.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  const card = OwnedCard(
    id: '1',
    printing: Printing(
      id: 'scryfall:dmu/123',
      gameId: GameIds.magic,
      name: "Jace's Séance // Lim-Dûl",
      setName: 'Dominaria United',
      setCode: 'dmu',
      collectorNumber: '123',
    ),
    quantity: 1,
    isFoil: true,
    language: 'it',
    condition: 'Near Mint',
  );
  bool matches(String query) => CardFilter(query).matches(card);

  test('trova per nome, set, numero e caratteristiche, anche insieme', () {
    for (final query in [
      'jace',
      'JACES',
      "jace's sea",
      'lim dul',
      'united',
      'dmu 123',
      'foil nm',
      'ital seance',
    ]) {
      expect(matches(query), isTrue, reason: query);
    }
  });

  test('tutte le parole devono corrispondere, dall inizio', () {
    expect(matches('jace shock'), isFalse);
    expect(matches('ance'), isFalse);
    expect(matches('124'), isFalse);
  });

  test('una ricerca senza parole e vuota', () {
    expect(CardFilter('  -').isEmpty, isTrue);
  });
}
