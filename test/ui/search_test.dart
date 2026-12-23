import 'package:card_watch/domain/printing.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;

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
      scryfall: (_) async => offline
          ? throw http.ClientException('offline')
          : jsonResponse([scryfallCard('Uno')..remove('image_uris')]),
    );
    await app.tap(find.text('Cerca'));
    await type(app, 'uno');
    expect(find.textContaining('Connessione non riuscita'), findsOneWidget);

    offline = false;
    await app.tap(find.text('Riprova'));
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

  testWidgets('puo cercare solo fra i nomi italiani', (tester) async {
    final queries = <String>[];
    final app = await AppHarness.create(tester);
    await app.start(
      scryfall: (request) async {
        if (request.method == 'POST') {
          return jsonResponse([scryfallCard('Dragon', eur: '2.50')]);
        }
        queries.add(request.url.queryParameters['q']!);
        return jsonResponse([
          scryfallCard('Dragon', printedName: 'Drago')..remove('image_uris'),
        ]);
      },
    );
    await app.tap(find.text('Cerca'));
    await type(app, 'drago');
    await app.tap(find.text('Solo nomi italiani'));

    expect(queries.last, '(drago) lang:it game:paper');
    expect(find.text('€ 2,50'), findsOneWidget);
    await app.close();
  });
}
