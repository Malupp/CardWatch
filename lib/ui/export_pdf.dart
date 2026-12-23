import 'dart:isolate';
import 'dart:math';
import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../app/theme.dart';
import '../data/library.dart';
import '../data/market_prices.dart';
import '../domain/binder.dart';
import '../domain/card_attributes.dart';
import '../domain/money.dart';
import '../domain/owned_card.dart';
import '../domain/printing.dart';
import '../domain/valuation.dart';
import '../domain/wishlist.dart';
import '../export/card_report.dart';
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

/// Crea il PDF e chiede dove salvarlo.
Future<void> exportPdf(BuildContext context, CardReport report) async {
  final bytes = await showDialog<Uint8List>(
    context: context,
    barrierDismissible: false,
    builder: (_) => _ProgressDialog(report),
  );
  if (bytes == null || !context.mounted) return;
  Uri? saved;
  final done = await guard(context, () async {
    saved = await FilePicker.saveFile(
      fileName: '${_fileName(report.title)}.pdf',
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

/// Scarica le miniature e compone il PDF, mostrando a che punto e'.
class _ProgressDialog extends StatefulWidget {
  const _ProgressDialog(this.report);

  final CardReport report;

  @override
  State<_ProgressDialog> createState() => _ProgressDialogState();
}

class _ProgressDialogState extends State<_ProgressDialog> {
  static const _parallelDownloads = 8;

  late final List<String> _urls = widget.report.rows.length > _maxRowsWithImages
      ? const []
      : {for (final row in widget.report.rows) ?row.imageUrl}.toList();
  int _loaded = 0;
  bool _failed = false;

  @override
  void initState() {
    super.initState();
    _create();
  }

  Future<void> _create() async {
    try {
      final images = <String, Uint8List>{};
      for (var i = 0; i < _urls.length; i += _parallelDownloads) {
        final group = _urls.sublist(i, min(i + _parallelDownloads, _urls.length));
        await Future.wait([
          for (final url in group)
            loadCardImage(url).then((bytes) {
              if (bytes != null) images[url] = bytes;
            }),
        ]);
        // Annullato.
        if (!mounted) return;
        setState(() => _loaded = i + group.length);
      }
      final fonts = (
        regular: await rootBundle.load('assets/fonts/Barlow-Regular.ttf'),
        bold: await rootBundle.load('assets/fonts/Barlow-SemiBold.ttf'),
        title: await rootBundle.load(
          'assets/fonts/BarlowCondensed-SemiBold.ttf',
        ),
      );
      final bytes = await _build(widget.report, fonts, images);
      if (mounted) Navigator.pop(context, bytes);
    } catch (error) {
      debugPrint('PDF non creato: $error');
      if (mounted) setState(() => _failed = true);
    }
  }

  // Statico: la funzione inviata all'isolate non deve catturare `this`.
  static Future<Uint8List> _build(
    CardReport report,
    ReportFonts fonts,
    Map<String, Uint8List> images,
  ) => Isolate.run(() => buildCardReport(report, fonts, images));

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: const Text('Esporta PDF'),
    content: _failed
        ? const Text('Non sono riuscito a creare il PDF. Riprova.')
        : Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              LinearProgressIndicator(
                value: _loaded == _urls.length ? null : _loaded / _urls.length,
              ),
              const SizedBox(height: 14),
              Text(
                _loaded == _urls.length
                    ? 'Compongo le pagine'
                    : 'Immagini: $_loaded di ${_urls.length}',
              ),
              if (widget.report.rows.length > _maxRowsWithImages)
                const Text(
                  'Oltre $_maxRowsWithImages voci il PDF è senza immagini.',
                  style: AppText.small,
                ),
            ],
          ),
    actions: [
      TextButton(
        onPressed: () => Navigator.pop(context),
        child: Text(_failed ? 'Chiudi' : 'Annulla'),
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
