import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite/sqflite.dart';

import '../domain/binder.dart';
import '../domain/money.dart';
import '../domain/printing.dart';
import 'card_group.dart';
import 'card_marketplace.dart';
import '../data/collection_repository.dart';
import '../data/wishlist_repository.dart';

class LegacyImportReport {
  const LegacyImportReport({
    this.owned = 0,
    this.tracked = 0,
    this.binders = 0,
    this.needsReview = 0,
    this.skipped = 0,
  });

  final int owned;
  final int tracked;
  final int binders;

  /// Carte importate la cui stampa va confermata.
  final int needsReview;

  /// Voci illeggibili, rimaste solo nei vecchi dati.
  final int skipped;
}

/// Copia nel database i dati della v1 salvati in `shared_preferences`.
///
/// I vecchi dati vengono solo letti, mai modificati o cancellati.
class LegacyImporter {
  LegacyImporter(this._db, this._prefs);

  final Database _db;
  final SharedPreferences _prefs;

  static const _doneKey = 'legacy_import_done';

  /// Restituisce `null` se l'import era gia' stato eseguito.
  Future<LegacyImportReport?> run() => _db.transaction((txn) async {
    final done = await txn.query(
      'meta',
      where: 'name = ?',
      whereArgs: [_doneKey],
    );
    if (done.isNotEmpty) return null;

    var skipped = 0;
    List<T> read<T>(String key, T Function(Map<String, dynamic>) parse) {
      final items = <T>[];
      for (final text in _prefs.getStringList(key) ?? const <String>[]) {
        try {
          items.add(parse(jsonDecode(text) as Map<String, dynamic>));
        } catch (_) {
          skipped++;
        }
      }
      return items;
    }

    final collection = read('collection', CardMarketplace.fromJson);
    final watchlist = read('watchlist', CardMarketplace.fromJson);
    final groups = read('collection_groups', CardGroup.fromJson);

    // Ogni gruppo diventa un raccoglitore. Una carta occupa una sola tasca:
    // se era in piu' gruppi resta nel primo.
    final positions = <String, (String, int)>{};
    for (final group in groups) {
      final binderId = await CollectionRepository.insertBinder(
        txn,
        gameId: GameIds.magic,
        name: group.title,
        format: BinderFormat.grid3x3,
        cover: BinderCover.black,
      );
      final saved = collection.map(_legacyKey).toSet();
      var slot = 0;
      for (final key in group.cardKeys) {
        if (!saved.contains(key) || positions.containsKey(key)) continue;
        positions[key] = (binderId, slot++);
      }
    }

    var needsReview = 0;
    for (final card in collection) {
      final printing = _printing(card);
      if (printing.needsReview) needsReview++;
      await CollectionRepository.upsertPrinting(txn, printing);
      // `remove`: una eventuale voce doppia non deve riusare la stessa tasca.
      final position = positions.remove(_legacyKey(card));
      await CollectionRepository.insertOwned(
        txn,
        printingId: printing.id,
        // `card.quantity` era la disponibilita' del venditore, non le copie.
        quantity: 1,
        isFoil: card.isFoil,
        language: _known(card.language),
        condition: _known(card.condition),
        binderId: position?.$1,
        slot: position?.$2,
      );
    }

    final tracked = <Map<String, Object?>>[];
    for (final card in watchlist) {
      final printing = _printing(card);
      if (printing.needsReview) needsReview++;
      await CollectionRepository.upsertPrinting(txn, printing);
      final threshold = card.priceThresholdEur;
      tracked.add({
        'printing_id': printing.id,
        'is_foil': card.isFoil ? 1 : 0,
        // Senza soglia la v1 avvisava sotto il prezzo salvato.
        'target_cents': threshold == null
            ? parseCents(card.price.formatted)
            : (threshold * 100).round(),
      });
    }
    await WishlistRepository.importTracked(txn, tracked);

    await txn.insert('meta', {
      'name': _doneKey,
      'content': DateTime.now().toUtc().toIso8601String(),
    });
    return LegacyImportReport(
      owned: collection.length,
      tracked: watchlist.length,
      binders: groups.length,
      needsReview: needsReview,
      skipped: skipped,
    );
  });

  /// Chiave usata dalla v1 per i gruppi.
  static String _legacyKey(CardMarketplace card) =>
      '${card.expansion.nameEn}__${card.user.username}';

  static String? _known(String text) => text == 'N/A' ? null : text;

  static Printing _printing(CardMarketplace card) {
    final properties = card.propertiesHash;
    String? text(String key) {
      final content = properties[key]?.toString().trim() ?? '';
      return content.isEmpty ? null : content;
    }

    final name = text('name');
    final setCode = text('scryfallSetCode') ?? card.expansion.code;
    final blueprintId = int.tryParse('${properties['blueprintId']}') ?? 0;
    // Le carte salvate dalla vecchia home non hanno il codice del set e il loro
    // blueprint era il primo con quel nome: la stampa potrebbe essere un'altra.
    final reliable =
        name != null && blueprintId > 0 && card.expansion.code.isNotEmpty;

    return Printing(
      id: reliable
          ? 'cardtrader:$blueprintId'
          : 'legacy:${jsonEncode([name, card.expansion.nameEn])}',
      gameId: GameIds.magic,
      name: name ?? card.expansion.nameEn,
      setName: card.expansion.nameEn,
      setCode: setCode.isEmpty ? null : setCode,
      imageUrl: text('imageNormalUrl') ?? text('imageUrl'),
      needsReview: !reliable,
    );
  }
}
