import '../domain/card_reading.dart';
import '../domain/printing.dart';
import 'scryfall_client.dart';

/// Carta letta in una foto e abbinata, se possibile, a una stampa.
class IdentifiedCard {
  const IdentifiedCard({
    required this.position,
    required this.text,
    this.printing,
    this.language,
    this.isFoil = false,
    this.isExact = false,
  });

  final int position;

  /// Testo letto, per cercarla a mano se l'abbinamento manca.
  final String text;
  final Printing? printing;
  final String? language;
  final bool isFoil;

  /// Riconosciuta da set e numero. Altrimenti la versione va controllata.
  final bool isExact;

  IdentifiedCard withPrinting(Printing chosen) => IdentifiedCard(
    position: position,
    text: text,
    printing: chosen,
    language: language,
    isExact: true,
  );
}

/// Sotto questa somiglianza un nome letto e' un'altra carta.
const _minSimilarity = 0.7;

/// Abbina le letture alle stampe: prima con set e numero, poi con il nome.
Future<List<IdentifiedCard>> identifyCards(
  List<CardReading> readings,
  ScryfallClient scryfall,
) async {
  final byCode = await scryfall.lookup([
    for (final reading in readings)
      if (reading.setCode != null)
        Printing(
          id: '',
          gameId: GameIds.magic,
          name: '',
          setName: '',
          setCode: reading.setCode,
          collectorNumber: reading.number,
        ),
  ]);

  final cards = <IdentifiedCard>[];
  for (final reading in readings) {
    final text = reading.titles.firstOrNull ?? '';
    final exact = byCode['scryfall:${reading.setCode}/${reading.number}'];
    if (exact != null && _agrees(reading, exact)) {
      cards.add(
        IdentifiedCard(
          position: reading.position,
          text: text,
          printing: exact.printing,
          language: reading.language,
          isFoil: exact.isFoilOnly,
          isExact: true,
        ),
      );
      continue;
    }
    final (result, language) = await _byName(reading.titles, scryfall);
    cards.add(
      IdentifiedCard(
        position: reading.position,
        text: text,
        printing: result?.printing,
        language: reading.language ?? language,
        isFoil: result?.isFoilOnly ?? false,
      ),
    );
  }
  return cards;
}

/// Una cifra letta male porta a un'altra carta: sulle carte inglesi il nome
/// lo rivela. Nelle altre lingue non c'e' un nome con cui confrontare.
bool _agrees(CardReading reading, SearchResult result) =>
    reading.language != 'en' ||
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
