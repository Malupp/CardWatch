import 'dart:io';
import 'dart:ui' as ui;

import 'package:card_watch/domain/binder.dart';
import 'package:flutter/rendering.dart';
import 'package:material_ui/material_ui.dart' show BackButton;
import 'package:flutter/widgets.dart' show EditableText;
import 'package:flutter_test/flutter_test.dart';

import '../support/price_fixtures.dart';
import 'app_harness.dart';

/// Salva in `build/screenshots` le schermate principali, da rivedere a occhio.
void main() {
  testWidgets('schermate', (tester) async {
    final app = await AppHarness.create(tester);

    Future<void> shoot(String name) => app.run(() async {
      final layer =
          tester.binding.renderViews.first.debugLayer! as OffsetLayer;
      final image = await layer.toImage(
        Offset.zero & tester.view.physicalSize,
        pixelRatio: 0.5,
      );
      final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
      File('build/screenshots/$name.png')
        ..createSync(recursive: true)
        ..writeAsBytesSync(bytes!.buffer.asUint8List());
    });

    final rare = await app.binder('Rare e mitiche');
    await app.binder(
      'Commander',
      format: BinderFormat.grid4x4,
      cover: BinderCover.yellow,
    );
    await app.binder('Doppioni', cover: BinderCover.white);
    for (final (slot, name) in [
      'Drago di brace',
      'Faro muto',
      'Cervo di muschio',
      'Corvo stellato',
      'Marea inversa',
    ].indexed) {
      await app.card(
        name,
        binderId: rare,
        slot: slot * 2 % 9,
        quantity: slot.isEven ? 2 : 1,
        cardmarketId: slot + 1,
      );
    }
    await app.card('Lupo di cenere');
    await app.card('Golem di sale');

    final guide = priceGuide([
      for (var id = 1; id <= 5; id++)
        {
          'idProduct': id,
          'trend': id * 7.35,
          'avg30': id * 6.9,
          'avg': id * 8.1,
          'low': id * 3.5,
        },
    ]);
    await app.run(() async {
      await app.library.recordMarketPrices(guide);
      await app.db.execute(
        "INSERT INTO market_history SELECT cardmarket_id, '2026-12-15', "
        'cents * 9 / 10, NULL FROM market_history',
      );
    });
    await app.start(guide: guide);
    await shoot('1-home');
    await app.tap(find.byTooltip('Cerca nella raccolta'));
    await tester.enterText(find.byType(EditableText), 'di');
    await app.settle();
    await shoot('13-cerca-nella-raccolta');
    await app.tap(find.byType(BackButton));
    await app.tap(find.text('Valore della raccolta'));
    await shoot('9-valore');
    await app.tap(find.text('Simula una vendita'));
    await shoot('10-vendita');
    await app.tap(find.text('Cambia le condizioni'));
    await shoot('11-condizioni');
    await app.tap(find.byType(BackButton));
    await app.tap(find.byType(BackButton));
    await app.tap(find.byType(BackButton));
    await app.tap(find.text('Rare e mitiche'));
    await shoot('2-raccoglitore');
    await app.tap(find.byTooltip('Cerca nel raccoglitore'));
    await tester.enterText(find.byType(EditableText), 'c');
    await app.settle();
    await shoot('12-cerca-nel-raccoglitore');
    await app.tap(find.byTooltip('Chiudi ricerca'));
    await app.tap(app.pocket(0));
    await shoot('3-selezione');
    await app.tap(find.text('Dettagli'));
    await shoot('4-dettagli');
    await app.tap(find.byTooltip('Chiudi'));
    await app.tap(find.byTooltip('Altre azioni'));
    await app.tap(find.text('Modifica raccoglitore'));
    await shoot('5-modifica');
    await app.tap(find.bySemanticsLabel('4 per 4'));
    await app.tap(find.text('Salva'));
    await shoot('6-raccoglitore-4x4');
    await app.tap(find.byTooltip('Aggiungi carta'));
    await app.searchCard('bolt', 'Lightning Bolt');
    await shoot('7-ricerca');
    await app.tap(find.text('Lightning Bolt').last);
    await shoot('8-aggiungi');
    await app.close();
  });
}
