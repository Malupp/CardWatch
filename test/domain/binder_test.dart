import 'package:card_watch/domain/binder.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('i formati hanno 9, 12 e 16 tasche', () {
    expect(
      {for (final f in BinderFormat.values) f.label: f.slotsPerPage},
      {'3x3': 9, '4x3': 12, '4x4': 16},
    );
  });

  test('la stessa tasca cade su pagine diverse in base al formato', () {
    expect(BinderFormat.grid3x3.pageOf(8), 0);
    expect(BinderFormat.grid3x3.pageOf(9), 1);
    expect(BinderFormat.grid4x3.pageOf(9), 0);
    expect(BinderFormat.grid4x4.pageOf(16), 1);
  });
}
