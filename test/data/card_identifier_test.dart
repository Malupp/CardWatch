import 'dart:convert';

import 'package:card_watch/data/card_identifier.dart';
import 'package:card_watch/data/scryfall_client.dart';
import 'package:card_watch/domain/card_reading.dart';
import 'package:card_watch/domain/thumbnail.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

import '../support/fake_photo.dart';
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
          final name = request.url.queryParameters['fuzzy']!;
          return const {'Shock', 'Variante'}.contains(name)
              ? http.Response(
                  jsonEncode(scryfallCard(name, set: 'm21', number: '9')),
                  200,
                )
              : http.Response('{}', 404);
      }
      if (request.url.queryParameters['q']!.startsWith('!"Variante"')) {
        return jsonResponse([
          for (final number in ['11', '22', '33'])
            scryfallCard('Variante', number: number),
        ]);
      }
      return request.url.queryParameters['q']!.contains('Folgore')
          ? jsonResponse([
              scryfallCard('Bolt', set: 'leg', printedName: 'Folgore'),
            ])
          : http.Response('{}', 404);
    }),
  );

  const frame = (left: 0.0, top: 0.0, width: 100.0, height: 140.0);

  Future<List<IdentifiedCard>> identify(
    List<CardReading> readings, {
    FakePhoto? photo,
    Map<String, Thumbnail> images = const {},
  }) => identifyCards(
    readings,
    photo: photo ?? FakePhoto(),
    scryfall: scryfall,
    thumbnailOf: (printing) async => images[printing.collectorNumber],
  );

  test('preferisce set e numero, poi il nome inglese e italiano', () async {
    final cards = await identify(const [
      CardReading(
        position: 0,
        titles: ['Lightnlng Bolt'],
        code: (set: 'fdn', number: '1', language: 'en'),
      ),
      // Numero letto male: il nome inglese smentisce la carta trovata.
      CardReading(
        position: 1,
        titles: ['Shock'],
        code: (set: 'fdn', number: '2', language: 'en'),
      ),
      CardReading(position: 2, titles: ['Folgore']),
      CardReading(position: 3, titles: ['Illeggibile']),
    ]);

    expect([for (final card in cards) card.printing?.name], [
      'Lightning Bolt',
      'Shock',
      'Bolt',
      null,
    ]);
    expect([for (final card in cards) card.matchedBy], [
      MatchedBy.code,
      MatchedBy.name,
      MatchedBy.name,
      MatchedBy.name,
    ]);
    expect(cards[2].language, 'it');
    expect(cards[3].text, 'Illeggibile');
  });

  test('rilegge il codice ingrandendo il fondo', () async {
    final cards = await identify(
      const [CardReading(position: 0, titles: ['Bolt'], frame: frame)],
      photo: FakePhoto(
        footer: [
          (text: '0001/0281 C', left: 0, top: 0, right: 90, bottom: 10),
          (text: 'FDN • IT', left: 0, top: 11, right: 90, bottom: 21),
        ],
      ),
    );
    expect(cards.single.printing!.id, 'scryfall:fdn/1');
    expect(cards.single.language, 'it');
    expect(cards.single.matchedBy, MatchedBy.code);
  });

  test('fra le versioni sceglie con il numero o con l immagine', () async {
    final byNumber = await identify(const [
      CardReading(position: 0, titles: ['Variante'], lines: ['0022/0281 R']),
    ]);
    expect(byNumber.single.printing!.collectorNumber, '22');
    expect(byNumber.single.matchedBy, MatchedBy.code);

    Future<IdentifiedCard> byImage(Map<String, Thumbnail> images) async =>
        (await identify(
          const [CardReading(position: 0, titles: ['Variante'], frame: frame)],
          photo: FakePhoto(image: pattern(7, withMargin: true, brightness: 40)),
          images: images,
        )).single;

    final clear = await byImage({
      '11': pattern(3),
      '22': pattern(5),
      '33': pattern(7),
    });
    expect(clear.printing!.collectorNumber, '33');
    expect(clear.matchedBy, MatchedBy.image);

    // Stessa illustrazione: resta da controllare.
    final same = await byImage({'11': pattern(7), '22': pattern(7)});
    expect(same.matchedBy, MatchedBy.name);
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
