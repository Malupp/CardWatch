import 'dart:isolate';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../data/library.dart';
import '../data/market_prices.dart';
import '../data/scryfall_client.dart';
import '../domain/binder.dart';
import '../domain/card_attributes.dart';
import '../domain/card_rules.dart';
import '../domain/money.dart';
import '../domain/owned_card.dart';
import '../domain/printing.dart';
import '../domain/valuation.dart';
import '../domain/wishlist.dart';
import '../export/card_report.dart';
import '../export/playtest_sheet.dart';
import 'binders_page.dart';
import 'widgets/card_image.dart';
import 'widgets/common.dart';
import 'wishlists_page.dart';

/// Oltre questo numero di carte il PDF peserebbe troppo con le miniature.
const _maxRowsWithImages = 1000;

String _source(MarketPrices prices) => switch (prices.guide) {
  null => 'Creato con CardWatch. Prezzi non disponibili.',
  final guide =>
    'Creato con CardWatch. Prezzi: tendenza Cardmarket, listino del '
        '${formatDay(guide.day)}. Non distinguono lingua e condizione.',
};

String _describe(Printing printing) => [
  printing.setName,
  ?printing.collectorNumber,
].join(', ');

ReportRow _ownedRow(
  OwnedCard card,
  MarketPrices prices, {
  String? place,
  bool large = false,
}) => ReportRow(
  name: card.printing.name,
  printing: _describe(card.printing),
  detail: [
    describeAttributes(
      language: card.language,
      condition: card.condition,
      isFoil: card.isFoil,
    ),
    ?place,
  ].where((text) => text.isNotEmpty).join(', '),
  quantity: card.quantity,
  unitCents: prices.ofCard(card)?.main,
  imageUrl: large ? card.printing.imageUrl : card.printing.smallImageUrl,
);

List<String> _valueSummary(Iterable<OwnedCard> cards, MarketPrices prices) {
  final value = valuate(cards, prices.ofCard);
  final copies = cards.fold(0, (sum, card) => sum + card.quantity);
  return [
    '${countLabel(copies, 'carta', 'carte')}, '
        'valore ${formatCents(value.cents)}',
    if (value.missingCopies > 0)
      '${countLabel(value.missingCopies, 'carta', 'carte')} senza prezzo, '
          'fuori dal totale',
  ];
}

/// Tutta la raccolta, in ordine alfabetico.
CardReport collectionReport(Library library, MarketPrices prices) {
  final cards = library.cards.toList()
    ..sort((a, b) => a.printing.name.compareTo(b.printing.name));
  return CardReport(
    title: 'La mia raccolta',
    summary: _valueSummary(cards, prices),
    source: _source(prices),
    rows: [
      for (final card in cards)
        _ownedRow(card, prices, place: library.binder(card.binderId ?? '')?.name),
    ],
  );
}

/// Un raccoglitore, nell'ordine delle tasche.
CardReport binderReport(Binder binder, Library library, MarketPrices prices) {
  final cards = library.cardsIn(binder.id).toList()
    ..sort((a, b) => a.slot!.compareTo(b.slot!));
  return CardReport(
    title: binder.name,
    summary: _valueSummary(cards, prices),
    source: _source(prices),
    rows: [
      for (final card in cards)
        _ownedRow(
          card,
          prices,
          place: 'pagina ${binder.format.pageOf(card.slot!) + 1}',
        ),
    ],
  );
}

