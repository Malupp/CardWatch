import 'library.dart';
import 'scryfall_client.dart';

/// Recupera da Scryfall l'id Cardmarket delle carte salvate senza.
Future<void> linkCardmarketIds(Library library, ScryfallClient client) async {
  final missing = {
    for (final printing in library.printings)
      if (printing.cardmarketId == null && printing.id.startsWith('scryfall:'))
        printing.id: printing,
  };
  if (missing.isEmpty) return;
  final found = await client.lookup(missing.values);
  final ids = {
    for (final MapEntry(:key, :value) in found.entries)
      if (missing.containsKey(key)) key: ?value.printing.cardmarketId,
  };
  if (ids.isNotEmpty) await library.setCardmarketIds(ids);
}
