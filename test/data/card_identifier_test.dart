import 'dart:convert';

import 'package:card_watch/data/card_identifier.dart';
import 'package:card_watch/data/scryfall_client.dart';
import 'package:card_watch/domain/card_reading.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

import '../support/scryfall_fixtures.dart';

void main() {
  final scryfall = ScryfallClient(
    minInterval: Duration.zero,
    client: MockClient((request) async {
      switch (request.url.path) {
        case '/cards/collection':
          return jsonResponse([
            scryfallCard('Lightning Bolt', set: 'fdn', number: '1'),
            scryfallCard('Forest', set: 'fdn', number: '2'),
          ]);
        case '/cards/named':
          return request.url.queryParameters['fuzzy'] == 'Shock'
              ? http.Response(
                  jsonEncode(scryfallCard('Shock', set: 'm21', number: '9')),
                  200,
                )
              : http.Response('{}', 404);
      }
      return request.url.queryParameters['q']!.contains('Folgore')
          ? jsonResponse([
              scryfallCard('Bolt', set: 'leg', printedName: 'Folgore'),
            ])
          : http.Response('{}', 404);
    }),
  );

  test('preferisce set e numero, poi il nome inglese e italiano', () async {
    final cards = await identifyCards(const [
      CardReading(
        position: 0,
        titles: ['Lightnlng Bolt'],
        setCode: 'fdn',
        number: '1',
        language: 'en',
      ),
      // Numero letto male: il nome inglese smentisce la carta trovata.
      CardReading(
        position: 1,
        titles: ['Shock'],
        setCode: 'fdn',
        number: '2',
        language: 'en',
      ),
      CardReading(position: 2, titles: ['Folgore']),
      CardReading(position: 3, titles: ['Illeggibile']),
    ], scryfall);

    expect([for (final card in cards) card.printing?.name], [
      'Lightning Bolt',
      'Shock',
      'Bolt',
      null,
    ]);
    expect([for (final card in cards) card.isExact], [
      true,
      false,
      false,
      false,
    ]);
    expect(cards[2].language, 'it');
    expect(cards[3].text, 'Illeggibile');
  });

  test('legge il testo di gioco delle carte a due facce', () async {
    final client = ScryfallClient(
      minInterval: Duration.zero,
      client: MockClient(
        (_) async => jsonResponse([
          scryfallCard('Uno', number: '1')
            ..addAll({
              'mana_cost': '{R}',
              'type_line': 'Creature',
              'oracle_text': 'Haste',
              'power': '1',
              'toughness': '2',
            }),
          scryfallCard('A // B', number: '2')
            ..remove('image_uris')
            ..['card_faces'] = [
              for (final name in ['A', 'B'])
                {'name': name, 'image_uris': <String, String>{}},
            ],
          scryfallCard('C // D', number: '3')
            ..['card_faces'] = [
              {'name': 'C', 'oracle_text': 'Primo'},
              {'name': 'D', 'oracle_text': 'Secondo'},
            ],
        ]),
      ),
    );
    final printings = [
      for (final number in ['1', '2', '3'])
        SearchResult.fromJson(scryfallCard('x', number: number)).printing,
    ];
    final rules = await client.rulesOf(printings);
    expect(rules['scryfall:tst/1']!.single.stats, '1/2');
    expect([for (final face in rules['scryfall:tst/2']!) face.name], ['A', 'B']);
    final joined = rules['scryfall:tst/3']!.single;
    expect(joined.name, 'C // D');
    expect(joined.text, allOf(contains('Primo'), contains('Secondo')));
  });
}
