import 'card_attributes.dart';
import 'owned_card.dart';

/// Filtro per le carte possedute: ogni parola cercata deve essere l'inizio di
/// una parola di nome, set, codice, numero, lingua o condizione.
class CardFilter {
  CardFilter(String query) : _wanted = _words(query);

  final List<String> _wanted;

  bool get isEmpty => _wanted.isEmpty;

  bool matches(OwnedCard card) {
    final printing = card.printing;
    final words = _words(
      [
        printing.name,
        printing.setName,
        ?printing.setCode,
        ?printing.collectorNumber,
        ?cardLanguages[card.language],
        ?cardConditions[card.condition],
        if (card.isFoil) 'foil',
      ].join(' '),
    );
    return _wanted.every(
      (wanted) => words.any((word) => word.startsWith(wanted)),
    );
  }

  static const _accents = {
    'à': 'a', 'á': 'a', 'â': 'a', 'ä': 'a', 'ã': 'a', //
    'è': 'e', 'é': 'e', 'ê': 'e', 'ë': 'e',
    'ì': 'i', 'í': 'i', 'î': 'i', 'ï': 'i',
    'ò': 'o', 'ó': 'o', 'ô': 'o', 'ö': 'o', 'õ': 'o',
    'ù': 'u', 'ú': 'u', 'û': 'u', 'ü': 'u',
    'ç': 'c', 'ñ': 'n', 'æ': 'ae',
  };

  static List<String> _words(String text) => text
      .toLowerCase()
      .replaceAllMapped(
        RegExp('[${_accents.keys.join()}]'),
        (match) => _accents[match[0]]!,
      )
      // "Jace's" si trova anche scrivendo "jaces".
      .replaceAll(RegExp("['’]"), '')
      .split(RegExp(r'[^\p{L}\p{N}]+', unicode: true))
      .where((word) => word.isNotEmpty)
      .toList();
}
