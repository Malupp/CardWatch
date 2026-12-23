import 'dart:convert';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:card_watch/domain/binder.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

import 'app_harness.dart';

/// Salva in `build/screenshots` le schermate principali, da rivedere a occhio.
void main() {
  Future<void> loadFonts() async {
    final manifest =
        jsonDecode(await rootBundle.loadString('FontManifest.json')) as List;
    for (final family in manifest.cast<Map<String, dynamic>>()) {
      final loader = FontLoader(family['family'] as String);
      for (final font in (family['fonts'] as List).cast<Map>()) {
        loader.addFont(rootBundle.load(font['asset'] as String));
      }
      await loader.load();
    }
  }

  testWidgets('schermate', (tester) async {
    final app = await AppHarness.create(tester);
    await app.run(() async => loadFonts());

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
      );
    }
    await app.card('Lupo di cenere');
    await app.card('Golem di sale');

    await app.start();
    await shoot('1-home');
    await app.tap(find.text('Rare e mitiche'));
    await shoot('2-raccoglitore');
    await app.tap(app.pocket(0));
    await shoot('3-selezione');
    await app.tap(find.text('Dettagli'));
    await shoot('4-dettagli');
    await tester.tapAt(const Offset(20, 60));
    await app.settle();
    await app.tap(find.byTooltip('Modifica raccoglitore'));
    await shoot('5-modifica');
    await app.tap(find.bySemanticsLabel('4 per 4'));
    await app.tap(find.text('Salva'));
    await shoot('6-raccoglitore-4x4');
    await app.tap(find.byTooltip('Aggiungi carta'));
    await tester.enterText(find.byType(EditableText), 'bolt');
    await tester.pump(const Duration(milliseconds: 500));
    await app.settle();
    await shoot('7-ricerca');
    await app.tap(find.text('Lightning Bolt'));
    await shoot('8-aggiungi');
    await app.close();
  });
}
