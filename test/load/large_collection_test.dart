import 'package:card_watch/domain/card_filter.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite/sqflite.dart';

import '../support/price_fixtures.dart';
import '../ui/app_harness.dart';

/// Raccolta molto piu' grande del normale. I tempi stampati servono a
/// confrontare le modifiche: il codice nei test non e' ottimizzato come
/// nell'app. I limiti sono larghi per non fallire su un server lento.
void main() {
  const cards = 10000;
  const binders = 25;
  const wishes = 3000;
  const names = ['Dragon', 'Wolf', 'Knight', 'Forest', 'Angel', 'Goblin'];
  const kinds = ['Shivan', 'Silver', 'Ancient', 'Lost', 'Burning', 'Quiet'];

  Future<void> fill(Database db) => db.transaction((txn) async {
    final batch = txn.batch();
    const now = '2026-12-24T00:00:00.000Z';
    for (var i = 0; i < binders; i++) {
      batch.insert('binders', {
        'id': 'b$i',
        'game_id': 'magic',
        'name': 'Raccoglitore $i',
        'format': 'grid3x3',
        'cover': 'black',
        'created_at': now,
      });
    }
    batch.insert('wishlists', {
      'id': 'w',
      'game_id': 'magic',
      'name': 'Desideri',
      'created_at': now,
    });
    for (var i = 0; i < cards; i++) {
      batch.insert('printings', {
        'id': 'scryfall:s${i % 90}/$i',
        'game_id': 'magic',
        'name': '${kinds[i ~/ 6 % 6]} ${names[i % 6]} $i',
        'set_name': 'Espansione numero ${i % 90}',
        'set_code': 's${i % 90}',
        'collector_number': '$i',
        'cardmarket_id': i + 1,
        'needs_review': 0,
      });
      batch.insert('owned_cards', {
        'id': 'c$i',
        'printing_id': 'scryfall:s${i % 90}/$i',
        'quantity': 1 + i % 3,
        'is_foil': i % 10 == 0 ? 1 : 0,
        'language': i.isEven ? 'it' : 'en',
        'card_condition': 'Near Mint',
        'binder_id': 'b${i % binders}',
        'slot': i ~/ binders,
        'created_at': now,
      });
      if (i < wishes) {
        batch.insert('wishlist_cards', {
          'id': 'd$i',
          'wishlist_id': 'w',
          'printing_id': 'scryfall:s${i % 90}/$i',
          'is_foil': 0,
          'quantity': 2,
          'created_at': now,
        });
      }
    }
    await batch.commit(noResult: true);
  });

  Future<T> timed<T>(String name, Future<T> Function() action) async {
    final watch = Stopwatch()..start();
    final result = await action();
    debugPrint('TEMPO $name: ${watch.elapsedMilliseconds} ms');
    expect(watch.elapsed, lessThan(const Duration(seconds: 20)), reason: name);
    return result;
  }

  testWidgets('regge 10.000 carte', (tester) async {
    final app = await AppHarness.create(tester);
    await app.run(() => fill(app.db));
    await app.run(() => timed('lettura raccolta', app.library.refresh));
    await app.run(
      () => timed(
        'spostamento carta',
        () => app.library.place('c0', 'b1', 5000),
      ),
    );
    await app.run(
      () => timed('una copia in piu', () => app.library.setQuantity('c0', 9)),
    );
    final backup = await app.run(
      () => timed('esporta backup', app.library.exportBackup),
    );
    await app.run(
      () => timed('ripristina backup', () => app.library.restoreBackup(backup)),
    );
    expect(app.library.cards, hasLength(cards));
    expect(app.library.wishlistCards, hasLength(wishes));

    for (final attempt in ['prima', 'seconda']) {
      await timed('filtro, $attempt volta', () async {
        final filter = CardFilter('dragon shiv');
        expect(app.library.cards.where(filter.matches).length, greaterThan(9));
      });
    }

    await timed(
      'apertura home',
      () => app.start(
        guide: priceGuide([
          for (var i = 0; i < cards; i++) {'idProduct': i + 1, 'trend': 1.5},
        ]),
      ),
    );
    await app.tap(find.byTooltip('Cerca nella raccolta'));
    for (final text in ['d', 'dr', 'dra', 'dragon 42']) {
      await timed('raccolta, scrivo "$text"', () async {
        await tester.enterText(find.byType(EditableText), text);
        await tester.pump();
      });
    }
    await app.settle();
    expect(find.text('Shivan Dragon 42'), findsNothing);
    expect(find.textContaining('Dragon 42'), findsWidgets);
    await tester.binding.handlePopRoute();
    await app.settle();

    await timed('apertura raccoglitore', () async {
      await tester.tap(find.text('Raccoglitore 0'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));
    });
    await app.settle();
    await app.tap(find.byTooltip('Cerca nel raccoglitore'));
    for (final text in ['w', 'wo', 'wolf']) {
      await timed('raccoglitore, scrivo "$text"', () async {
        await tester.enterText(find.byType(EditableText), text);
        await tester.pump();
      });
    }
    await app.settle();
    await app.close();
  });
}
