import 'dart:convert';

import 'package:card_watch/app/app.dart';
import 'package:card_watch/app/app_updater.dart';
import 'package:card_watch/app/auto_backup.dart';
import 'package:card_watch/app/device.dart';
import 'package:card_watch/app/price_notifications.dart';
import 'package:card_watch/data/card_camera.dart';
import 'package:card_watch/data/library.dart';
import 'package:card_watch/data/market_prices.dart';
import 'package:card_watch/data/price_guide.dart';
import 'package:card_watch/data/scryfall_client.dart';
import 'package:card_watch/domain/binder.dart';
import 'package:card_watch/domain/card_reading.dart';
import 'package:card_watch/domain/printing.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite/sqflite.dart';

import '../data/test_database.dart';
import '../support/fake_photo.dart';
import '../support/scryfall_fixtures.dart';

/// Conta le richieste di permesso invece di aprire quella di Android.
class FakeNotifications extends PriceNotifications {
  int requests = 0;

  @override
  Future<bool> requestPermission() async {
    requests++;
    return true;
  }
}

/// Registra le richieste ad Android invece di eseguirle.
class FakeDevice extends Device {
  final backups = <String>[];
  final installed = <String>[];

  @override
  bool get isAndroid => true;

  @override
  Future<bool> saveBackup(
    String name,
    Uint8List content, {
    required int keep,
  }) async {
    backups.add(name);
    return true;
  }

  @override
  Future<void> installApk(String path) async => installed.add(path);
}

/// Restituisce il testo indicato invece di aprire la fotocamera.
class FakeCamera extends CardCamera {
  List<TextBox>? lines;

  @override
  Future<CardPhoto?> capture({required bool fromGallery}) async =>
      switch (lines) {
        null => null,
        final lines => FakePhoto(lines: lines),
      };
}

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

  final notifications = FakeNotifications();
  final camera = FakeCamera();
  final device = FakeDevice();
  final WidgetTester tester;
  final Database db;
  final Library library;

  static Future<AppHarness> create(WidgetTester tester) async {
    tester.view.physicalSize = const Size(1170, 2532);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);

    final harness = await tester.runAsync(() async {
      SharedPreferences.setMockInitialValues({});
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
    int? cardmarketId,
  }) => run(() async {
    final card = await library.addCard(
      printing: Printing(
        id: 'scryfall:tst/$name',
        gameId: GameIds.magic,
        name: name,
        setName: 'Set di prova',
        setCode: 'tst',
        collectorNumber: '1',
        cardmarketId: cardmarketId,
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

  /// Risposta predefinita: un solo nome con una sola stampa.
  static http.Response _oneCard(http.Request request) =>
      request.url.path.endsWith('autocomplete')
      ? jsonResponse(['Lightning Bolt'])
      : jsonResponse([
          scryfallCard('Lightning Bolt', eur: '1.25')..remove('image_uris'),
        ]);

  Future<void> start({
    MockClientHandler? scryfall,
    PriceGuide? guide,
    AppUpdater? updater,
  }) async {
    await tester.pumpWidget(
      CardWatchApp(
        library: library,
        prices: MarketPrices(
          guide: guide,
          client: MockClient((_) async => http.Response('', 500)),
        ),
        notifications: notifications,
        camera: camera,
        backup: AutoBackup(device),
        updater: updater ?? AppUpdater(device, version: ''),
        scryfall: ScryfallClient(
          minInterval: Duration.zero,
          client: MockClient(
            scryfall ?? (request) async => _oneCard(request),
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

  /// Scrive un nome e sceglie il primo suggerimento.
  Future<void> searchCard(String text, String name) async {
    await tester.enterText(find.byType(EditableText), text);
    await tester.pump(const Duration(milliseconds: 500));
    await settle();
    await tap(find.text(name));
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
