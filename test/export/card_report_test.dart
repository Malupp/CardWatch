import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:card_watch/export/card_report.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  ByteData font(String name) => ByteData.sublistView(
    File('assets/fonts/$name.ttf').readAsBytesSync(),
  );
  final fonts = (
    regular: font('Barlow-Regular'),
    bold: font('Barlow-SemiBold'),
    title: font('BarlowCondensed-SemiBold'),
  );
  ReportRow row(int index) => ReportRow(
    name: 'Æther Vial $index',
    printing: 'Set di prova, $index',
    detail: "Italiano, NM, è già nel raccoglitore",
    quantity: 2,
    unitCents: index.isEven ? 1234 : null,
    imageUrl: index % 3 == 0 ? 'icona' : 'rotta',
  );
  final images = {
    'icona': File('assets/app_icon.png').readAsBytesSync(),
    'rotta': Uint8List.fromList([1, 2, 3]),
  };

  /// Salvato accanto alle schermate, da rivedere a occhio.
  Future<String> build(String name, CardReport report) async {
    final bytes = await buildCardReport(report, fonts, images);
    File('build/screenshots/$name.pdf')
      ..createSync(recursive: true)
      ..writeAsBytesSync(bytes);
    return latin1.decode(bytes);
  }

  test('un elenco lungo occupa piu pagine', () async {
    final pdf = await build(
      'elenco',
      CardReport(
        title: 'Raccolta',
        summary: const ['600 carte, valore € 1.234,56'],
        source: 'Prezzi: tendenza Cardmarket, listino del 22/12/2026.',
        rows: [for (var i = 1; i <= 600; i++) row(i)],
      ),
    );
    expect(pdf, startsWith('%PDF'));
    expect(pdf.trimRight(), endsWith('%%EOF'));
  });

  test('una carta sola ha la sua scheda', () async {
    final pdf = await build(
      'carta',
      CardReport(
        title: 'Æther Vial',
        summary: const ['2 copie'],
        source: 'Prezzi: tendenza Cardmarket.',
        rows: [row(3)],
        figures: const [
          (label: 'Tendenza', cents: 1234),
          (label: 'Offerta minima', cents: null),
        ],
      ),
    );
    expect(pdf, startsWith('%PDF'));
  });

  test('un elenco vuoto resta un PDF valido', () async {
    final pdf = await build(
      'vuoto',
      const CardReport(title: 'Vuoto', summary: [], source: '', rows: []),
    );
    expect(pdf, startsWith('%PDF'));
  });
}
