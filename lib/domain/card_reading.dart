import 'dart:math';

/// Riga di testo riconosciuta in una foto, con la sua posizione.
typedef TextBox = ({
  String text,
  double left,
  double top,
  double right,
  double bottom,
});

/// Quello che si e' riusciti a leggere su una carta.
class CardReading {
  const CardReading({
    required this.position,
    this.titles = const [],
    this.setCode,
    this.number,
    this.language,
  });

  /// Tasca della pagina fotografata, da sinistra a destra e dall'alto.
  final int position;

  /// Possibili nomi, dal piu' probabile.
  final List<String> titles;

  /// Set e numero stampati in basso dal 2014. Ci sono entrambi o nessuno.
  final String? setCode;
  final String? number;

  /// Codice di `cardLanguages`, se riconosciuto.
  final String? language;
}

/// Lingue stampate sulle carte e codice usato nell'app, se previsto.
const _printedLanguages = {
  'EN': 'en',
  'IT': 'it',
  'FR': 'fr',
  'DE': 'de',
  'ES': 'es',
  'SP': 'es',
  'JA': 'ja',
  'JP': 'ja',
  'PT': null,
  'RU': null,
  'KO': null,
  'KR': null,
  'CS': null,
  'CT': null,
};

final _setLine = RegExp(
  '(?:^|\\s)([A-Z0-9]{3,5})[^A-Za-z0-9]+(${_printedLanguages.keys.join('|')})'
  r'(?![A-Za-z0-9])',
);

/// `123/281` oppure, sulle carte recenti, `0123`.
final _fraction = RegExp(r'(?<!\d)(\d{1,4})\s*/\s*\d{2,4}(?!\d)');
final _plainNumber = RegExp(r'(?<!\d)(\d{3,4})(?!\d)');
final _legal = RegExp('©|™|wizards|coast', caseSensitive: false);

/// Divide il testo di una foto fra le carte di una griglia e lo interpreta.
///
/// La griglia si adatta al testo trovato: la pagina deve quindi riempire la
/// foto, ma non serve che sia inquadrata al millimetro.
List<CardReading> readCards(
  List<TextBox> lines, {
  required int columns,
  required int rows,
}) {
  if (lines.isEmpty) return const [];
  final left = lines.map((line) => line.left).reduce(min);
  final top = lines.map((line) => line.top).reduce(min);
  final width = lines.map((line) => line.right).reduce(max) - left;
  final height = lines.map((line) => line.bottom).reduce(max) - top;

  int cell(double center, double start, double size, int count) => size <= 0
      ? 0
      : ((center - start) / size * count).floor().clamp(0, count - 1);

  final cells = <int, List<TextBox>>{};
  for (final line in lines) {
    final column = cell((line.left + line.right) / 2, left, width, columns);
    final row = cell((line.top + line.bottom) / 2, top, height, rows);
    cells.putIfAbsent(row * columns + column, () => []).add(line);
  }
  return [
    for (final position in cells.keys.toList()..sort())
      ?_readCard(position, cells[position]!),
  ];
}

CardReading? _readCard(int position, List<TextBox> lines) {
  lines.sort((a, b) => a.top.compareTo(b.top));

  // Il codice sta in fondo: si parte dalle ultime righe.
  String? setCode;
  String? number;
  String? language;
  for (final line in lines.reversed) {
    final match = _setLine.firstMatch(line.text);
    // Un codice di sole cifre e' un numero letto male.
    if (match == null || !match[1]!.contains(RegExp('[A-Z]'))) continue;
    final found = _numberNear(line, lines);
    if (found == null) continue;
    setCode = match[1]!.toLowerCase();
    number = found;
    language = _printedLanguages[match[2]];
    break;
  }

  final titles = [
    for (final line in lines)
      if (!_legal.hasMatch(line.text) && !_setLine.hasMatch(line.text))
        ?_cleanTitle(line.text),
  ].take(2).toList();
  if (setCode == null && titles.isEmpty) return null;
  return CardReading(
    position: position,
    titles: titles,
    setCode: setCode,
    number: number,
    language: language,
  );
}

/// Numero sulla stessa riga del set o su quella appena sopra.
String? _numberNear(TextBox setLine, List<TextBox> lines) {
  final height = setLine.bottom - setLine.top;
  final near = [
    for (final line in lines)
      if ((line.top - setLine.top).abs() < height * 2.5 &&
          (line.left - setLine.left).abs() < height * 12 &&
          !_legal.hasMatch(line.text))
        line,
  ]..sort(
    (a, b) => (a.top - setLine.top).abs().compareTo(
      (b.top - setLine.top).abs(),
    ),
  );
  for (final pattern in [_fraction, _plainNumber]) {
    for (final line in near) {
      // La lettera O accanto a una cifra e' uno zero.
      final text = line.text.replaceAll(RegExp(r'[Oo](?=\d)|(?<=\d)[Oo]'), '0');
      final digits = pattern.firstMatch(text)?[1];
      if (digits != null && int.parse(digits) > 0) return '${int.parse(digits)}';
    }
  }
  return null;
}

/// Toglie il costo di mana, che si legge come lettere e cifre sparse.
String? _cleanTitle(String text) {
  final words = text
      .replaceAll(RegExp(r"[^\p{L}\p{N}' ,\-]", unicode: true), ' ')
      .trim()
      .split(RegExp(r'\s+'));
  while (words.isNotEmpty &&
      (words.last.length == 1 || words.last.contains(RegExp(r'\d')))) {
    words.removeLast();
  }
  final title = words.join(' ');
  final letters = RegExp(r'\p{L}', unicode: true).allMatches(title).length;
  return letters < 3 ? null : title;
}

/// Quanto si assomigliano due nomi, da 0 a 1, ignorando segni e maiuscole.
double similarity(String a, String b) {
  String clean(String text) => text.toLowerCase().replaceAll(
    RegExp(r'[^\p{L}\p{N}]', unicode: true),
    '',
  );
  final first = clean(a);
  final second = clean(b);
  final longest = max(first.length, second.length);
  if (longest == 0) return 0;

  var previous = List.generate(second.length + 1, (i) => i);
  for (var i = 0; i < first.length; i++) {
    final current = [i + 1];
    for (var j = 0; j < second.length; j++) {
      current.add(
        [
          previous[j] + (first[i] == second[j] ? 0 : 1),
          previous[j + 1] + 1,
          current[j] + 1,
        ].reduce(min),
      );
    }
    previous = current;
  }
  return 1 - previous.last / longest;
}
