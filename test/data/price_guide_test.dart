import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:card_watch/data/market_prices.dart';
import 'package:card_watch/data/price_guide.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../support/price_fixtures.dart';

void main() {
  final products = [
    {
      'idProduct': 30,
      'idCategory': 1,
      'avg': 0.08,
      'low': 0.02,
      'trend': 0.07,
      'avg1': 0.05,
      'avg7': 0.08,
      'avg30': 0.06,
      'avg-foil': 0.4,
      'low-foil': 0.05,
      'trend-foil': 0.35,
      'avg30-foil': 0.36,
    },
    {
      'idProduct': 10,
      'avg': null,
      'low': 1.5,
      'trend': 2,
      'avg30': 1.99,
      'avg-foil': null,
      'low-foil': null,
      'trend-foil': 0,
    },
    {'idProduct': 20, 'trend': 0, 'avg': null, 'low': null},
  ];

  test('legge tutti i prezzi, anche con prodotti in disordine', () {
    final guide = priceGuide(products);
    expect(guide.day, '2026-12-22');
    expect(guide.productCount, 3);

    final normal = guide.price(30, isFoil: false)!;
    expect(
      (normal.trend, normal.average30, normal.average, normal.lowest),
      (7, 6, 8, 2),
    );
    final foil = guide.price(30, isFoil: true)!;
    expect(
      (foil.trend, foil.average30, foil.average, foil.lowest),
      (35, 36, 40, 5),
    );
  });

  test('null e zero sono prezzi mancanti, non gratis', () {
    final guide = priceGuide(products);
    expect(guide.price(10, isFoil: false)!.average, isNull);
    expect(guide.price(10, isFoil: true), isNull);
    expect(guide.price(20, isFoil: false), isNull);
    expect(guide.price(99, isFoil: false), isNull);
  });

  test('salvare e rileggere non cambia nulla', () {
    final guide = priceGuide(products);
    final copy = PriceGuide.fromBytes(guide.toBytes());
    expect(copy.day, guide.day);
    expect(copy.downloadedAt, guide.downloadedAt);
    expect(copy.price(30, isFoil: true)!.trend, 35);
  });

  test('rifiuta file troncati o di altro tipo', () {
    final whole = priceGuideJson(products);
    for (final bytes in [
      Uint8List.sublistView(whole, 0, whole.length - 40),
      utf8.encode('<html>Manutenzione</html>'),
      utf8.encode('{}'),
      priceGuideJson([]),
    ]) {
      expect(
        () => PriceGuide.parse(bytes, downloadedAt: DateTime(2026)),
        throwsFormatException,
      );
    }
    expect(() => PriceGuide.fromBytes(Uint8List(7)), throwsFormatException);
  });

  test('il listino scade alle 4 del mattino', () {
    final now = DateTime(2026, 12, 23, 9);
    expect(MarketPrices.isStale(DateTime(2026, 12, 23, 5), now), isFalse);
    expect(MarketPrices.isStale(DateTime(2026, 12, 23, 3), now), isTrue);
    final night = DateTime(2026, 12, 23, 1);
    expect(MarketPrices.isStale(DateTime(2026, 12, 22, 5), night), isFalse);
    expect(MarketPrices.isStale(DateTime(2026, 12, 21, 22), night), isTrue);
  });

  test('un errore di rete lascia il listino precedente', () async {
    final folder = Directory.systemTemp.createTempSync();
    addTearDown(() => folder.deleteSync(recursive: true));
    Future<File> file() async => File('${folder.path}/prezzi.bin');
    var online = true;
    MarketPrices create() => MarketPrices(
      file: file,
      client: MockClient(
        (_) async => online
            ? http.Response.bytes(priceGuideJson(products), 200)
            : http.Response('', 503),
      ),
    );

    expect(await create().update(), isTrue);

    online = false;
    final prices = create();
    await prices.load();
    expect(await prices.update(), isFalse);
    expect(prices.error, isNotNull);
    expect(prices.guide!.price(30, isFoil: false)!.trend, 7);
  });

  test('su rete mobile aspetta il Wi-Fi, salvo permesso', () async {
    SharedPreferences.setMockInitialValues({});
    final folder = Directory.systemTemp.createTempSync();
    addTearDown(() => folder.deleteSync(recursive: true));
    final prices = MarketPrices(
      file: () async => File('${folder.path}/prezzi.bin'),
      preferences: await SharedPreferences.getInstance(),
      onMobileData: () async => true,
      client: MockClient(
        (_) async => http.Response.bytes(priceGuideJson(products), 200),
      ),
    );

    expect(await prices.updateIfNeeded(), isFalse);
    expect(prices.guide, isNull);
    expect(prices.waitingForWifi, isTrue);
    await prices.setMobileData(true);
    expect(await prices.updateIfNeeded(), isTrue);
    expect(prices.waitingForWifi, isFalse);
  });
}
