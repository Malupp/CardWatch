import 'dart:isolate';
import 'dart:math';

import '../domain/card_reading.dart';
import '../domain/printing.dart';
import '../domain/thumbnail.dart';
import 'card_camera.dart';
import 'scryfall_client.dart';

/// Da cosa si e' capito quale versione della carta e'.
enum MatchedBy { code, image, name }

/// Carta letta in una foto e abbinata, se possibile, a una stampa.
class IdentifiedCard {
  const IdentifiedCard({
    required this.position,
    required this.text,
    this.printing,
    this.language,
    this.isFoil = false,
    this.matchedBy = MatchedBy.name,
    this.lines = const [],
  });

  final int position;

  /// Nome letto, per cercarla a mano se l'abbinamento manca.
  final String text;
  final Printing? printing;
  final String? language;
  final bool isFoil;

  /// Con [MatchedBy.name] la versione e' solo un'ipotesi.
  final MatchedBy matchedBy;

  /// Tutto il testo letto, per capire gli abbinamenti sbagliati.
  final List<String> lines;

  /// Versione scelta dall'utente.
  IdentifiedCard withPrinting(Printing chosen) => IdentifiedCard(
    position: position,
    text: text,
    printing: chosen,
    language: language,
    matchedBy: MatchedBy.code,
    lines: lines,
  );
}

/// Sotto questa somiglianza un nome letto e' un'altra carta.
const _minSimilarity = 0.7;

/// Le terre base hanno centinaia di versioni: oltre queste non si confronta.
const _maxVersions = 80;
const _parallelDownloads = 8;

typedef ThumbnailOf = Future<Thumbnail?> Function(Printing printing);

/// Abbina le carte di una foto alle stampe.
///
/// Set e numero bastano da soli. Se non si leggono, neanche ingranditi, si
/// parte dal nome e si sceglie la versione con cio' che resta del testo e poi
/// confrontando le immagini.
Future<List<IdentifiedCard>> identifyCards(
  List<CardReading> readings, {
  required CardPhoto photo,
  required ScryfallClient scryfall,
  required ThumbnailOf thumbnailOf,
}) async {
  final cards = <(CardReading, PrintedCode?, List<String>)>[];
  for (final reading in readings) {
    var code = reading.code;
    var lines = reading.lines;
    if (reading.frame case final frame? when code == null) {
      final footer = await photo.readFooter(frame);
      code = readCode(footer);
      lines = [...lines, for (final line in footer) line.text];
    }
    cards.add((reading, code, lines));
  }

  final byCode = await scryfall.lookup([
    for (final (_, code, _) in cards)
      if (code != null)
        Printing(
          id: '',
          gameId: GameIds.magic,
          name: '',
          setName: '',
          setCode: code.set,
          collectorNumber: code.number,
        ),
  ]);

  final identified = <IdentifiedCard>[];
  for (final (reading, code, lines) in cards) {
    IdentifiedCard result(
      SearchResult? found, {
      String? language,
      MatchedBy matchedBy = MatchedBy.name,
    }) => IdentifiedCard(
      position: reading.position,
      text: reading.titles.firstOrNull ?? '',
      printing: found?.printing,
      language: code?.language ?? language,
      isFoil: found?.isFoilOnly ?? false,
      matchedBy: matchedBy,
      lines: lines,
    );

    final exact = code == null
        ? null
        : byCode['scryfall:${code.set}/${code.number}'];
    if (exact != null && _agrees(reading, code!, exact)) {
      identified.add(result(exact, matchedBy: MatchedBy.code));
      continue;
    }
    final (named, language) = await _byName(reading.titles, scryfall);
    if (named == null) {
      identified.add(result(null));
      continue;
    }
    final (version, matchedBy) = await _chooseVersion(
      named,
      lines,
      reading.frame,
      photo,
      scryfall,
      thumbnailOf,
    );
    identified.add(result(version, language: language, matchedBy: matchedBy));
  }
  return identified;
}

/// Una cifra letta male porta a un'altra carta: sulle carte inglesi il nome
/// lo rivela. Nelle altre lingue non c'e' un nome con cui confrontare.
bool _agrees(CardReading reading, PrintedCode code, SearchResult result) =>
    code.language != 'en' ||
    reading.titles.isEmpty ||
    reading.titles.any((title) => _resembles(title, result.printing.name));

bool _resembles(String title, String name) =>
    similarity(title, name.split(' // ').first) >= _minSimilarity;

Future<(SearchResult?, String?)> _byName(
  List<String> titles,
  ScryfallClient scryfall,
) async {
  for (final title in titles) {
    final english = await scryfall.named(title);
    if (english != null && _resembles(title, english.printing.name)) {
      return (english, 'en');
    }
    for (final card in await scryfall.suggestItalian(title)) {
      if (_resembles(title, card.localizedName ?? '')) return (card, 'it');
    }
  }
  return (null, null);
}

Future<(SearchResult, MatchedBy)> _chooseVersion(
  SearchResult named,
  List<String> lines,
  CardFrame? frame,
  CardPhoto photo,
  ScryfallClient scryfall,
  ThumbnailOf thumbnailOf,
) async {
  final versions = (await scryfall.printsOf(named.printing.name)).results;
  if (versions.isEmpty) return (named, MatchedBy.name);
  if (versions.length == 1) return (versions.single, MatchedBy.code);

  int evidence(SearchResult version) => printEvidence(
    lines,
    set: version.printing.setCode!,
    number: version.printing.collectorNumber!,
    artist: version.artist,
  );
  final scores = versions.map(evidence).toList();
  final highest = scores.reduce(max);
  final likely = [
    for (final (index, version) in versions.indexed)
      if (scores[index] == highest) version,
  ];
  // Serve almeno il numero o il set: l'artista da solo non distingue.
  if (likely.length == 1 && highest >= 3) return (likely.single, MatchedBy.code);
  if (frame == null || likely.length > _maxVersions) {
    return (likely.first, MatchedBy.name);
  }

  final compared = <(SearchResult, Thumbnail)>[];
  for (var i = 0; i < likely.length; i += _parallelDownloads) {
    final group = likely.skip(i).take(_parallelDownloads).toList();
    final images = await Future.wait([
      for (final version in group) thumbnailOf(version.printing),
    ]);
    for (final (index, image) in images.indexed) {
      if (image != null) compared.add((group[index], image));
    }
  }
  if (compared.isEmpty) return (likely.first, MatchedBy.name);
  final similarities = await _compare(await photo.thumbnail(frame), [
    for (final (_, image) in compared) image,
  ]);
  final best = similarities.indexOf(similarities.reduce(max));
  final second = [
    for (final (index, value) in similarities.indexed)
      if (index != best) value,
  ].fold(-1.0, max);
  // Le ristampe con la stessa illustrazione restano indistinguibili.
  final isClear =
      similarities[best] >= 0.45 && similarities[best] - second >= 0.04;
  return (compared[best].$1, isClear ? MatchedBy.image : MatchedBy.name);
}

// Funzione a parte: l'isolate riceve solo le miniature.
Future<List<double>> _compare(Thumbnail photo, List<Thumbnail> cards) =>
    Isolate.run(
      () => [for (final card in cards) thumbnailSimilarity(photo, card)],
    );
