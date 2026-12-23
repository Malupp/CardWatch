import 'package:card_watch/domain/card_reading.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:material_ui/material_ui.dart' show Checkbox;

import '../support/scryfall_fixtures.dart';
import 'app_harness.dart';

void main() {
  TextBox line(String text, double left, double top) =>
      (text: text, left: left, top: top, right: left + 200, bottom: top + 20);

  Future<http.Response> scryfall(http.Request request) async =>
      request.url.path == '/cards/collection'
      ? jsonResponse([
          for (final (number, name) in [('1', 'Drago'), ('2', 'Lupo')])
            scryfallCard(name, set: 'fdn', number: number)
              ..remove('image_uris'),
        ])
      : http.Response('{}', 404);

  testWidgets('aggiunge le carte di una pagina fotografata', (tester) async {
    final app = await AppHarness.create(tester);
    final binder = await app.binder('Rare');
    app.camera.lines = [
      for (final (column, name) in ['Drago', 'Lupo', 'Boh boh'].indexed) ...[
        line(name, column * 230, 0),
        if (column < 2) ...[
          line('000${column + 1}/0281 R', column * 230, 350),
          line('FDN • EN', column * 230, 372),
        ],
      ],
      // Il testo delle righe sotto definisce l'altezza della pagina.
      line('12', 0, 1200),
    ];
    await app.start(scryfall: scryfall);
    await app.tap(find.text('Rare'));
    await app.tap(find.byTooltip('Aggiungi carta'));
    await app.tap(find.text('Scansiona'));
    await app.tap(find.text('Scatta una foto'));

    // Nella riga e nel segnaposto dell'immagine.
    expect(find.text('Drago'), findsNWidgets(2));
    expect(find.text('Tasca 3: non riconosciuta'), findsOneWidget);
    expect(find.text('Aggiungi 2 carte'), findsOneWidget);
    await app.tap(find.byType(Checkbox).last);
    await app.tap(find.text('Aggiungi 1 carta'));

    expect(app.slots(binder), {0: 'Drago'});
    expect(app.library.cards.single.language, 'en');
    expect(find.text('Scatta una foto'), findsOneWidget);
    await app.close();
  });

  testWidgets('annullare o non leggere nulla lascia tutto com era', (
    tester,
  ) async {
    final app = await AppHarness.create(tester);
    await app.start(scryfall: scryfall);
    await app.tap(find.text('Cerca'));
    await app.tap(find.text('Scansiona'));
    await app.tap(find.text('Scatta una foto'));
    expect(find.text('Scatta una foto'), findsOneWidget);

    app.camera.lines = [];
    await app.tap(find.text('Scegli dalla galleria'));
    expect(find.textContaining('non ho letto nessuna carta'), findsOneWidget);
    expect(app.library.cards, isEmpty);
    await app.close();
  });
}