CardReport wishlistReport(
  Wishlist wishlist,
  Library library,
  MarketPrices prices,
) {
  final cards = library.wishesIn(wishlist.id).toList();
  final cost = costOf(cards, library, prices);
  return CardReport(
    title: wishlist.name,
    summary: [
      '${countLabel(cost.copies, 'carta', 'carte')}, '
          'costo totale ${formatCents(cost.totalCents)}',
      cost.missingCopies == 0
          ? 'Completa'
          : 'Ne mancano ${cost.missingCopies}, '
                'costo ${formatCents(cost.missingCents)}',
      if (cost.unpricedCopies > 0)
        '${countLabel(cost.unpricedCopies, 'carta', 'carte')} senza prezzo, '
            'fuori dai costi',
    ],
    source: _source(prices),
    rows: [
      for (final card in cards)
        ReportRow(
          name: card.printing.name,
          printing: _describe(card.printing),
          detail: [
            if (card.isFoil) 'foil',
            switch (missingCopies(card, library.ownedOf(card))) {
              0 => "ce l'ho",
              final missing => 'da comprare: $missing',
            },
            if (card.targetCents case final target?)
              'obiettivo ${formatCents(target)}',
          ].join(', '),
          quantity: card.quantity,
          unitCents: prices.of(card.printing, isFoil: card.isFoil)?.main,
          imageUrl: card.printing.smallImageUrl,
        ),
    ],
  );
}

CardReport singleCardReport(
  OwnedCard card,
  Library library,
  MarketPrices prices,
) {
  final price = prices.ofCard(card);
  return CardReport(
    title: card.printing.name,
    summary: [countLabel(card.quantity, 'copia', 'copie')],
    source: _source(prices),
    rows: [
      _ownedRow(
        card,
        prices,
        place: library.binder(card.binderId ?? '')?.name,
        large: true,
      ),
    ],
    figures: [
      (label: 'Tendenza', cents: price?.trend),
      (label: 'Media 30 giorni', cents: price?.average30),
      (label: 'Media generale', cents: price?.average),
      (label: 'Offerta minima', cents: price?.lowest),
      if (card.quantity > 1)
        (
          label: 'Valore di ${card.quantity} copie',
          cents: price?.main == null ? null : price!.main! * card.quantity,
        ),
    ],
  );
}

/// Riceve l'avanzamento. Restituisce `false` se l'utente ha annullato.
typedef _Progress = bool Function(String status, [double? value]);
typedef _PdfTask = Future<Uint8List?> Function(_Progress progress);

Future<ReportFonts> _loadFonts() async => (
  regular: await rootBundle.load('assets/fonts/Barlow-Regular.ttf'),
  bold: await rootBundle.load('assets/fonts/Barlow-SemiBold.ttf'),
  title: await rootBundle.load('assets/fonts/BarlowCondensed-SemiBold.ttf'),
);

/// Crea il PDF di [report] e chiede dove salvarlo.
Future<void> exportPdf(BuildContext context, CardReport report) => _savePdf(
  context,
  title: 'Esporta PDF',
  fileName: report.title,
  task: (progress) => _createReport(report, progress),
);

/// Crea le carte di prova da stampare, una per ogni copia richiesta.
Future<void> exportPlaytest(
  BuildContext context, {
  required String name,
  required List<(Printing, int)> cards,
}) {
  final scryfall = context.read<ScryfallClient>();
  return _savePdf(
    context,
    title: 'Carte di prova',
    fileName: '$name playtest',
    task: (progress) async {
      progress('Scarico i testi delle carte');
      final rules = await scryfall.rulesOf([for (final (card, _) in cards) card]);
      final sheet = [
        for (final (card, copies) in cards)
          for (var i = 0; i < copies; i++) ...?rules[card.id],
      ];
      if (sheet.isEmpty) {
        throw const ScryfallException(
          'Scryfall non ha il testo di queste carte.',
        );
      }
      if (!progress('Compongo le pagine')) return null;
      return _buildSheet(sheet, await _loadFonts());
    },
  );
}

// Fuori dalle classi: le funzioni inviate all'isolate catturano solo i dati.
Future<Uint8List> _buildSheet(List<CardRules> cards, ReportFonts fonts) =>
    Isolate.run(() => buildPlaytestSheet(cards, fonts));

Future<Uint8List> _buildReport(
  CardReport report,
  ReportFonts fonts,
  Map<String, Uint8List> images,
) => Isolate.run(() => buildCardReport(report, fonts, images));

