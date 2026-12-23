import 'package:card_watch/domain/printing.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/price_fixtures.dart';
import '../support/scryfall_fixtures.dart';
import 'app_harness.dart';

void main() {
  final guide = priceGuide([
    {'idProduct': 1, 'trend': 4},
    {'idProduct': 2, 'trend': 10},
  ]);
  const wanted = Printing(
    id: 'scryfall:tst/1',
    gameId: GameIds.magic,
    name: 'Drago',
    setName: 'Set di prova',
    setCode: 'tst',
    collectorNumber: '1',
    cardmarketId: 1,
  );

  Future<void> addWish(AppHarness app, {int quantity = 1, int? target}) =>
      app.run(() async {
        final id = await app.library.createWishlist(
          gameId: GameIds.magic,
          name: 'Commander',
        );
        await app.library.addWish(
          id,
          printing: wanted,
          isFoil: false,
          quantity: quantity,
          targetCents: target,
        );
      });

  testWidgets('dalla ricerca crea la prima wishlist con un avviso', (
    tester,
  ) async {
    final app = await AppHarness.create(tester);
    await app.start(guide: guide);
    await app.tap(find.text('Cerca'));
    await app.searchCard('bolt', 'Lightning Bolt');
    await app.tap(find.text('Lightning Bolt').last);
    await app.tap(find.text('La cerco'));
    expect(find.text('Da comprare (nuova)'), findsOneWidget);

    final price = find.widgetWithText(EditableText, '');
    await tester.enterText(price.last, 'abc');
    await app.tap(find.text('Aggiungi alla wishlist'));
    expect(find.text('Scrivi un prezzo, ad esempio 5,00'), findsOneWidget);
    expect(app.library.wishlists, isEmpty);

    await tester.enterText(find.widgetWithText(EditableText, 'abc'), '3,50');
    await app.tap(find.text('Aggiungi alla wishlist'));

    expect(app.library.wishlists.single.name, 'Da comprare');
    expect(app.library.wishlistCards.single.targetCents, 350);
    expect(app.notifications.requests, 1);
    await app.close();
  });

  testWidgets('comprarla riduce il costo mancante', (tester) async {
    final app = await AppHarness.create(tester);
    await addWish(app, quantity: 3);
    await app.start(guide: guide);
    await app.tap(find.text('Wishlist'));
    expect(find.text('Ne mancano 3 su 3 carte'), findsOneWidget);

    await app.tap(find.text('Commander'));
    expect(find.text('€ 12,00'), findsOneWidget);
    await app.tap(find.text('Set di prova, 1'));
    await tester.ensureVisible(find.text("L'ho comprata"));
    await app.tap(find.text("L'ho comprata"));
    await app.tap(find.text('Aggiungi alla raccolta'));

    expect(app.library.totalCopies, 1);
    expect(find.text('€ 8,00'), findsOneWidget);
    expect(find.text('Per le 2 copie che ti mancano'), findsOneWidget);
    await app.close();
  });

  testWidgets('la home segnala gli obiettivi raggiunti', (tester) async {
    final app = await AppHarness.create(tester);
    await addWish(app, target: 450);
    await app.start(guide: guide);
    await app.tap(find.text('1 carta al prezzo obiettivo'));
    expect(find.text('Al prezzo obiettivo'), findsOneWidget);
    expect(find.text('Obiettivo € 4,50'), findsOneWidget);
    await app.close();
  });

  testWidgets('aggiunge un set intero', (tester) async {
    final app = await AppHarness.create(tester);
    await app.run(
      () => app.library.createWishlist(gameId: GameIds.magic, name: 'Set'),
    );
    await app.start(
      guide: guide,
      scryfall: (request) async => request.url.path == '/sets'
          ? jsonResponse([
              {
                'code': 'tst',
                'name': 'Set di prova',
                'card_count': 3,
                'released_at': '2026-01-01',
              },
              {
                'code': 'dig',
                'name': 'Digitale',
                'card_count': 9,
                'digital': true,
              },
            ])
          : jsonResponse([
              scryfallCard('Drago', cardmarketId: 1)..remove('image_uris'),
              scryfallCard('Lupo', number: '2', cardmarketId: 2)
                ..remove('image_uris'),
              scryfallCard('Drago', number: '9', cardmarketId: 2)
                ..remove('image_uris'),
            ]),
    );
    await app.tap(find.text('Wishlist'));
    await app.tap(find.text('Set'));
    await app.tap(find.text('Aggiungi un set'));
    expect(find.text('Digitale'), findsNothing);
    await app.tap(find.text('Set di prova'));

    expect(find.text('€ 14,00'), findsOneWidget);
    await app.tap(find.text('Tutte le versioni'));
    expect(find.text('€ 24,00'), findsOneWidget);
    await app.tap(find.text('Una per carta'));
    await app.tap(find.text('Aggiungi 2 carte'));

    expect(app.library.wishlistCards, hasLength(2));
    expect(find.text('Per le 2 copie che ti mancano'), findsOneWidget);
    await app.close();
  });
}
