import '../data/library.dart';
import '../data/scryfall_client.dart';

/// Abbina a Scryfall le stampe importate dalla v1.
///
/// Sostituisce solo quando nome e set portano a un'unica stampa. Le altre
/// restano nell'elenco da confermare a mano.
Future<int> matchLegacyPrintings(Library library, ScryfallClient client) async {
  var matched = 0;
  for (final printing in library.toReview) {
    final setCode = printing.setCode;
    if (printing.needsReview || setCode == null) continue;
    final name = printing.name.replaceAll('"', '');
    final found = await client.searchExact('!"$name" set:$setCode');
    if (found.results.length != 1 || found.next != null) continue;
    await library.replacePrinting(printing.id, found.results.single.printing);
    matched++;
  }
  return matched;
}
