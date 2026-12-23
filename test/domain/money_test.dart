import 'package:card_watch/domain/money.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  const cases = {
    '4,20 €': 420,
    '€ 4.20': 420,
    '1.234,56 €': 123456,
    '1,234.56 EUR': 123456,
    '1.234 €': 123400,
    '12': 1200,
    '0,5': 50,
    ',99': 99,
    '': null,
    'N/A': null,
  };

  cases.forEach((text, expected) {
    test('parseCents("$text") = $expected', () {
      expect(parseCents(text), expected);
    });
  });

  test('formatta con i punti delle migliaia', () {
    expect(formatCents(5), '€ 0,05');
    expect(formatCents(99999), '€ 999,99');
    expect(formatCents(100000), '€ 1.000,00');
    expect(formatCents(123456789), '€ 1.234.567,89');
  });
}
