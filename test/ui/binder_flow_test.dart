import 'package:card_watch/domain/binder.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

import 'app_harness.dart';

void main() {
  testWidgets('crea un raccoglitore 4x3 e lo apre', (tester) async {
    final app = await AppHarness.create(tester);
    await app.start();

    await app.tap(find.text('Nuovo raccoglitore'));
    await tester.enterText(find.byType(EditableText), 'Commander');
    await app.tap(find.bySemanticsLabel('4 per 3'));
    await app.tap(find.text('Crea raccoglitore'));

    expect(app.library.binders.single.format, BinderFormat.grid4x3);
    expect(find.text('Commander'), findsOneWidget);
    expect(app.pocket(11), findsOneWidget);
    expect(app.pocket(12), findsNothing);
    await app.close();
  });

  testWidgets('sposta toccando la carta e poi la tasca', (tester) async {
    final app = await AppHarness.create(tester);
    final binder = await app.binder('Rare');
    await app.card('Drago', binderId: binder, slot: 0);
    await app.card('Lupo', binderId: binder, slot: 4);
    await app.start();
    await app.tap(find.text('Rare'));

    await app.tap(app.pocket(0));
    await app.tap(app.pocket(4));
    expect(app.slots(binder), {0: 'Lupo', 4: 'Drago'});

    await app.tap(app.pocket(4));
    await app.tap(find.text('Togli'));
    expect(app.slots(binder), {0: 'Lupo'});
    expect(find.text('Da sistemare (1)'), findsOneWidget);
    await app.close();
  });

  testWidgets('sposta trascinando', (tester) async {
    final app = await AppHarness.create(tester);
    final binder = await app.binder('Rare');
    await app.card('Drago', binderId: binder, slot: 0);
    await app.start();
    await app.tap(find.text('Rare'));

    final gesture = await tester.startGesture(
      tester.getCenter(app.pocket(0)),
    );
    await tester.pump(const Duration(milliseconds: 400));
    await gesture.moveTo(tester.getCenter(app.pocket(8)));
    await tester.pump();
    await gesture.up();
    await app.settle();

    expect(app.slots(binder), {8: 'Drago'});
    await app.close();
  });

  testWidgets('un doppio tocco su Dettagli non sposta la carta', (
    tester,
  ) async {
    final app = await AppHarness.create(tester);
    final rare = await app.binder('Rare');
    for (var i = 0; i < 9; i++) {
      await app.binder('Altro $i');
    }
    await app.card('Drago', binderId: rare, slot: 0);
    await app.start();
    await app.tap(find.text('Rare'));
    await app.tap(app.pocket(0));

    final where = tester.getCenter(find.text('Dettagli'));
    await tester.tapAt(where);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 200));
    await tester.tapAt(where);
    await app.settle();
    expect(app.slots(rare), {0: 'Drago'});

    await app.tap(find.text('Sposta in un altro raccoglitore'));
    await app.tap(find.text('Altro 0').last);
    expect(app.slots(rare), isEmpty);
    expect(find.text('Altro 0, pagina 1'), findsOneWidget);
    await app.close();
  });

  testWidgets('va a una pagina e conta i tocchi rapidi sulla freccia', (
    tester,
  ) async {
    final app = await AppHarness.create(tester);
    final binder = await app.binder('Rare');
    await app.card('Drago', binderId: binder, slot: 90);
    await app.start();
    await app.tap(find.text('Rare'));
    for (var i = 0; i < 4; i++) {
      await tester.tap(find.byTooltip('Pagina successiva'));
      await tester.pump(const Duration(milliseconds: 40));
    }
    await app.settle();
    expect(find.textContaining('Pagina 5 di'), findsOneWidget);

    await app.tap(find.textContaining('Pagina 5 di'));
    await tester.enterText(find.byType(EditableText), '99');
    await app.tap(find.text('Vai'));
    expect(find.textContaining('Scrivi un numero'), findsOneWidget);
    await tester.enterText(find.byType(EditableText), '11');
    await app.tap(find.text('Vai'));
    expect(find.textContaining('Pagina 11 di'), findsOneWidget);
    expect(app.pocket(90), findsOneWidget);
    await app.close();
  });

  testWidgets('trascinando sulla freccia si cambia pagina', (tester) async {
    final app = await AppHarness.create(tester);
    final binder = await app.binder('Rare');
    await app.card('Drago', binderId: binder, slot: 0);
    await app.start();
    await app.tap(find.text('Rare'));
    expect(find.text('Pagina 1 di 2'), findsOneWidget);

    final gesture = await tester.startGesture(
      tester.getCenter(app.pocket(0)),
    );
    await tester.pump(const Duration(milliseconds: 400));
    await gesture.moveTo(
      tester.getCenter(find.byTooltip('Pagina successiva')),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 750));
    await tester.pump(const Duration(milliseconds: 100));
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.text('Pagina 2 di 2'), findsOneWidget);
    await gesture.moveTo(tester.getCenter(app.pocket(9)));
    await tester.pump();
    await gesture.up();
    await app.settle();

    expect(app.slots(binder), {9: 'Drago'});
    await app.close();
  });

  testWidgets('una tasca vuota apre la ricerca e riceve la carta', (
    tester,
  ) async {
    final app = await AppHarness.create(tester);
    final binder = await app.binder('Rare');
    await app.start();
    await app.tap(find.text('Rare'));

    await app.tap(app.pocket(5));
    await app.searchCard('bolt', 'Lightning Bolt');
    await app.tap(find.text('Lightning Bolt').last);
    await app.tap(find.byTooltip('Aggiungi una copia'));
    await app.tap(find.text('Aggiungi alla raccolta'));

    expect(app.slots(binder), {5: 'Lightning Bolt'});
    expect(app.library.totalCopies, 2);
    expect(app.pocket(5), findsOneWidget);
    await app.close();
  });

  testWidgets('cambiare formato non perde carte', (tester) async {
    final app = await AppHarness.create(tester);
    final binder = await app.binder('Rare');
    await app.card('Drago', binderId: binder, slot: 10);
    await app.start();
    await app.tap(find.text('Rare'));
    await app.tap(find.byTooltip('Pagina successiva'));
    expect(app.pocket(10), findsOneWidget);

    await app.tap(find.byTooltip('Altre azioni'));
    await app.tap(find.text('Modifica raccoglitore'));
    await app.tap(find.bySemanticsLabel('4 per 4'));
    await app.tap(find.text('Salva'));

    expect(app.slots(binder), {10: 'Drago'});
    expect(find.text('Pagina 1 di 2'), findsOneWidget);
    expect(app.pocket(10), findsOneWidget);
    await app.close();
  });

  testWidgets('eliminare il raccoglitore conserva le carte', (tester) async {
    final app = await AppHarness.create(tester);
    final binder = await app.binder('Rare');
    await app.card('Drago', binderId: binder);
    await app.start();
    await app.tap(find.text('Rare'));
    await app.tap(find.byTooltip('Altre azioni'));
    await app.tap(find.text('Modifica raccoglitore'));
    await tester.scrollUntilVisible(
      find.text('Elimina raccoglitore'),
      200,
      scrollable: find.byType(Scrollable).last,
    );
    await tester.ensureVisible(find.text('Elimina raccoglitore'));
    await app.settle();
    await app.tap(find.text('Elimina raccoglitore'));
    await app.tap(find.text('Elimina'));

    expect(app.library.binders, isEmpty);
    expect(find.text('1 carta da sistemare'), findsOneWidget);
    await app.close();
  });

  testWidgets('regge il testo ingrandito su uno schermo piccolo', (
    tester,
  ) async {
    final app = await AppHarness.create(tester);
    tester.view.physicalSize = const Size(1080, 1920);
    tester.platformDispatcher.textScaleFactorTestValue = 1.5;
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    final binder = await app.binder(
      'Un raccoglitore dal nome lungo',
      format: BinderFormat.grid4x4,
    );
    await app.card('Una carta dal nome molto lungo', binderId: binder);
    await app.card('Lupo');
    await app.start();
    await app.tap(find.text('Un raccoglitore dal nome lungo'));
    // Con la tastiera aperta.
    tester.view.viewInsets = const FakeViewPadding(bottom: 800);
    await app.tap(find.byTooltip('Cerca nel raccoglitore'));
    await tester.enterText(find.byType(EditableText), 'carta');
    await app.settle();
    expect(find.text('1 di 1, pagina 1'), findsOneWidget);
    tester.view.resetViewInsets();
    await app.tap(find.byTooltip('Chiudi ricerca'));
    await app.tap(app.pocket(0));
    await app.tap(find.text('Dettagli'));
    await app.tap(find.byTooltip('Chiudi'));
    await app.tap(find.byTooltip('Altre azioni'));
    await app.tap(find.text('Modifica raccoglitore'));
    expect(find.text('Salva'), findsOneWidget);
    await app.close();
  });

  testWidgets('il pannello resta sopra la barra di sistema', (tester) async {
    final app = await AppHarness.create(tester);
    tester.view.viewPadding = const FakeViewPadding(bottom: 144);
    tester.view.padding = const FakeViewPadding(bottom: 144);
    final binder = await app.binder('Rare');
    await app.card('Drago', binderId: binder, slot: 0);
    await app.start();
    await app.tap(find.text('Rare'));
    await app.tap(app.pocket(0));
    await app.tap(find.text('Dettagli'));

    final bottom = tester
        .getRect(find.text('Rimuovi dalla raccolta'))
        .bottom;
    expect(bottom, lessThan(844 - 48));
    await app.close();
  });
}
