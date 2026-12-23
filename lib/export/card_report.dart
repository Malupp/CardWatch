import 'dart:typed_data';

import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;

import '../domain/money.dart';

/// Contenuto di un PDF: un elenco di carte oppure una carta sola.
class CardReport {
  const CardReport({
    required this.title,
    required this.summary,
    required this.source,
    required this.rows,
    this.figures = const [],
  });

  final String title;

  /// Righe sotto il titolo, ad esempio numero di carte e valore.
  final List<String> summary;

  /// Provenienza dei prezzi, ripetuta in ogni pagina.
  final String source;
  final List<ReportRow> rows;

  /// Prezzi della scheda di una carta. Se ci sono, la carta e' una sola.
  final List<({String label, int? cents})> figures;
}

class ReportRow {
  const ReportRow({
    required this.name,
    required this.printing,
    required this.detail,
    required this.quantity,
    required this.unitCents,
    this.imageUrl,
  });

  final String name;
  final String printing;
  final String detail;
  final int quantity;

  /// Prezzo di una copia, `null` se manca.
  final int? unitCents;
  final String? imageUrl;
}

/// Font incorporati nel PDF: quelli predefiniti non hanno il simbolo dell'euro.
typedef ReportFonts = ({ByteData regular, ByteData bold, ByteData title});

const _ink = PdfColor.fromInt(0xFF121212);
const _muted = PdfColor.fromInt(0xFF5C5C5C);
const _line = PdfColor.fromInt(0xFFD5D5D5);
const _accent = PdfColor.fromInt(0xFFFFC83D);

/// Crea il PDF in formato A4. [images] contiene le miniature per indirizzo;
/// al posto di quelle mancanti resta un riquadro vuoto.
Future<Uint8List> buildCardReport(
  CardReport report,
  ReportFonts fonts,
  Map<String, Uint8List> images,
) {
  final title = pw.Font.ttf(fonts.title);
  final document = pw.Document(
    title: report.title,
    creator: 'CardWatch',
    theme: pw.ThemeData.withFont(
      base: pw.Font.ttf(fonts.regular),
      bold: pw.Font.ttf(fonts.bold),
    ),
  );
  // Un oggetto per immagine: le carte ripetute non ingrossano il file.
  final pictures = <String, pw.ImageProvider>{};
  for (final MapEntry(:key, :value) in images.entries) {
    try {
      pictures[key] = pw.MemoryImage(value);
    } catch (_) {
      // Un'immagine rovinata non deve impedire di creare il PDF.
    }
  }

  document.addPage(
    pw.MultiPage(
      pageFormat: PdfPageFormat.a4,
      margin: const pw.EdgeInsets.fromLTRB(36, 32, 36, 28),
      // Il limite predefinito e' 20 pagine.
      maxPages: report.rows.length + 20,
      footer: (context) => pw.Padding(
        padding: const pw.EdgeInsets.only(top: 10),
        child: pw.Row(
          children: [
            pw.Expanded(child: _small(report.source)),
            pw.SizedBox(width: 12),
            _small('${context.pageNumber} di ${context.pagesCount}'),
          ],
        ),
      ),
      build: (_) => [
        pw.Container(
          width: 48,
          height: 5,
          color: _accent,
          margin: const pw.EdgeInsets.only(bottom: 8),
        ),
        pw.Text(
          report.title,
          style: pw.TextStyle(font: title, fontSize: 28, color: _ink),
        ),
        for (final line in report.summary)
          pw.Text(
            line,
            style: const pw.TextStyle(fontSize: 12, color: _ink),
          ),
        pw.SizedBox(height: 14),
        if (report.figures.isEmpty)
          for (final row in report.rows) _row(row, pictures[row.imageUrl])
        else
          _single(report, pictures[report.rows.single.imageUrl]),
      ],
    ),
  );
  return document.save();
}

pw.Widget _small(String text) => pw.Text(
  text,
  style: const pw.TextStyle(fontSize: 9, color: _muted),
);

pw.Widget _strong(String text, {double size = 11}) => pw.Text(
  text,
  style: pw.TextStyle(
    fontSize: size,
    fontWeight: pw.FontWeight.bold,
    color: _ink,
  ),
);

pw.Widget _picture(pw.ImageProvider? image, double width) => pw.Container(
  width: width,
  height: width * 88 / 63,
  decoration: pw.BoxDecoration(
    border: image == null ? pw.Border.all(color: _line) : null,
  ),
  child: image == null ? null : pw.Image(image, fit: pw.BoxFit.cover),
);

pw.Widget _row(ReportRow row, pw.ImageProvider? image) => pw.Container(
  padding: const pw.EdgeInsets.symmetric(vertical: 4),
  decoration: const pw.BoxDecoration(
    border: pw.Border(top: pw.BorderSide(color: _line, width: 0.5)),
  ),
  child: pw.Row(
    children: [
      _picture(image, 27),
      pw.SizedBox(width: 10),
      pw.Expanded(
        child: pw.Column(
          crossAxisAlignment: pw.CrossAxisAlignment.start,
          children: [
            _strong(row.name),
            _small(row.printing),
            if (row.detail.isNotEmpty) _small(row.detail),
          ],
        ),
      ),
      pw.SizedBox(width: 10),
      pw.Column(
        crossAxisAlignment: pw.CrossAxisAlignment.end,
        children: switch (row.unitCents) {
          null => [_strong('n.d.'), _small('${row.quantity} x')],
          final unit => [
            _strong(formatCents(unit * row.quantity)),
            _small('${row.quantity} x ${formatCents(unit)}'),
          ],
        },
      ),
    ],
  ),
);

pw.Widget _single(CardReport report, pw.ImageProvider? image) {
  final row = report.rows.single;
  return pw.Row(
    crossAxisAlignment: pw.CrossAxisAlignment.start,
    children: [
      _picture(image, 200),
      pw.SizedBox(width: 24),
      pw.Expanded(
        child: pw.Column(
          crossAxisAlignment: pw.CrossAxisAlignment.start,
          children: [
            _strong(row.printing, size: 14),
            if (row.detail.isNotEmpty) _small(row.detail),
            pw.SizedBox(height: 16),
            for (final (:label, :cents) in report.figures)
              pw.Container(
                padding: const pw.EdgeInsets.symmetric(vertical: 6),
                decoration: const pw.BoxDecoration(
                  border: pw.Border(
                    top: pw.BorderSide(color: _line, width: 0.5),
                  ),
                ),
                child: pw.Row(
                  children: [
                    pw.Expanded(
                      child: pw.Text(
                        label,
                        style: const pw.TextStyle(fontSize: 12, color: _ink),
                      ),
                    ),
                    _strong(
                      cents == null ? 'n.d.' : formatCents(cents),
                      size: 13,
                    ),
                  ],
                ),
              ),
          ],
        ),
      ),
    ],
  );
}
