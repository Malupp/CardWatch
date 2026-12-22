import 'package:card_watch/data/tracking_repository.dart';
import 'package:card_watch/domain/tracked_card.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite/sqflite.dart';

import 'test_database.dart';

void main() {
  late Database db;
  late TrackingRepository repository;
  late String id;

  setUp(() async {
    db = await openTestDatabase();
    repository = TrackingRepository(db);
    id = await repository.track(
      printing: printing('a'),
      source: PriceSource.lowestOffer,
      targetCents: 400,
    );
  });
  tearDown(() => db.close());

  test('tiene un solo prezzo per giorno, l ultimo', () async {
    await repository.recordPrice(id, 500, DateTime(2026, 12, 21, 8));
    await repository.recordPrice(id, 450, DateTime(2026, 12, 21, 20));
    await repository.recordPrice(id, 420, DateTime(2026, 12, 22, 8));

    final history = await repository.history(id);
    expect(
      [for (final p in history) (p.day, p.cents)],
      [('2026-12-21', 450), ('2026-12-22', 420)],
    );
  });

  test('un errore non cancella l ultimo successo', () async {
    final at = DateTime(2026, 12, 22, 8);
    await repository.recordPrice(id, 420, at);
    await repository.recordFailure(id, 'timeout');

    final card = (await repository.trackedCards()).single;
    expect(card.lastError, 'timeout');
    expect(card.lastSuccessAt!.isAtSameMomentAs(at), isTrue);
    expect(await repository.history(id), hasLength(1));
  });

  test('un successo azzera l errore', () async {
    await repository.recordFailure(id, 'timeout');
    await repository.recordPrice(id, 420, DateTime(2026, 12, 22));
    expect((await repository.trackedCards()).single.lastError, isNull);
  });

  test('l obiettivo si puo cambiare e togliere', () async {
    await repository.setTarget(id, 350);
    expect((await repository.trackedCards()).single.targetCents, 350);
    await repository.setTarget(id, null);
    expect((await repository.trackedCards()).single.targetCents, isNull);
  });

  test('smettere di monitorare elimina anche lo storico', () async {
    await repository.recordPrice(id, 420, DateTime(2026, 12, 22));
    await repository.untrack(id);
    expect(await repository.trackedCards(), isEmpty);
    expect(await db.query('price_points'), isEmpty);
  });
}
