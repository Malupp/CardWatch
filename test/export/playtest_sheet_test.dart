import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:card_watch/domain/card_rules.dart';
import 'package:card_watch/export/playtest_sheet.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  ByteData font(String name) => ByteData.sublistView(
    File('assets/fonts/$name.ttf').readAsBytesSync(),
  );

  test('impagina nove carte per foglio, anche con testi lunghi', () async {
    final bytes = await buildPlaytestSheet(
      [
        for (var i = 1; i <= 10; i++)
          CardRules(
            name: 'Carta di prova $i',
            cost: '{2}{R}',
            type: 'Creature - Dragon',
            text: List.filled(i * i, 'Pesca una carta.').join(' '),
            stats: '4/4',
          ),
      ],
      (
        regular: font('Barlow-Regular'),
        bold: font('Barlow-SemiBold'),
        title: font('BarlowCondensed-SemiBold'),
      ),
    );
    File('build/screenshots/playtest.pdf')
      ..createSync(recursive: true)
      ..writeAsBytesSync(bytes);
    final pages = RegExp(r'/Type\s*/Page(?!s)').allMatches(latin1.decode(bytes));
    expect(pages, hasLength(2));
  });
}
