import 'dart:math';

/// Riga di testo riconosciuta in una foto, con la sua posizione.
typedef TextBox = ({
  String text,
  double left,
  double top,
  double right,
  double bottom,
});

/// Posizione stimata di una carta nella foto.
typedef CardFrame = ({double left, double top, double width, double height});

/// Set e numero di una stampa, con la lingua se riconosciuta.
typedef PrintedCode = ({String set, String number, String? language});

/// Quello che si e' riusciti a leggere su una carta.
class CardReading {
  const CardReading({
    required this.position,
    this.titles = const [],
    this.code,
    this.frame,
    this.lines = const [],
  });

  /// Tasca della pagina fotografata, da sinistra a destra e dall'alto.
  final int position;

  /// Possibili nomi, dal piu' probabile.
  final List<String> titles;

  /// Stampato in basso dal 2014, `null` se non si legge.
  final PrintedCode? code;

  /// `null` se non si e' trovato il nome, da cui viene stimata.
  final CardFrame? frame;

  /// Tutto il testo della carta.
  final List<String> lines;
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
  for (final cell in cells.values) {
    cell.sort((a, b) => a.top.compareTo(b.top));
  }
  final titles = {
    for (final MapEntry(:key, :value) in cells.entries) key: _titles(value),
  };
  final anchors = {
    for (final MapEntry(:key, :value) in titles.entries)
      if (value.isNotEmpty) key: value.first.$2,
  };
  final cardWidth =
      _cardWidth(anchors, columns) ??
      max(
        width / columns / 0.88,
        height / rows / 0.9 * _aspectRatio,
      );

  final readings = <CardReading>[];
  for (final position in cells.keys.toList()..sort()) {
    final code = readCode(cells[position]!);
    if (code == null && titles[position]!.isEmpty) continue;
    final anchor = anchors[position];
    readings.add(
      CardReading(
        position: position,
        titles: [for (final (title, _) in titles[position]!) title],
        code: code,
        frame: anchor == null ? null : _frameFrom(anchor, cardWidth),
        lines: [for (final line in cells[position]!) line.text],
      ),
    );
  }
  return readings;
}

const _aspectRatio = 63 / 88;

/// Larghezza di una carta dalla distanza fra i nomi di tasche diverse.
double? _cardWidth(Map<int, TextBox> anchors, int columns) {
  final widths = <double>[];
  for (final MapEntry(key: a, value: first) in anchors.entries) {
    for (final MapEntry(key: b, value: second) in anchors.entries) {
      if (b <= a) continue;
      final columnGap = b % columns - a % columns;
      final rowGap = b ~/ columns - a ~/ columns;
      if (rowGap == 0) {
        widths.add((second.left - first.left) / columnGap);
      } else if (columnGap == 0) {
        widths.add((second.top - first.top) / rowGap * _aspectRatio);
      }
    }
  }
  if (widths.isEmpty) return null;
  widths.sort();
  // Fra una tasca e l'altra c'e' un po' di spazio.
  return widths[widths.length ~/ 2] * 0.95;
}

/// Il nome e' sempre nello stesso punto: a 4 mm dal lato e 6 dall'alto.
CardFrame _frameFrom(TextBox title, double width) {
  final height = width / _aspectRatio;
  return (
    left: title.left - width * 4 / 63,
    top: (title.top + title.bottom) / 2 - height * 6 / 88,
    width: width,
    height: height,
  );
}

/// Cerca set e numero fra le righe di una carta.
PrintedCode? readCode(List<TextBox> lines) {
  // Il codice sta in fondo: si parte dalle ultime righe.
  for (final line in lines.toList()..sort((a, b) => b.top.compareTo(a.top))) {
    final match = _setLine.firstMatch(line.text);
    // Un codice di sole cifre e' un numero letto male.
    if (match == null || !match[1]!.contains(RegExp('[A-Z]'))) continue;
    final found = _numberNear(line, lines);
    if (found == null) continue;
    return (
      set: match[1]!.toLowerCase(),
      number: found,
      language: _printedLanguages[match[2]],
    );
  }
  return null;
}

/// Primi due possibili nomi, con la riga da cui vengono.
List<(String, TextBox)> _titles(List<TextBox> lines) => [
  for (final line in lines)
    if (!_legal.hasMatch(line.text) && !_setLine.hasMatch(line.text))
      if (_cleanTitle(line.text) case final title?) (title, line),
].take(2).toList();

/// Quanto il testo letto conferma una stampa: 0 se non dice nulla.
///
/// Serve a scegliere fra le versioni di una carta gia' nota, quindi tollera le
/// lettere e cifre che si confondono piu' spesso.
int printEvidence(
  List<String> lines, {
  required String set,
  required String number,
  String? artist,
}) {
  final useful = lines.where((line) => !_legal.hasMatch(line)).toList();
  final digits = RegExp(r'\d+').firstMatch(number)?[0];
  final hasNumber =
      digits != null &&
      useful.any((line) {
        final text = _zeros(line);
        return [
          ..._fraction.allMatches(text),
          ..._plainNumber.allMatches(text),
        ].any((match) => int.parse(match[1]!) == int.parse(digits));
      });
  final wanted = _confusable(set);
  final hasSet = useful.any(
    (line) => RegExp('[A-Z0-9]{3,5}')
        .allMatches(line)
        .any((match) => _confusable(match[0]!) == wanted),
  );
  final hasArtist =
      artist != null &&
      useful.any((line) {
        final clean = line.replaceFirst(
          RegExp(r'^\W*(?:[Ii]llus\.?|[A-Z0-9]{3,5}\W+[A-Z]{2})\W+'),
          '',
        );
        return similarity(clean, artist) >= 0.75;
      });
  return (hasNumber ? 3 : 0) + (hasSet ? 3 : 0) + (hasArtist ? 1 : 0);
}

String _confusable(String text) {
  const pairs = {
    'O': '0',
    'Q': '0',
    'I': '1',
    'L': '1',
    'Z': '2',
    'S': '5',
    'G': '6',
    'B': '8',
  };
  return [
    for (final letter in text.toUpperCase().split('')) pairs[letter] ?? letter,
  ].join();
}

/// La lettera O accanto a una cifra e' uno zero.
String _zeros(String text) =>
    text.replaceAll(RegExp(r'[Oo](?=\d)|(?<=\d)[Oo]'), '0');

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
      final digits = pattern.firstMatch(_zeros(line.text))?[1];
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
