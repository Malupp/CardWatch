import 'package:card_watch/data/collection_repository.dart';
import 'package:card_watch/data/price_guide.dart';
import 'package:card_watch/data/wishlist_repository.dart';
import 'package:card_watch/domain/printing.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite/sqflite.dart';

import '../support/price_fixtures.dart';
import 'test_database.dart';

void main() {
  late Database db;
  late WishlistRepository repository;
  late String list;

  Printing card(int id) => Printing(
    id: 'scryfall:tst/$id',
    gameId: GameIds.magic,
    name: 'Carta $id',
    setName: 'Set',
    cardmarketId: id,
  );
  PriceGuide guide(double trend) => priceGuide([
    {'idProduct': 1, 'trend': trend, 'trend-foil': trend * 10},
  ]);

  setUp(() async {
    db = await openTestDatabase();
    repository = WishlistRepository(db);
    list = await repository.create(gameId: GameIds.magic, name: 'Lista');
  });
  tearDown(() => db.close());

  Future<List<int>> alerts(double trend) async => [
    for (final alert in await repository.collectAlerts(guide(trend)))
      alert.priceCents,
  ];

  test('avvisa una volta sola finche il prezzo non risale', () async {
    await repository.add(
      list,
      printing: card(1),
      isFoil: false,
      targetCents: 500,
    );
    expect(await alerts(6), isEmpty);
    expect(await alerts(5), [500]);
    expect(await alerts(4), isEmpty);
    expect(await alerts(6), isEmpty);
    expect(await alerts(4.5), [450]);
  });

  test('un nuovo obiettivo riattiva l avviso', () async {
    await repository.add(
      list,
      printing: card(1),
      isFoil: false,
      targetCents: 500,
    );
    await alerts(4);
    final id = (await repository.cards()).single.id;
    await repository.setTarget(id, 450);
    expect(await alerts(4), [400]);
    await repository.setTarget(id, null);
    expect(await alerts(1), isEmpty);
  });

  test('non avvisa per carte possedute, foil diverse o senza prezzo', () async {
    await repository.add(
      list,
      printing: card(1),
      isFoil: false,
      targetCents: 500,
    );
    await repository.add(
      list,
      printing: card(1),
      isFoil: true,
      targetCents: 500,
    );
    await repository.add(
      list,
      printing: card(9),
      isFoil: false,
      targetCents: 500,
    );
    await CollectionRepository(db).addCard(printing: card(1));
    expect(await alerts(4), isEmpty);
  });

  test('aggiungere di nuovo una carta somma le copie', () async {
    await repository.add(
      list,
      printing: card(1),
      isFoil: false,
      targetCents: 500,
    );
    await repository.add(list, printing: card(1), isFoil: false, quantity: 2);
    final wish = (await repository.cards()).single;
    expect((wish.quantity, wish.targetCents), (3, 500));
  });

  test('un set intero non tocca le carte gia in lista', () async {
    await repository.add(list, printing: card(1), isFoil: false, quantity: 4);
    await repository.addAll(list, [
      for (var id = 1; id <= 3; id++) (printing: card(id), isFoil: false),
    ]);
    expect((await repository.cards()).map((c) => c.quantity), [4, 1, 1]);
  });

  test('eliminare la wishlist elimina le sue carte', () async {
    await repository.add(list, printing: card(1), isFoil: false);
    await repository.delete([list]);
    expect(await repository.cards(), isEmpty);
  });

  test('sostituire una stampa non crea doppioni', () async {
    await repository.add(list, printing: printing('legacy:x'), isFoil: false);
    await repository.add(list, printing: card(1), isFoil: false);
    await CollectionRepository(db).replacePrinting('legacy:x', card(1));
    expect((await repository.cards()).single.printing.id, card(1).id);
  });
}
