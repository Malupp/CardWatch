import 'package:card_watch/domain/printing.dart';
import 'package:flutter/widgets.dart' show EditableText;
import 'package:flutter_test/flutter_test.dart';

import 'app_harness.dart';

void main() {
  testWidgets('elimina piu raccoglitori e si puo ripristinare', (tester) async {
    final app = await AppHarness.create(tester);
    final a = await app.binder('Prova A');
    final b = await app.binder('Prova B');
    final kept = await app.binder('Rare');
    await app.card('Drago', binderId: a, slot: 0);
    await app.card('Faro', binderId: b, slot: 4);
    await app.card('Cervo', binderId: kept, slot: 0);
    await app.start();

    await tester.longPress(find.text('Prova A'));
    await app.settle();
    await app.tap(find.text('Prova B'));
    await app.tap(find.text('Elimina 2 elementi'));
    expect(find.textContaining('ci sono 2 carte'), findsOneWidget);
    await app.tap(find.text('Elimina anche le carte'));

    expect(app.library.binders.map((b) => b.name), ['Rare']);
    expect(app.library.cards.map((c) => c.printing.name), ['Cervo']);
    expect(find.text('2 raccoglitori eliminati'), findsOneWidget);

    await app.tap(find.text('Ripristina'));
    expect(app.library.binders, hasLength(3));
    expect(app.slots(a), {0: 'Drago'});
    expect(app.slots(b), {4: 'Faro'});
    await app.close();
  });

  testWidgets('tenendo le carte tornano da sistemare', (tester) async {
    final app = await AppHarness.create(tester);
    final a = await app.binder('Prova A');
    await app.card('Drago', binderId: a, slot: 0);
    await app.start();
    await tester.longPress(find.text('Prova A'));
    await app.settle();
    await app.tap(find.text('Elimina 1 elemento'));
    await app.tap(find.text('Tieni le carte'));
    expect(app.library.binders, isEmpty);
    expect(app.library.unplaced().single.printing.name, 'Drago');
    await app.close();
  });

  testWidgets('seleziona tutto riguarda solo le carte filtrate', (
    tester,
  ) async {
    final app = await AppHarness.create(tester);
    final rare = await app.binder('Rare');
    await app.card('Drago rosso', binderId: rare, slot: 0);
    await app.card('Drago blu', binderId: rare, slot: 1);
    await app.card('Cervo', binderId: rare, slot: 2);
    await app.start();
    await app.tap(find.text('Rare'));
    await app.tap(find.byTooltip('Altre azioni'));
    await app.tap(find.text('Elimina più carte'));
    await tester.enterText(find.byType(EditableText), 'drago');
    await app.settle();
    await app.tap(find.text('Seleziona tutto'));
    await app.tap(find.text('Elimina 2 elementi'));
    await app.tap(find.text('Annulla'));
    expect(app.library.cards, hasLength(3));
    await app.tap(find.text('Elimina 2 elementi'));
    await app.tap(find.text('Elimina').last);
    expect(app.slots(rare), {2: 'Cervo'});
    await app.close();
  });

  testWidgets('elimina le wishlist dalle impostazioni', (tester) async {
    final app = await AppHarness.create(tester);
    for (final name in ['Una', 'Due']) {
      await app.run(
        () => app.library.createWishlist(gameId: GameIds.magic, name: name),
      );
    }
    await app.start();
    await app.tap(find.byTooltip('Impostazioni'));
    await tester.ensureVisible(find.text('Elimina più elementi'));
    await app.tap(find.text('Elimina più elementi'));
    await app.tap(find.text('Wishlist'));
    await app.tap(find.text('Seleziona tutto'));
    await app.tap(find.text('Elimina 2 elementi'));
    await app.tap(find.text('Elimina').last);
    expect(app.library.wishlists, isEmpty);
    await app.close();
  });
}
