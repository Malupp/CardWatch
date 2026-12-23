import 'dart:convert';

import 'package:card_watch/data/backup_service.dart';
import 'package:card_watch/data/collection_repository.dart';
import 'package:card_watch/data/wishlist_repository.dart';
import 'package:card_watch/domain/printing.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite/sqflite.dart';

import 'test_database.dart';

void main() {
  late Database db;

  setUp(() async {
    db = await openTestDatabase();
    final collection = CollectionRepository(db);
    final binder = await collection.createBinder(
      gameId: GameIds.magic,
      name: 'Rare',
    );
    final card = await collection.addCard(printing: printing('a'), quantity: 2);
    await collection.place(card, binderId: binder, slot: 5);
    final wishes = WishlistRepository(db);
    final wishlist = await wishes.create(gameId: GameIds.magic, name: 'Set');
    await wishes.add(
      wishlist,
      printing: printing('b'),
      isFoil: true,
      targetCents: 420,
    );
  });
  tearDown(() => db.close());

  test('esportare e ripristinare altrove conserva tutto', () async {
    final backup = await BackupService(db).export();
    final other = await openTestDatabase();
    addTearDown(other.close);

    await BackupService(other).restore(backup);

    expect(await BackupService(other).export(), backup);
  });

  test('un backup non valido lascia intatti i dati', () async {
    final service = BackupService(db);
    final before = await service.export();

    final missingTable = jsonDecode(before) as Map<String, dynamic>;
    (missingTable['tables'] as Map).remove('wishlist_cards');
    final badColumn = jsonDecode(before) as Map<String, dynamic>;
    ((badColumn['tables'] as Map)['binders'] as List).first['altro'] = 1;
    final newer = jsonDecode(before) as Map<String, dynamic>;
    newer['version'] = 99;

    for (final text in [
      'non json',
      '{}',
      jsonEncode(missingTable),
      jsonEncode(badColumn),
      jsonEncode(newer),
    ]) {
      await expectLater(service.restore(text), throwsFormatException);
      expect(await service.export(), before);
    }
  });

  test('accetta i backup delle versioni precedenti', () async {
    final service = BackupService(db);
    final current = await service.export();
    for (final version in [1, 2]) {
      final old = jsonDecode(current) as Map<String, dynamic>;
      old['version'] = version;
      final tables = old['tables'] as Map<String, dynamic>
        ..remove('wishlists')
        ..remove('wishlist_cards')
        ..['price_points'] = <Object>[]
        ..['tracked_cards'] = [
          {'printing_id': 'b', 'is_foil': 0, 'target_cents': 150},
        ];
      if (version == 1) tables.remove('market_history');

      await service.restore(jsonEncode(old));

      expect(await db.query('owned_cards'), hasLength(1));
      final wish = (await WishlistRepository(db).cards()).single;
      expect((wish.printing.id, wish.targetCents), ('b', 150));
    }
  });
}
