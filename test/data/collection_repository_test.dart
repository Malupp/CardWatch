import 'package:card_watch/data/collection_repository.dart';
import 'package:card_watch/domain/binder.dart';
import 'package:card_watch/domain/printing.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite/sqflite.dart';

import 'test_database.dart';

void main() {
  late Database db;
  late CollectionRepository repository;
  late String binder;

  setUp(() async {
    db = await openTestDatabase();
    repository = CollectionRepository(db);
    binder = await repository.createBinder(
      gameId: GameIds.magic,
      name: 'Rare',
    );
  });
  tearDown(() => db.close());

  Future<Map<int?, String>> slots([String? id]) async => {
    for (final card in await repository.cardsIn(id ?? binder))
      card.slot: card.id,
  };

  test('una carta nuova e da sistemare', () async {
    final id = await repository.addCard(printing: printing('a'));

    final cards = await repository.unplacedCards();
    expect(cards.single.id, id);
    expect(cards.single.isPlaced, isFalse);
  });

  test('la stessa carta aumenta le copie, anche se gia in una tasca', () async {
    final id = await repository.addCard(printing: printing('a'), quantity: 2);
    await repository.place(id, binderId: binder, slot: 3);

    expect(await repository.addCard(printing: printing('a')), id);

    final card = (await repository.cardsIn(binder)).single;
    expect(card.quantity, 3);
    expect(card.slot, 3);
  });

  test('foil, lingua e condizione diverse sono voci distinte', () async {
    final ids = {
      await repository.addCard(printing: printing('a')),
      await repository.addCard(printing: printing('a'), isFoil: true),
      await repository.addCard(printing: printing('a'), language: 'it'),
      await repository.addCard(printing: printing('a'), condition: 'NM'),
    };
    expect(ids, hasLength(4));
  });

  test('due carte dello stesso raccoglitore si scambiano di posto', () async {
    final a = await repository.addCard(printing: printing('a'));
    final b = await repository.addCard(printing: printing('b'));
    await repository.place(a, binderId: binder, slot: 0);
    await repository.place(b, binderId: binder, slot: 20);

    await repository.place(a, binderId: binder, slot: 20);

    expect(await slots(), {0: b, 20: a});
  });

  test('lo scambio funziona anche fra raccoglitori diversi', () async {
    final other = await repository.createBinder(
      gameId: GameIds.magic,
      name: 'Doppioni',
    );
    final a = await repository.addCard(printing: printing('a'));
    final b = await repository.addCard(printing: printing('b'));
    await repository.place(a, binderId: binder, slot: 1);
    await repository.place(b, binderId: other, slot: 7);

    await repository.place(a, binderId: other, slot: 7);

    expect(await slots(), {1: b});
    expect(await slots(other), {7: a});
  });

  test('una carta da sistemare manda fuori chi occupava la tasca', () async {
    final a = await repository.addCard(printing: printing('a'));
    final b = await repository.addCard(printing: printing('b'));
    await repository.place(a, binderId: binder, slot: 0);

    await repository.place(b, binderId: binder, slot: 0);

    expect(await slots(), {0: b});
    expect((await repository.unplacedCards()).single.id, a);
  });

  test('rimettere una carta nella sua tasca non cambia nulla', () async {
    final a = await repository.addCard(printing: printing('a'));
    await repository.place(a, binderId: binder, slot: 0);
    await repository.place(a, binderId: binder, slot: 0);
    expect(await slots(), {0: a});
  });

  test('rifiuta un altro gioco e lascia la carta dov era', () async {
    final id = await repository.addCard(
      printing: printing('p', gameId: GameIds.pokemon),
    );
    await expectLater(
      repository.place(id, binderId: binder, slot: 0),
      throwsStateError,
    );
    expect((await repository.unplacedCards()).single.id, id);
  });

  test('rifiuta carta, raccoglitore, tasca e quantita non validi', () async {
    final id = await repository.addCard(printing: printing('a'));
    await expectLater(
      repository.place('manca', binderId: binder, slot: 0),
      throwsStateError,
    );
    await expectLater(
      repository.place(id, binderId: 'manca', slot: 0),
      throwsStateError,
    );
    expect(
      () => repository.place(id, binderId: binder, slot: -1),
      throwsArgumentError,
    );
    expect(
      () => repository.addCard(printing: printing('a'), quantity: 0),
      throwsArgumentError,
    );
  });

  test('cambiare formato conserva le tasche', () async {
    final id = await repository.addCard(printing: printing('a'));
    await repository.place(id, binderId: binder, slot: 10);

    await repository.updateBinder(
      binder,
      name: 'Rare',
      format: BinderFormat.grid4x4,
      cover: BinderCover.white,
    );

    expect((await repository.binders()).single.format, BinderFormat.grid4x4);
    expect(await slots(), {10: id});
  });

  test('eliminare un raccoglitore non elimina le carte', () async {
    final id = await repository.addCard(printing: printing('a'));
    await repository.place(id, binderId: binder, slot: 0);

    await repository.deleteBinders([binder]);

    expect(await repository.binders(), isEmpty);
    expect((await repository.unplacedCards()).single.id, id);
  });

  test('zero copie rimuove la carta', () async {
    final id = await repository.addCard(printing: printing('a'));
    await repository.setQuantity(id, 0);
    expect(await repository.unplacedCards(), isEmpty);
  });

  test('filtra le carte da sistemare per gioco', () async {
    await repository.addCard(printing: printing('a'));
    final id = await repository.addCard(
      printing: printing('p', gameId: GameIds.pokemon),
    );
    final cards = await repository.unplacedCards(gameId: GameIds.pokemon);
    expect(cards.single.id, id);
  });

  test('sostituire una stampa conserva carta e tasca', () async {
    final id = await repository.addCard(printing: printing('legacy:x'));
    await repository.place(id, binderId: binder, slot: 2);
    expect((await repository.printingsToReview()).single.id, 'legacy:x');

    await repository.replacePrinting('legacy:x', printing('scryfall:abc/1'));

    final card = (await repository.cardsIn(binder)).single;
    expect((card.id, card.slot), (id, 2));
    expect(card.printing.id, 'scryfall:abc/1');
    expect(await repository.printingsToReview(), isEmpty);
    expect(await db.query('printings'), hasLength(1));
  });
}
