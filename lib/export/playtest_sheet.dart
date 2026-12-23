import 'dart:math';
import 'dart:typed_data';

import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;

import '../domain/card_rules.dart';
import 'card_report.dart' show ReportFonts;

const _width = 63 * PdfPageFormat.mm;
const _height = 88 * PdfPageFormat.mm;
const _columns = 3;
const _perPage = 9;
const _ink = PdfColor.fromInt(0xFF121212);
const _muted = PdfColor.fromInt(0xFF5C5C5C);

/// Carte di prova in formato reale, nove per foglio A4.
///
/// Solo testo e scritta PLAYTEST ben visibile: niente illustrazioni ne'
/// simboli, cosi' non possono passare per carte vere.
Future<Uint8List> buildPlaytestSheet(List<CardRules> cards, ReportFonts fonts) {
  final document = pw.Document(
    title: 'Carte di prova',
    creator: 'CardWatch',
    theme: pw.ThemeData.withFont(
      base: pw.Font.ttf(fonts.regular),
      bold: pw.Font.ttf(fonts.bold),
    ),
  );
  for (var start = 0; start < cards.length; start += _perPage) {
    final page = cards.sublist(start, min(start + _perPage, cards.length));
    document.addPage(
      pw.Page(
        pageFormat: PdfPageFormat.a4,
        margin: pw.EdgeInsets.zero,
        build: (_) => pw.Column(
          children: [
            pw.SizedBox(height: 12 * PdfPageFormat.mm),
            for (var row = 0; row < page.length; row += _columns)
              pw.Row(
                // Allineate a sinistra anche se la riga non e' piena.
                children: [
                  pw.SizedBox(width: 10.5 * PdfPageFormat.mm),
                  for (final card in page.skip(row).take(_columns)) _card(card),
                ],
              ),
            pw.SizedBox(height: 4 * PdfPageFormat.mm),
            pw.Text(
              'Stampa al 100%, senza adattare alla pagina. Carte di prova per '
              'uso personale, non approvate da Wizards of the Coast.',
              style: const pw.TextStyle(fontSize: 8, color: _muted),
            ),
          ],
        ),
      ),
    );
  }
  return document.save();
}

/// I testi lunghi si rimpiccioliscono per stare nella carta.
double _textSize(int length) => switch (length) {
  < 180 => 9,
  < 300 => 8,
  < 450 => 7,
  < 650 => 6,
  _ => 5,
};

pw.Widget _card(CardRules card) => pw.Container(
  width: _width,
  height: _height,
  padding: const pw.EdgeInsets.all(3.5 * PdfPageFormat.mm),
  // Il bordo e' anche la linea di taglio.
  decoration: pw.BoxDecoration(
    border: pw.Border.all(color: _muted, width: 0.4),
  ),
  child: pw.Column(
    crossAxisAlignment: pw.CrossAxisAlignment.start,
    children: [
      pw.Row(
        crossAxisAlignment: pw.CrossAxisAlignment.start,
        children: [
          pw.Expanded(
            child: pw.Text(
              card.name,
              maxLines: 2,
              style: pw.TextStyle(
                fontSize: 11,
                fontWeight: pw.FontWeight.bold,
                color: _ink,
              ),
            ),
          ),
          pw.SizedBox(width: 4),
          pw.Text(
            card.cost,
            style: const pw.TextStyle(fontSize: 9, color: _ink),
          ),
        ],
      ),
      pw.SizedBox(height: 4),
      pw.Text(
        card.type,
        maxLines: 2,
        style: const pw.TextStyle(fontSize: 8, color: _muted),
      ),
      pw.Divider(color: _muted, thickness: 0.4, height: 8),
      pw.Expanded(
        child: pw.Text(
          card.text,
          overflow: pw.TextOverflow.clip,
          style: pw.TextStyle(fontSize: _textSize(card.text.length), color: _ink),
        ),
      ),
      pw.SizedBox(height: 4),
      pw.Row(
        children: [
          pw.Expanded(
            child: pw.Text(
              'PLAYTEST',
              style: pw.TextStyle(
                fontSize: 10,
                fontWeight: pw.FontWeight.bold,
                letterSpacing: 1.5,
                color: _muted,
              ),
            ),
          ),
          pw.Text(
            card.stats,
            style: pw.TextStyle(
              fontSize: 13,
              fontWeight: pw.FontWeight.bold,
              color: _ink,
            ),
          ),
        ],
      ),
    ],
  ),
);
