import 'package:card_watch/domain/card_reading.dart';
import 'package:flutter_test/flutter_test.dart';

TextBox line(String text, double left, double top, {double width = 200}) =>
    (text: text, left: left, top: top, right: left + width, bottom: top + 20);

/// Righe tipiche di una carta, con l'angolo in alto a sinistra indicato.
List<TextBox> card(double x, double y, String title, List<String> footer) => [
  line(title, x, y),
  line('Creatura - Drago', x, y + 200),
  line('Volare. Quando entra pesca 2 carte.', x, y + 240),
  line('4/4', x + 160, y + 330, width: 40),
  for (final (i, text) in footer.indexed)
    line(text, x, y + 350 + i * 22, width: 120),
  line('© 2024 Wizards of the Coast', x + 100, y + 372, width: 100),
];

void main() {
  CardReading single(List<TextBox> lines) =>
      readCards(lines, columns: 1, rows: 1).single;

  test('legge set, numero e lingua dei formati stampati dal 2014', () {
    for (final (footer, code, number, language) in [
      (['0123/0281 R', 'FDN • EN Mario Rossi'], 'fdn', '123', 'en'),
      (['123/281 U', 'M15 • IT Mario Rossi'], 'm15', '123', 'it'),
      (['R 0007', 'BLB * EN'], 'blb', '7', 'en'),
      (['OO45/O281 C', 'DSK-DE'], 'dsk', '45', 'de'),
    ]) {
      final reading = single(card(0, 0, 'Drago di brace 3 R', footer));
      expect(reading.code!.set, code);
      expect(reading.code!.number, number);
      expect(reading.code!.language, language);
      expect(reading.titles.first, 'Drago di brace');
    }
  });

  test('senza codice resta il nome', () {
    final reading = single(
      card(0, 0, "Jace's Ingenuity", ['Illus. Mario Rossi']),
    );
    expect(reading.code, isNull);
    expect(reading.titles.first, "Jace's Ingenuity");
  });

  test('assegna le carte di una pagina alle tasche', () {
    final lines = [
      for (var row = 0; row < 3; row++)
        for (var column = 0; column < 3; column++)
          // La tasca centrale e' vuota.
          if (row != 1 || column != 1)
            ...card(column * 230 + 40, row * 420 + 60, 'Carta $row$column nome', [
              '010${row * 3 + column + 1}/0281 C',
              'FDN • EN',
            ]),
    ]..shuffle();
    final readings = readCards(lines, columns: 3, rows: 3);
    expect([for (final r in readings) r.position], [0, 1, 2, 3, 5, 6, 7, 8]);
    // La distanza fra le tasche da' la misura delle carte.
    final frame = readings.first.frame!;
    expect(frame.width, closeTo(225, 25));
    expect(frame.left, closeTo(26, 6));
    expect([for (final r in readings) r.code!.number], [
      '101', '102', '103', '104', '106', '107', '108', '109',
    ]);
  });

  test('il testo parziale distingue le versioni di una carta', () {
    int evidence(List<String> lines) => printEvidence(
      lines,
      set: 'sos',
      number: '45',
      artist: 'Mario Rossi',
    );
    expect(evidence(['0045/0281 R']), 3);
    // Lettere che si confondono con le cifre.
    expect(evidence(['5O5 EN Mario Rossi']), 4);
    expect(evidence(['OO45', 'SOS']), 6);
    expect(evidence(['Illus. Mario Rosi']), 1);
    expect(evidence(['0046/0281 R', 'BLB EN']), 0);
    expect(evidence(['© 0045 Wizards of the Coast SOS']), 0);
  });

  test('una foto senza testo utile non produce carte', () {
    expect(readCards(const [], columns: 3, rows: 3), isEmpty);
    expect(readCards([line('12', 0, 0)], columns: 1, rows: 1), isEmpty);
  });

  test('la somiglianza tollera gli errori di lettura', () {
    expect(similarity('Lightning Bolt', 'lightning bolt'), 1);
    expect(similarity('Lightnlng Bo1t', 'Lightning Bolt'), greaterThan(0.8));
    expect(similarity('Fulmine', 'Lightning Bolt'), lessThan(0.4));
    expect(similarity('', ''), 0);
  });
}