const _parallelDownloads = 8;

Future<Uint8List?> _createReport(CardReport report, _Progress progress) async {
  final urls = report.rows.length > _maxRowsWithImages
      ? const <String>[]
      : {for (final row in report.rows) ?row.imageUrl}.toList();
  final images = <String, Uint8List>{};
  for (var i = 0; i < urls.length; i += _parallelDownloads) {
    if (!progress('Immagini: $i di ${urls.length}', i / urls.length)) {
      return null;
    }
    await Future.wait([
      for (final url in urls.skip(i).take(_parallelDownloads))
        loadCardImage(url).then((bytes) {
          if (bytes != null) images[url] = bytes;
        }),
    ]);
  }
  final status = report.rows.length > _maxRowsWithImages
      ? 'Compongo le pagine. Oltre $_maxRowsWithImages voci il PDF è senza '
            'immagini.'
      : 'Compongo le pagine';
  if (!progress(status)) return null;
  return _buildReport(report, await _loadFonts(), images);
}

Future<void> _savePdf(
  BuildContext context, {
  required String title,
  required String fileName,
  required _PdfTask task,
}) async {
  final bytes = await showDialog<Uint8List>(
    context: context,
    barrierDismissible: false,
    builder: (_) => _ProgressDialog(title: title, task: task),
  );
  if (bytes == null || !context.mounted) return;
  Uri? saved;
  final done = await guard(context, () async {
    saved = await FilePicker.saveFile(
      fileName: '${_fileName(fileName)}.pdf',
      bytes: bytes,
      mimeType: 'application/pdf',
    );
  });
  if (done && saved != null && context.mounted) {
    showMessage(context, 'PDF salvato');
  }
}

/// Solo caratteri accettati da ogni sistema.
String _fileName(String title) {
  final clean = title
      .replaceAll(RegExp(r'[\\/:*?"<>|\x00-\x1F]'), ' ')
      .replaceAll(RegExp(r'\s+'), ' ')
      .trim();
  return clean.isEmpty ? 'CardWatch' : clean;
}

class _ProgressDialog extends StatefulWidget {
  const _ProgressDialog({required this.title, required this.task});

  final String title;
  final _PdfTask task;

  @override
  State<_ProgressDialog> createState() => _ProgressDialogState();
}

class _ProgressDialogState extends State<_ProgressDialog> {
  String _status = 'Preparo il PDF';
  double? _value;
  String? _error;

  @override
  void initState() {
    super.initState();
    _run();
  }

  bool _progress(String status, [double? value]) {
    if (!mounted) return false;
    setState(() {
      _status = status;
      _value = value;
    });
    return true;
  }

  Future<void> _run() async {
    // Dopo il primo frame, perche' il lavoro aggiorna subito lo stato.
    await Future<void>.delayed(Duration.zero);
    try {
      final bytes = await widget.task(_progress);
      if (mounted) Navigator.pop(context, bytes);
    } catch (error) {
      debugPrint('PDF non creato: $error');
      if (!mounted) return;
      setState(
        () => _error = error is ScryfallException
            ? error.message
            : 'Non sono riuscito a creare il PDF. Riprova.',
      );
    }
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: Text(widget.title),
    content: _error != null
        ? Text(_error!)
        : Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              LinearProgressIndicator(value: _value),
              const SizedBox(height: 14),
              Text(_status),
            ],
          ),
    actions: [
      TextButton(
        onPressed: () => Navigator.pop(context),
        child: Text(_error == null ? 'Annulla' : 'Chiudi'),
      ),
    ],
  );
}

/// Apre l'esportazione leggendo i dati al momento del tocco.
Future<void> exportWith(
  BuildContext context,
  CardReport Function(Library library, MarketPrices prices) report,
) => exportPdf(
  context,
  report(context.read<Library>(), context.read<MarketPrices>()),
);
