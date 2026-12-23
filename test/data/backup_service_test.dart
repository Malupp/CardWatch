import 'dart:convert';

import 'package:card_watch/data/backup_service.dart';
import 'package:card_watch/data/collection_repository.dart';
import 'package:card_watch/data/tracking_repository.dart';
import 'package:card_watch/domain/printing.dart';
import 'package:card_watch/domain/tracked_card.dart';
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
    final tracking = TrackingRepository(db);
    final tracked = await tracking.track(
      printing: printing('b'),
      source: PriceSource.market,
    );
    await tracking.recordPrice(tracked, 420, DateTime(2026, 12, 22));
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
    (missingTable['tables'] as Map).remove('price_points');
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

  test('accetta i backup della versione 1', () async {
    final service = BackupService(db);
    final old = jsonDecode(await service.export()) as Map<String, dynamic>;
    old['version'] = 1;
    final tables = old['tables'] as Map<String, dynamic>
      ..remove('market_history');
    for (final row in tables['printings'] as List) {
      (row as Map).remove('cardmarket_id');
    }
    await service.restore(jsonEncode(old));
    expect(await db.query('owned_cards'), hasLength(1));
  });
}
