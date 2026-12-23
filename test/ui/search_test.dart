import 'package:card_watch/domain/printing.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;

import '../support/price_fixtures.dart';
import '../support/scryfall_fixtures.dart';
import 'app_harness.dart';

void main() {
  Future<void> type(AppHarness app, String text) async {
    await app.tester.enterText(find.byType(EditableText), text);
    await app.tester.pump(const Duration(milliseconds: 500));
    await app.settle();
  }

  testWidgets('mostra l errore e permette di riprovare', (tester) async {
    var offline = true;
    final app = await AppHarness.create(tester);
    await app.start(
      scryfall: (request) async => offline
          ? throw http.ClientException('offline')
          : request.url.path.endsWith('autocomplete')
          ? jsonResponse(['Uno solo'])
          : jsonResponse([scryfallCard('Uno')..remove('image_uris')]),
    );
    await app.tap(find.text('Cerca'));
    await type(app, 'uno');
    expect(find.textContaining('Connessione non riuscita'), findsOneWidget);

    offline = false;
    await app.tap(find.text('Riprova'));
    await app.tap(find.text('Uno solo'));
    expect(find.text("Non ce l'hai"), findsOneWidget);
    await app.close();
  });

  testWidgets('dice quando non trova nulla', (tester) async {
    final app = await AppHarness.create(tester);
    await app.start(scryfall: (_) async => http.Response('{}', 404));
    await app.tap(find.text('Cerca'));
    await type(app, 'zzzz');
    expect(find.text('Nessuna carta trovata per "zzzz".'), findsOneWidget);
    await app.close();
  });

  testWidgets('conferma a mano una stampa importata', (tester) async {
    final app = await AppHarness.create(tester);
    await app.run(
      () => app.library.addCard(
        printing: const Printing(
          id: 'legacy:x',
          gameId: GameIds.magic,
          name: 'Lightning Bolt',
          setName: 'Vecchio set',
          needsReview: true,
        ),
        quantity: 1,
        isFoil: false,
      ),
    );
    await app.start();
    await app.tap(find.text('1 stampa importata da confermare'));
    await app.tap(find.text('Vecchio set'));
    await app.tap(find.text('Set di prova, 1'));

    expect(app.library.toReview, isEmpty);
    expect(app.library.copiesOf('scryfall:tst/1'), 1);
    expect(find.text('Tutte le stampe sono confermate.'), findsOneWidget);
    await app.close();
  });

  testWidgets('propone i nomi italiani quando richiesto', (tester) async {
    final queries = <String>[];
    final app = await AppHarness.create(tester);
    await app.start(
      scryfall: (request) async {
        if (request.method == 'POST') {
          return jsonResponse([scryfallCard('Dragon', eur: '2.50')]);
        }
        if (request.url.path.endsWith('autocomplete')) {
          return jsonResponse(['Dragonlord Ojutai']);
        }
        queries.add(request.url.queryParameters['q']!);
        return jsonResponse([
          scryfallCard('Dragon', printedName: 'Drago Antico')
            ..remove('image_uris'),
        ]);
      },
    );
    await app.tap(find.text('Cerca'));
    await type(app, 'drago');
    expect(find.text('Dragonlord Ojutai'), findsOneWidget);

    await app.tap(find.text('Solo nomi italiani'));
    expect(find.text('Dragonlord Ojutai'), findsNothing);
    await app.tap(find.text('Drago Antico'));

    expect(queries, [
      '(drago) lang:it game:paper',
      '!"Dragon" lang:it game:paper',
    ]);
    expect(find.text('€ 2,50'), findsOneWidget);
    await app.close();
  });

  testWidgets('ricorda le ricerche recenti', (tester) async {
    final app = await AppHarness.create(tester);
    await app.start();
    await app.tap(find.text('Cerca'));
    await app.searchCard('bolt', 'Lightning Bolt');
    await app.tap(find.byTooltip('Cancella'));

    expect(find.text('Ricerche recenti'), findsOneWidget);
    await app.tap(find.text('Lightning Bolt'));
    expect(find.text("Non ce l'hai"), findsOneWidget);
    await app.close();
  });

  testWidgets('mostra tendenza, medie e fonte', (tester) async {
    final app = await AppHarness.create(tester);
    await app.start(
      guide: priceGuide([
        {
          'idProduct': 7,
          'trend': 33768.47,
          'avg30': 11535.95,
          'avg': 152900,
          'low': 57500,
        },
      ]),
      scryfall: (request) async => request.url.path.endsWith('autocomplete')
          ? jsonResponse(['Black Lotus'])
          : jsonResponse([
              scryfallCard('Black Lotus', cardmarketId: 7)
                ..remove('image_uris'),
            ]),
    );
    await app.tap(find.text('Cerca'));
    await app.searchCard('lotus', 'Black Lotus');
    expect(find.text('30 gg € 11.535,95'), findsOneWidget);
    await app.tap(find.text('Black Lotus').last);

    expect(find.text('€ 33.768,47'), findsOneWidget);
    expect(find.text('€ 152.900,00'), findsOneWidget);
    expect(
      find.textContaining('Cardmarket, listino del 22/12/2026'),
      findsOneWidget,
    );
    await app.tap(find.text('Foil'));
    expect(find.text('Prezzo foil non disponibile'), findsOneWidget);
    expect(find.text('€ 33.768,47'), findsNothing);
    await app.close();
  });

  testWidgets('il valore della raccolta segnala le carte senza prezzo', (
    tester,
  ) async {
    final app = await AppHarness.create(tester);
    await app.card('Drago', quantity: 3, cardmarketId: 1);
    await app.card('Lupo', cardmarketId: 2);
    await app.start(
      guide: priceGuide([
        {'idProduct': 1, 'trend': 2.5},
      ]),
    );
    expect(find.text('€ 7,50'), findsOneWidget);
    await app.tap(find.text('Valore della raccolta'));
    expect(
      find.text('1 carta senza prezzo, esclusa dal totale'),
      findsOneWidget,
    );
    expect(find.text('3 da € 2,50'), findsOneWidget);
    await app.close();
  });
}
