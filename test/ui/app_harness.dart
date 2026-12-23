import 'dart:convert';

import 'package:card_watch/app/app.dart';
import 'package:card_watch/data/library.dart';
import 'package:card_watch/data/scryfall_client.dart';
import 'package:card_watch/domain/binder.dart';
import 'package:card_watch/domain/printing.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/testing.dart';
import 'package:sqflite/sqflite.dart';

import '../data/test_database.dart';
import '../support/scryfall_fixtures.dart';

/// App completa con database in memoria e Scryfall simulato.
class AppHarness {
  AppHarness._(this.tester, this.db, this.library);

  static Future<void>? _fonts;

  /// Con i font veri le misure dei test sono quelle dell'app.
  static Future<void> _loadFonts() async {
    final manifest =
        jsonDecode(await rootBundle.loadString('FontManifest.json')) as List;
    for (final family in manifest.cast<Map<String, dynamic>>()) {
      final loader = FontLoader(family['family'] as String);
      for (final font in (family['fonts'] as List).cast<Map<String, dynamic>>()) {
        loader.addFont(rootBundle.load(font['asset'] as String));
      }
      await loader.load();
    }
  }

  final WidgetTester tester;
  final Database db;
  final Library library;

  static Future<AppHarness> create(WidgetTester tester) async {
    tester.view.physicalSize = const Size(1170, 2532);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);

    final harness = await tester.runAsync(() async {
      await (_fonts ??= _loadFonts());
      final db = await openTestDatabase();
      final library = Library(db);
      await library.refresh();
      return AppHarness._(tester, db, library);
    });
    return harness!;
  }

  Future<T> run<T>(Future<T> Function() action) async =>
      (await tester.runAsync(action)) as T;

  Future<String> binder(
    String name, {
    BinderFormat format = BinderFormat.grid3x3,
    BinderCover cover = BinderCover.black,
  }) => run(
    () => library.createBinder(
      gameId: GameIds.magic,
      name: name,
      format: format,
      cover: cover,
    ),
  );

  Future<String> card(
    String name, {
    String? binderId,
    int? slot,
    int quantity = 1,
  }) => run(() async {
    final card = await library.addCard(
      printing: Printing(
        id: 'scryfall:tst/$name',
        gameId: GameIds.magic,
        name: name,
        setName: 'Set di prova',
        collectorNumber: '1',
      ),
      quantity: quantity,
      isFoil: false,
      language: 'it',
      condition: 'Near Mint',
      binderId: binderId,
      slot: slot,
    );
    return card.id;
  });

  Future<void> start({MockClientHandler? scryfall}) async {
    await tester.pumpWidget(
      CardWatchApp(
        library: library,
        scryfall: ScryfallClient(
          minInterval: Duration.zero,
          client: MockClient(
            scryfall ??
                (_) async => jsonResponse([
                  scryfallCard('Lightning Bolt', eur: '1.25')
                    ..remove('image_uris'),
                ]),
          ),
        ),
      ),
    );
    await settle();
  }

  /// Lascia completare database e rete simulata, poi le animazioni.
  Future<void> settle() async {
    for (var i = 0; i < 6; i++) {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 5)),
      );
      await tester.pump(const Duration(milliseconds: 100));
    }
    await tester.pumpAndSettle();
  }

  Future<void> tap(Finder finder) async {
    await tester.tap(finder);
    await settle();
  }

  Map<int, String> slots(String binderId) => library
      .slotsOf(binderId)
      .map((slot, card) => MapEntry(slot, card.printing.name));

  Finder pocket(int slot) => find.byKey(ValueKey('tasca $slot'));

  Future<void> close() async {
    await tester.pumpWidget(const SizedBox());
    await tester.runAsync(db.close);
  }
}
