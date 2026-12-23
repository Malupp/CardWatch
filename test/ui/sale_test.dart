import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart' show BackButton;

import '../support/price_fixtures.dart';
import 'app_harness.dart';

void main() {
  final guide = priceGuide([
    {'idProduct': 1, 'trend': 10},
    {'idProduct': 2, 'trend': 20},
  ]);

  testWidgets('simula la vendita e ricorda le condizioni', (tester) async {
    final app = await AppHarness.create(tester);
    final binder = await app.binder('Rare');
    await app.card(
      'Drago',
      binderId: binder,
      slot: 0,
      quantity: 2,
      cardmarketId: 1,
    );
    await app.card('Lupo', cardmarketId: 2);
    await app.start(guide: guide);
    await app.tap(find.text('Valore della raccolta'));
    await app.tap(find.text('Simula una vendita'));
    // 40 euro meno il 5%.
    expect(find.text('€ 38,00'), findsOneWidget);

    await app.tap(find.text('Rare'));
    expect(find.text('€ 19,00'), findsOneWidget);

    await app.tap(find.text('Cambia le condizioni'));
    await app.tap(find.text('Commissioni'));
    await tester.enterText(find.byType(EditableText), '500');
    await app.tap(find.text('Salva'));
    expect(find.text('Scrivi un numero da 0 a 100'), findsOneWidget);
    await tester.enterText(find.byType(EditableText), '10');
    await app.tap(find.text('Salva'));
    await app.tap(find.text('1'));
    await app.tap(find.byType(BackButton));
    // Una copia sola, meno il 10%.
    expect(find.text('€ 9,00'), findsOneWidget);
    expect(find.text('Ricavo stimato per 1 carta'), findsOneWidget);

    await app.tap(find.byType(BackButton));
    await app.tap(find.text('Simula una vendita'));
    expect(find.text('Commissioni 10%'), findsOneWidget);
    expect(app.library.totalCopies, 3);
    await app.close();
  });
}
