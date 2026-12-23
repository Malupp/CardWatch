/// Testo di gioco di una faccia di una carta, in inglese.
class CardRules {
  const CardRules({
    required this.name,
    required this.cost,
    required this.type,
    required this.text,
    required this.stats,
  });

  final String name;

  /// Ad esempio `{2}{R}`.
  final String cost;
  final String type;
  final String text;

  /// Forza/costituzione, lealta' o difesa, vuoto se non c'e'.
  final String stats;
}
