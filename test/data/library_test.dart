import 'package:card_watch/data/library.dart';
import 'package:card_watch/domain/binder.dart';
import 'package:card_watch/domain/printing.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite/sqflite.dart';

import 'test_database.dart';

void main() {
  late Database db;
  late Library library;
  late String binder;

  setUp(() async {
    db = await openTestDatabase();
    library = Library(db);
    binder = await library.createBinder(
      gameId: GameIds.magic,
      name: 'Rare',
      format: BinderFormat.grid3x3,
      cover: BinderCover.black,
    );
  });
  tearDown(() => db.close());

  Future<String> add(String id, {int quantity = 1, String? to, int? slot}) async {
    final card = await library.addCard(
      printing: printing(id),
      quantity: quantity,
      isFoil: false,
      binderId: to,
      slot: slot,
    );
    return card.id;
  }

  test('usa la tasca richiesta, altrimenti la prima libera', () async {
    final a = await add('a', to: binder, slot: 1);
    final b = await add('b', to: binder);
    final c = await add('c', to: binder, slot: 1);
    expect(library.slotsOf(binder).map((k, v) => MapEntry(k, v.id)), {
      0: b,
      1: a,
      2: c,
    });
  });

  test('una copia in piu non sposta la carta gia sistemata', () async {
    final a = await add('a', to: binder, slot: 5);
    expect(await add('a', to: binder, slot: 0), a);
    expect(library.slotsOf(binder).keys, [5]);
    expect(library.card(a)!.quantity, 2);
  });

  test('conta tutti i tocchi ravvicinati', () async {
    final a = await add('a', to: binder);
    final reading = library.refresh();
    final taps = [
      for (var i = 0; i < 6; i++)
        library.setQuantity(a, library.card(a)!.quantity + 1),
    ];
    expect(library.card(a)!.quantity, 7);
    await Future.wait([reading, ...taps]);
    expect(library.card(a)!.quantity, 7);
    await library.refresh();
    expect(library.card(a)!.quantity, 7);
  });

  test('uno scambio aggiorna entrambe le carte senza rileggere tutto', () async {
    final a = await add('a', to: binder, slot: 0);
    final b = await add('b', to: binder, slot: 3);
    final other = await add('c');
    final untouched = library.card(other);
    await library.place(a, binder, 3);
    Map<int, String> slots() =>
        library.slotsOf(binder).map((k, v) => MapEntry(k, v.id));
    expect(slots(), {0: b, 3: a});
    expect(library.card(other), same(untouched));
    await library.unplace(a);
    expect(slots(), {0: b});
    await library.refresh();
    expect(slots(), {0: b});
  });

  test('conta le copie, non le voci', () async {
    await add('a', quantity: 3, to: binder);
    await add('b', quantity: 2);
    expect(library.totalCopies, 5);
    expect(library.copiesIn(binder), 3);
    expect(library.copiesOf('b'), 2);
    expect(library.copiesOf('manca'), 0);
  });

  test('avvisa chi ascolta a ogni modifica', () async {
    var notifications = 0;
    library.addListener(() => notifications++);
    final a = await add('a');
    await library.place(a, binder, 0);
    await library.unplace(a);
    expect(notifications, 3);
  });
}
