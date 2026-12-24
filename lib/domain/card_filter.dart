import 'card_attributes.dart';
import 'owned_card.dart';

/// Filtro per le carte possedute: ogni parola cercata deve essere l'inizio di
/// una parola di nome, set, codice, numero, lingua o condizione.
class CardFilter {
  CardFilter(String query) : _wanted = _words(query);

  final List<String> _wanted;

  bool get isEmpty => _wanted.isEmpty;

  /// Le parole di una carta si calcolano una volta sola: con migliaia di carte
  /// rifarlo a ogni lettera digitata si sente.
  static final _wordsOf = Expando<List<String>>();

  bool matches(OwnedCard card) {
    final words = _wordsOf[card] ??= _cardWords(card);
    return _wanted.every(
      (wanted) => words.any((word) => word.startsWith(wanted)),
    );
  }

  static List<String> _cardWords(OwnedCard card) {
    final printing = card.printing;
    return _words(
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
  }

  static const _accents = {
    'à': 'a', 'á': 'a', 'â': 'a', 'ä': 'a', 'ã': 'a', //
    'è': 'e', 'é': 'e', 'ê': 'e', 'ë': 'e',
    'ì': 'i', 'í': 'i', 'î': 'i', 'ï': 'i',
    'ò': 'o', 'ó': 'o', 'ô': 'o', 'ö': 'o', 'õ': 'o',
    'ù': 'u', 'ú': 'u', 'û': 'u', 'ü': 'u',
    'ç': 'c', 'ñ': 'n', 'æ': 'ae',
  };

  static final _accented = RegExp('[${_accents.keys.join()}]');
  static final _apostrophes = RegExp("['’]");
  static final _separators = RegExp(r'[^\p{L}\p{N}]+', unicode: true);

  static List<String> _words(String text) => text
      .toLowerCase()
      .replaceAllMapped(
        _accented,
        (match) => _accents[match[0]]!,
      )
      // "Jace's" si trova anche scrivendo "jaces".
      .replaceAll(_apostrophes, '')
      .split(_separators)
      .where((word) => word.isNotEmpty)
      .toList();
}
