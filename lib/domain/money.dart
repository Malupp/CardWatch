/// Importi in centesimi interi, per evitare errori di arrotondamento.
///
/// Accetta sia `1.234,56 €` sia `1,234.56 EUR`. Restituisce `null` se il testo
/// non contiene un importo riconoscibile.
int? parseCents(String text) {
  final cleaned = text.replaceAll(RegExp(r'[^0-9.,]'), '');
  if (!cleaned.contains(RegExp(r'[0-9]'))) return null;

  // Il separatore decimale e' l'ultimo, se seguito da una o due cifre.
  final match = RegExp(r'^(.*)[.,](\d{1,2})$').firstMatch(cleaned);
  final wholePart = match?.group(1) ?? cleaned;
  final decimals = (match?.group(2) ?? '').padRight(2, '0');
  final whole = wholePart.replaceAll(RegExp(r'[.,]'), '');

  return int.parse(whole.isEmpty ? '0' : whole) * 100 + int.parse(decimals);
}

/// `420` diventa `€ 4,20`.
String formatCents(int cents) {
  final decimals = (cents % 100).toString().padLeft(2, '0');
  return '€ ${formatCount(cents ~/ 100)},$decimals';
}

/// `44960` diventa `44.960`.
String formatCount(int count) =>
    '$count'.replaceAllMapped(RegExp(r'\B(?=(\d{3})+$)'), (_) => '.');

/// `2026-12-22` diventa `22/12/2026`.
String formatDay(String day) => day.split('-').reversed.join('/');
