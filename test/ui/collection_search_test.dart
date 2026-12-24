import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

import 'app_harness.dart';

void main() {
  Future<(AppHarness, String)> create(WidgetTester tester) async {
    final app = await AppHarness.create(tester);
    final binder = await app.binder('Rare');
    await app.card('Drago rosso', binderId: binder, slot: 0);
    await app.card('Lupo', binderId: binder, slot: 1);
    await app.card('Drago blu', binderId: binder, slot: 29);
    await app.card('Drago verde');
    await app.start();
    return (app, binder);
  }

  double opacity(WidgetTester tester, Finder pocket) => tester
      .widget<AnimatedOpacity>(
        find.ancestor(of: pocket, matching: find.byType(AnimatedOpacity)).first,
      )
      .opacity;

  testWidgets('nel raccoglitore spegne le altre carte e sfoglia i risultati', (
    tester,
  ) async {
    final (app, _) = await create(tester);
    await app.tap(find.text('Rare'));
    await app.tap(find.byTooltip('Cerca nel raccoglitore'));
    await tester.enterText(find.byType(EditableText), 'drago');
    await app.settle();

    expect(opacity(tester, app.pocket(0)), 1);
    expect(opacity(tester, app.pocket(1)), lessThan(0.5));
    // Quella da sistemare non e' nel raccoglitore.
    expect(find.text('1 di 2, pagina 1'), findsOneWidget);

    await app.tap(find.byTooltip('Risultato successivo'));
    expect(find.text('2 di 2, pagina 4'), findsOneWidget);
    expect(app.pocket(29), findsOneWidget);
    await app.tap(find.byTooltip('Risultato successivo'));
    expect(find.text('1 di 2, pagina 1'), findsOneWidget);

    await tester.enterText(find.byType(EditableText), 'golem');
    await app.settle();
    expect(find.text('Nessuna carta trovata'), findsOneWidget);

    // Indietro chiude prima la ricerca.
    await tester.binding.handlePopRoute();
    await app.settle();
    expect(find.byTooltip('Cerca nel raccoglitore'), findsOneWidget);
    expect(opacity(tester, app.pocket(1)), 1);
    await app.close();
  });

  testWidgets('dalla home apre il raccoglitore alla pagina della carta', (
    tester,
  ) async {
    final (app, _) = await create(tester);
    await app.tap(find.byTooltip('Cerca nella raccolta'));
    await tester.enterText(find.byType(EditableText), 'drago');
    await app.settle();
    expect(find.text('3 carte'), findsOneWidget);
    expect(find.textContaining('Da sistemare'), findsOneWidget);

    await app.tap(find.textContaining('Rare, pagina 4'));
    expect(find.text('Pagina 4 di 5'), findsOneWidget);
    expect(app.pocket(29), findsOneWidget);
    // Il risalto si spegne da solo.
    await tester.pump(const Duration(seconds: 3));
    await app.settle();
    await app.close();
  });
}
