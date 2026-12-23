import 'dart:convert';

import 'package:card_watch/data/collection_repository.dart';
import 'package:card_watch/legacy/legacy_importer.dart';
import 'package:card_watch/data/tracking_repository.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite/sqflite.dart';

import '../data/test_database.dart';

String legacyCard(
  String name, {
  String set = 'Set A',
  String code = 'aaa',
  String seller = 'mario',
  int? blueprintId = 10,
  double? threshold,
  String price = '5.00 EUR',
}) => jsonEncode({
  'user': {'username': seller},
  'expansion': {'name_en': set, 'code': code, 'id': 1},
  'price': {'formatted': price},
  'properties_hash': {
    'name': name,
    'condition': 'Near Mint',
    'mtg_language': 'it',
    'mtg_foil': true,
    'blueprintId': ?blueprintId,
    'priceThresholdEur': ?threshold,
  },
  'quantity': 37,
});

void main() {
  late Database db;

  setUp(() async => db = await openTestDatabase());
  tearDown(() => db.close());

  Future<LegacyImportReport?> import(Map<String, Object> values) async {
    SharedPreferences.setMockInitialValues(values);
    return LegacyImporter(db, await SharedPreferences.getInstance()).run();
  }

  test('importa una carta con una copia, non con lo stock', () async {
    final report = await import({
      'collection': [legacyCard('Uno')],
    });

    final card = (await CollectionRepository(db).unplacedCards()).single;
    expect(report!.owned, 1);
    expect(report.needsReview, 0);
    expect(card.quantity, 1);
    expect(card.isFoil, isTrue);
    expect(card.language, 'it');
    expect(card.condition, 'Near Mint');
    expect(card.printing.id, 'cardtrader:10');
    expect(card.printing.needsReview, isFalse);
  });

  test('i gruppi diventano raccoglitori, una tasca per carta', () async {
    final report = await import({
      'collection': [
        legacyCard('Uno'),
        legacyCard('Due', seller: 'luigi', blueprintId: 11),
      ],
      'collection_groups': [
        jsonEncode({
          'id': '1',
          'title': 'Mazzo',
          'cardKeys': ['Set A__manca', 'Set A__luigi', 'Set A__mario'],
        }),
        jsonEncode({
          'id': '2',
          'title': 'Altro',
          'cardKeys': ['Set A__mario'],
        }),
      ],
    });

    final repository = CollectionRepository(db);
    final binders = await repository.binders();
    expect(report!.binders, 2);
    expect(binders.map((b) => b.name), ['Mazzo', 'Altro']);
    final cards = await repository.cardsIn(binders.first.id);
    expect(cards.map((c) => (c.slot, c.printing.name)), [
      (0, 'Due'),
      (1, 'Uno'),
    ]);
    expect(await repository.cardsIn(binders.last.id), isEmpty);
    expect(await repository.unplacedCards(), isEmpty);
  });

  test('segnala le stampe incerte', () async {
    final report = await import({
      'collection': [
        legacyCard('Senza id', blueprintId: null),
        legacyCard('Dalla home', code: '', seller: 'luigi'),
      ],
    });

    expect(report!.needsReview, 2);
    final cards = await CollectionRepository(db).unplacedCards();
    expect(cards.every((c) => c.printing.needsReview), isTrue);
  });

  test('importa obiettivo e storico della watchlist', () async {
    await import({
      'watchlist': [
        legacyCard('Uno', threshold: 3.5),
        legacyCard('Due', seller: 'luigi', price: '1.234,50 €'),
      ],
      'price_snapshots': jsonEncode({
        'Set A__mario': [
          {'date': '2026-05-01T10:00:00', 'price': 5.0},
          {'date': '2026-05-02T10:00:00', 'price': 4.2},
        ],
      }),
    });

    final repository = TrackingRepository(db);
    final cards = await repository.trackedCards();
    expect(cards.map((c) => c.targetCents), [350, 123450]);
    final history = await repository.history(cards.first.id);
    expect(history.map((p) => p.cents), [500, 420]);
  });

  test('salta le voci corrotte e importa le altre', () async {
    final report = await import({
      'collection': ['{rotto', legacyCard('Uno')],
      'price_snapshots': 'non json',
    });
    expect(report!.owned, 1);
    expect(report.skipped, 2);
  });

  test('viene eseguito una volta sola e non tocca i vecchi dati', () async {
    final values = {
      'collection': [legacyCard('Uno')],
    };
    await import(values);
    expect(await import(values), isNull);
    expect(await CollectionRepository(db).unplacedCards(), hasLength(1));
    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getStringList('collection'), values['collection']);
  });
}
