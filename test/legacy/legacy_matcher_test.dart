import 'package:card_watch/data/library.dart';
import 'package:card_watch/data/scryfall_client.dart';
import 'package:card_watch/domain/printing.dart';
import 'package:card_watch/legacy/legacy_matcher.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/testing.dart';
import 'package:sqflite/sqflite.dart';

import '../data/test_database.dart';
import '../support/scryfall_fixtures.dart';

void main() {
  late Database db;
  late Library library;

  setUp(() async {
    db = await openTestDatabase();
    library = Library(db);
  });
  tearDown(() => db.close());

  Future<void> add(String id, String name, {bool needsReview = false}) =>
      library.addCard(
        printing: Printing(
          id: id,
          gameId: GameIds.magic,
          name: name,
          setName: 'Set di prova',
          setCode: 'tst',
          needsReview: needsReview,
        ),
        quantity: 1,
        isFoil: false,
      );

  test('abbina solo le stampe uniche e affidabili', () async {
    await add('cardtrader:1', 'Unica');
    await add('cardtrader:2', 'Doppia');
    await add('legacy:3', 'Incerta', needsReview: true);
    final queries = <String>[];
    final client = ScryfallClient(
      minInterval: Duration.zero,
      client: MockClient((request) async {
        final query = request.url.queryParameters['q']!;
        queries.add(query);
        return query.contains('Unica')
            ? jsonResponse([scryfallCard('Unica', number: '7')])
            : jsonResponse([
                scryfallCard('Doppia', number: '8'),
                scryfallCard('Doppia', number: '9'),
              ]);
      }),
    );

    expect(await matchLegacyPrintings(library, client), 1);

    expect(queries, hasLength(2));
    expect(queries, contains('!"Unica" set:tst game:paper'));
    expect(library.toReview.map((p) => p.name), ['Doppia', 'Incerta']);
    expect(library.copiesOf('scryfall:tst/7'), 1);
  });
}
