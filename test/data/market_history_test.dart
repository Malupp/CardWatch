import 'dart:io';

import 'package:card_watch/data/app_database.dart';
import 'package:card_watch/data/cardmarket_linker.dart';
import 'package:card_watch/data/library.dart';
import 'package:card_watch/data/scryfall_client.dart';
import 'package:card_watch/domain/printing.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/testing.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import '../support/price_fixtures.dart';
import '../support/scryfall_fixtures.dart';
import 'test_database.dart';

void main() {
  const saved = Printing(
    id: 'scryfall:tst/1',
    gameId: GameIds.magic,
    name: 'Uno',
    setName: 'Set di prova',
    setCode: 'tst',
    collectorNumber: '1',
  );

  test('abbina le carte salvate e registra un prezzo al giorno', () async {
    final db = await openTestDatabase();
    addTearDown(db.close);
    final library = Library(db);
    await library.addCard(printing: saved, quantity: 1, isFoil: false);

    await linkCardmarketIds(
      library,
      ScryfallClient(
        minInterval: Duration.zero,
        client: MockClient(
          (_) async => jsonResponse([scryfallCard('Uno', cardmarketId: 42)]),
        ),
      ),
    );
    expect(library.cards.single.printing.cardmarketId, 42);

    for (final trend in [1.0, 1.5]) {
      await library.recordMarketPrices(
        priceGuide([
          {'idProduct': 42, 'trend': trend},
        ]),
      );
    }
    expect((await library.marketHistory(42)).single.cents, 150);

    // Aggiungerla di nuovo da una ricerca senza id non cancella l'abbinamento.
    await library.addCard(printing: saved, quantity: 1, isFoil: false);
    expect(library.cards.single.printing.cardmarketId, 42);
  });

  test('aggiorna un database della versione 1 senza perdere carte', () async {
    sqfliteFfiInit();
    final folder = Directory.systemTemp.createTempSync();
    addTearDown(() => folder.deleteSync(recursive: true));
    final path = '${folder.path}/vecchio.db';
    final old = await databaseFactoryFfiNoIsolate.openDatabase(
      path,
      options: OpenDatabaseOptions(
        version: 1,
        onCreate: (db, _) async {
          for (final statement in AppDatabase.schemaV1) {
            await db.execute(statement);
          }
        },
      ),
    );
    await old.insert('printings', {
      'id': 'scryfall:tst/1',
      'game_id': 'magic',
      'name': 'Uno',
      'set_name': 'Set',
    });
    await old.insert('owned_cards', {
      'id': 'a',
      'printing_id': 'scryfall:tst/1',
      'is_foil': 0,
      'quantity': 2,
      'created_at': '2026-12-22',
    });
    for (final (id, target) in [('t1', 300), ('t2', 500)]) {
      await old.insert('tracked_cards', {
        'id': id,
        'printing_id': 'scryfall:tst/1',
        'source': 'lowestOffer',
        'is_foil': 0,
        'target_cents': target,
        'created_at': '2026-12-22',
      });
    }
    await old.close();

    final db = await AppDatabase.open(
      factory: databaseFactoryFfiNoIsolate,
      path: path,
    );
    addTearDown(db.close);
    final library = Library(db);
    await library.refresh();
    expect(library.cards.single.quantity, 2);
    expect(await library.marketHistory(), isEmpty);
    expect(library.wishlistCards.single.targetCents, 500);
    expect(library.wishlists.single.name, 'Monitorate');
  });
}
