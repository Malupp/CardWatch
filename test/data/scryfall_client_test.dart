import 'dart:convert';

import 'package:card_watch/data/scryfall_client.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

import '../support/scryfall_fixtures.dart';

void main() {
  ScryfallClient client(MockClientHandler handler) =>
      ScryfallClient(client: MockClient(handler), minInterval: Duration.zero);

  test('legge stampa, prezzo e immagine', () async {
    final page = await client(
      (_) async => jsonResponse([scryfallCard('Lightning Bolt', eur: '1.25')]),
    ).search('bolt');

    final result = page.results.single;
    expect(result.printing.id, 'scryfall:tst/1');
    expect(result.printing.name, 'Lightning Bolt');
    expect(result.priceCents, 125);
    expect(page.next, isNull);
  });

  test('usa il fronte delle carte a due facce', () async {
    final card = scryfallCard('Delver // Insect')
      ..remove('image_uris')
      ..['card_faces'] = [
        {
          'image_uris': {'normal': 'https://example.test/front.jpg'},
        },
        {
          'image_uris': {'normal': 'https://example.test/back.jpg'},
        },
      ];
    final page = await client((_) async => jsonResponse([card])).search('del');
    expect(
      page.results.single.printing.imageUrl,
      'https://example.test/front.jpg',
    );
  });

  test('accetta carte senza immagine e senza prezzo', () async {
    final card = scryfallCard('Nuova')..remove('image_uris');
    final page = await client((_) async => jsonResponse([card])).search('nu');
    expect(page.results.single.printing.imageUrl, isNull);
    expect(page.results.single.priceCents, isNull);
  });

  test('se l inglese non trova nulla cerca in italiano', () async {
    final queries = <String>[];
    final page = await client((request) async {
      queries.add(request.url.queryParameters['q']!);
      return queries.length == 1
          ? http.Response('{}', 404)
          : jsonResponse([
              scryfallCard('Lightning Bolt', printedName: 'Fulmine'),
            ]);
    }).search('fulmine');

    expect(queries, [
      '(fulmine) game:paper',
      '(fulmine) lang:it game:paper',
    ]);
    expect(page.results.single.localizedName, 'Fulmine');
    expect(page.results.single.printing.name, 'Lightning Bolt');
  });

  test('segue le pagine successive', () async {
    final requested = <Uri>[];
    final scryfall = client((request) async {
      requested.add(request.url);
      return requested.length == 1
          ? jsonResponse([
              scryfallCard('Uno'),
            ], next: 'https://api.scryfall.com/cards/search?page=2')
          : jsonResponse([scryfallCard('Due')]);
    });
    final first = await scryfall.search('x');
    final second = await scryfall.loadMore(first.next!);
    expect(requested.last.queryParameters['page'], '2');
    expect(second.results.single.printing.name, 'Due');
    expect(second.next, isNull);
  });

  test('distingue nessun risultato dagli errori', () async {
    for (final status in [400, 404]) {
      final page = await client(
        (_) async => http.Response('{}', status),
      ).search('((');
      expect(page.results, isEmpty);
    }
    for (final status in [429, 500]) {
      await expectLater(
        client((_) async => http.Response('', status)).search('x'),
        throwsA(isA<ScryfallException>()),
      );
    }
    await expectLater(
      client((_) async => throw http.ClientException('offline')).search('x'),
      throwsA(isA<ScryfallException>()),
    );
  });

  test('distanzia le richieste, anche dopo un errore', () async {
    final times = <DateTime>[];
    final scryfall = ScryfallClient(
      minInterval: const Duration(milliseconds: 80),
      client: MockClient((_) async {
        times.add(DateTime.now());
        if (times.length == 1) throw http.ClientException('offline');
        return jsonResponse([scryfallCard('Uno')]);
      }),
    );
    final failed = expectLater(
      scryfall.searchExact('a'),
      throwsA(isA<ScryfallException>()),
    );
    await scryfall.searchExact('b');
    await failed;
    expect(
      times[1].difference(times[0]).inMilliseconds,
      greaterThanOrEqualTo(75),
    );
  });

  test('invia gli header richiesti', () async {
    late Map<String, String> headers;
    await client((request) async {
      headers = request.headers;
      return jsonResponse([scryfallCard('Uno')]);
    }).search('uno');
    final names = headers.keys.map((k) => k.toLowerCase());
    expect(names, containsAll(['user-agent', 'accept']));
    expect(jsonEncode(headers), contains('CardWatch'));
  });

  test('completa le stampe tradotte con prezzo e immagine', () async {
    late Map<String, dynamic> body;
    final scryfall = client((request) async {
      if (request.method == 'POST') {
        body = jsonDecode(request.body) as Map<String, dynamic>;
        // In ordine diverso: conta la stampa, non la posizione.
        return jsonResponse([
          scryfallCard('Ball Lightning', number: '2', eur: '3.10')
            ..['image_uris'] = {'normal': 'https://example.test/en.jpg'},
          scryfallCard('Arc Lightning', eur: '0.20'),
        ]);
      }
      return jsonResponse([
        scryfallCard('Arc Lightning', printedName: 'Fulmine ad Arco'),
        scryfallCard(
          'Ball Lightning',
          number: '2',
          printedName: 'Fulmine Globulare',
        )..['image_status'] = 'placeholder',
      ]);
    });

    final page = await scryfall.searchItalian('fulmine');
    final completed = await scryfall.complete(page.results);

    expect(body['identifiers'], [
      {'set': 'tst', 'collector_number': '1'},
      {'set': 'tst', 'collector_number': '2'},
    ]);
    expect(completed.map((r) => r.priceCents), [20, 310]);
    expect(completed.map((r) => r.localizedName), [
      'Fulmine ad Arco',
      'Fulmine Globulare',
    ]);
    expect(completed.map((r) => r.printing.imageUrl), [
      'https://example.test/tst-1.jpg',
      'https://example.test/en.jpg',
    ]);
  });

  test('non chiede nulla per i risultati gia completi', () async {
    var calls = 0;
    final scryfall = client((_) async {
      calls++;
      return jsonResponse([scryfallCard('Uno')]);
    });
    final page = await scryfall.search('uno');
    expect(await scryfall.complete(page.results), page.results);
    expect(calls, 1);
  });

  test('non ripete una ricerca appena fatta', () async {
    var calls = 0;
    final scryfall = client((_) async {
      calls++;
      return jsonResponse(['Lightning Bolt']);
    });
    expect(await scryfall.suggest('bolt'), ['Lightning Bolt']);
    expect(await scryfall.suggest('bolt'), ['Lightning Bolt']);
    expect(calls, 1);
  });

  test('ripiega sul primo nome se quello esatto non esiste', () async {
    final queries = <String>[];
    final page = await client((request) async {
      queries.add(request.url.queryParameters['q']!);
      return queries.length == 1
          ? http.Response('{}', 404)
          : jsonResponse([scryfallCard('Delver // Insect')]);
    }).printsOf('Delver // Insect');
    expect(queries, [
      '!"Delver // Insect" game:paper',
      '"Delver" game:paper',
    ]);
    expect(page.results, hasLength(1));
  });

  test('la stampa tradotta riceve l id Cardmarket', () async {
    final scryfall = client(
      (request) async => jsonResponse([
        request.method == 'POST'
            ? scryfallCard('Uno', eur: '1.00', cardmarketId: 42)
            : scryfallCard('Uno', printedName: 'Primo'),
      ]),
    );
    final page = await scryfall.searchItalian('primo');
    final completed = await scryfall.complete(page.results);
    expect(completed.single.printing.cardmarketId, 42);
  });
}
