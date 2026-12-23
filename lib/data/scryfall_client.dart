import 'dart:async';
import 'dart:convert';

import 'package:http/http.dart' as http;

import '../domain/money.dart';
import '../domain/printing.dart';

/// Errore con un messaggio adatto all'utente.
class ScryfallException implements Exception {
  const ScryfallException(this.message);

  final String message;

  @override
  String toString() => message;
}

class SearchResult {
  const SearchResult({
    required this.printing,
    this.localizedName,
    this.priceCents,
    this.hasPlaceholderImage = false,
    this.isFoilOnly = false,
  });

  factory SearchResult.fromJson(Map<String, dynamic> json) {
    final faces = json['card_faces'] as List?;
    final images =
        json['image_uris'] ?? (faces?.firstOrNull as Map?)?['image_uris'];
    final prices = json['prices'] as Map?;
    final price = prices?['eur'] as String?;
    final set = json['set'] as String;
    final number = json['collector_number'] as String;
    return SearchResult(
      printing: Printing(
        // Set e numero identificano la stampa in ogni lingua, a differenza
        // dell'id di Scryfall che cambia per ciascuna traduzione.
        id: 'scryfall:$set/$number',
        gameId: GameIds.magic,
        name: json['name'] as String,
        setName: json['set_name'] as String,
        setCode: set,
        collectorNumber: number,
        imageUrl: (images as Map?)?['normal'] as String?,
        cardmarketId: json['cardmarket_id'] as int?,
      ),
      localizedName: json['printed_name'] as String?,
      hasPlaceholderImage: const {
        'missing',
        'placeholder',
      }.contains(json['image_status']),
      isFoilOnly: switch (json['finishes']) {
        final List finishes when finishes.isNotEmpty =>
          !finishes.contains('nonfoil'),
        _ => false,
      },
      priceCents: price == null ? null : parseCents(price),
    );
  }

  final Printing printing;

  /// Nome stampato sulla carta, se la ricerca ha usato un'altra lingua.
  final String? localizedName;

  /// Prezzo di mercato non foil, se disponibile.
  final int? priceCents;

  /// Scryfall non ha la scansione in questa lingua.
  final bool hasPlaceholderImage;

  /// Stampa che esiste solo in versione foil.
  final bool isFoilOnly;

  /// Completa una stampa tradotta con prezzo e immagine di quella principale.
  SearchResult completedWith(SearchResult main) => SearchResult(
    printing: hasPlaceholderImage
        ? main.printing
        : printing.withCardmarketId(
            main.printing.cardmarketId ?? printing.cardmarketId,
          ),
    localizedName: localizedName,
    priceCents: priceCents ?? main.priceCents,
    isFoilOnly: isFoilOnly,
  );
}

class CardSet {
  const CardSet({
    required this.code,
    required this.name,
    required this.cardCount,
    this.releasedAt,
  });

  final String code;
  final String name;
  final int cardCount;

  /// `yyyy-MM-dd`.
  final String? releasedAt;
}

class SearchPageData {
  const SearchPageData(this.results, {this.next});

  final List<SearchResult> results;
  final Uri? next;
}

/// Ricerca delle carte Magic. Le richieste sono distanziate fra loro.
class ScryfallClient {
  ScryfallClient({
    http.Client? client,
    this.minInterval = const Duration(milliseconds: 100),
  }) : _client = client ?? http.Client();

  final http.Client _client;
  final Duration minInterval;
  Future<void> _turn = Future.value();

  /// Risposte recenti: tornare su una carta gia' vista e' immediato.
  final _cache = <Uri, (DateTime, Map<String, dynamic>)>{};
  static const _cacheSize = 60;

  static const _headers = {
    'User-Agent': 'CardWatch/2.0',
    'Accept': 'application/json',
  };

  /// Nomi inglesi che contengono [text], al massimo venti.
  Future<List<String>> suggest(String text) async {
    final json = await _json(
      Uri.https('api.scryfall.com', '/cards/autocomplete', {'q': text}),
    );
    return [...?(json?['data'] as List?)?.cast<String>()];
  }

  /// Carte con nome italiano che contiene [text], una sola volta ciascuna.
  Future<List<SearchResult>> suggestItalian(String text) async =>
      (await searchExact('($text) lang:it', unique: 'cards')).results;

  /// Tutte le stampe della carta [name], dalla piu' recente.
  Future<SearchPageData> printsOf(String name, {bool italian = false}) async {
    final language = italian ? ' lang:it' : '';
    final clean = name.replaceAll('"', '');
    final exact = await searchExact('!"$clean"$language', order: 'released');
    if (exact.results.isNotEmpty) return exact;
    // Nomi storpiati nei vecchi dati, o carte a due facce.
    return searchExact(
      '"${clean.split(' // ').first}"$language',
      order: 'released',
    );
  }

  /// Tutti i set stampati su carta, dal piu' recente.
  Future<List<CardSet>> sets() async {
    final json = await _json(Uri.https('api.scryfall.com', '/sets'));
    return [
      for (final set in (json?['data'] as List? ?? const []).cast<Map>())
        if (set['digital'] != true && (set['card_count'] as int? ?? 0) > 0)
          CardSet(
            code: set['code'] as String,
            name: set['name'] as String,
            cardCount: set['card_count'] as int,
            releasedAt: set['released_at'] as String?,
          ),
    ];
  }

  /// Tutte le stampe di un set, in ordine di numero.
  Future<List<SearchResult>> printingsInSet(String code) async {
    var page = await searchExact('set:$code', order: 'set');
    final results = [...page.results];
    var next = page.next;
    while (next != null) {
      page = await loadMore(next);
      results.addAll(page.results);
      next = page.next;
    }
    return results;
  }

  /// Cerca per nome, prima in inglese e poi fra le carte stampate in italiano.
  Future<SearchPageData> search(String text) async {
    final english = await searchExact('($text)');
    if (english.results.isNotEmpty) return english;
    return searchItalian(text);
  }

  Future<SearchPageData> searchItalian(String text) =>
      searchExact('($text) lang:it');

  static const _collectionLimit = 75;

  /// Scryfall associa i prezzi alla stampa principale, di solito inglese: per
  /// quelle tradotte li recupera a parte, insieme alle immagini mancanti.
  Future<List<SearchResult>> complete(List<SearchResult> results) async {
    bool incomplete(SearchResult r) =>
        r.localizedName != null &&
        (r.priceCents == null ||
            r.printing.cardmarketId == null ||
            r.hasPlaceholderImage);

    final found = await lookup(
      results.where(incomplete).map((r) => r.printing),
    );
    return [
      for (final result in results)
        if (found[result.printing.id] case final main? when incomplete(result))
          result.completedWith(main)
        else
          result,
    ];
  }

  /// Versione principale delle stampe indicate, per id.
  Future<Map<String, SearchResult>> lookup(Iterable<Printing> printings) async {
    final identifiers = [
      for (final printing in printings)
        if (printing.setCode != null && printing.collectorNumber != null)
          {
            'set': printing.setCode,
            'collector_number': printing.collectorNumber,
          },
    ];
    final found = <String, SearchResult>{};
    for (var i = 0; i < identifiers.length; i += _collectionLimit) {
      final page = await _load(
        Uri.https('api.scryfall.com', '/cards/collection'),
        body: jsonEncode({
          'identifiers': identifiers.skip(i).take(_collectionLimit).toList(),
        }),
      );
      for (final result in page.results) {
        found[result.printing.id] = result;
      }
    }
    return found;
  }

  /// Cerca con la sintassi di Scryfall, una voce per ogni stampa cartacea.
  Future<SearchPageData> searchExact(
    String query, {
    String unique = 'prints',
    String order = 'name',
  }) => _load(
    Uri.https('api.scryfall.com', '/cards/search', {
      'q': '$query game:paper',
      'unique': unique,
      'order': order,
    }),
  );

  Future<SearchPageData> loadMore(Uri next) => _load(next);

  Future<SearchPageData> _load(Uri uri, {String? body}) async {
    final json = await _json(uri, body: body);
    if (json == null) return const SearchPageData([]);
    final next = json['next_page'] as String?;
    return SearchPageData(
      [
        for (final card in json['data'] as List)
          SearchResult.fromJson(card as Map<String, dynamic>),
      ],
      next: json['has_more'] == true && next != null ? Uri.parse(next) : null,
    );
  }

  /// `null` se non ci sono risultati.
  Future<Map<String, dynamic>?> _json(Uri uri, {String? body}) async {
    if (_cache[uri] case (final at, final json)
        when body == null &&
            DateTime.now().difference(at) < const Duration(hours: 12)) {
      return json;
    }
    final response = await _send(uri, body);
    // 404: nessun risultato. 400: testo non interpretabile come ricerca.
    if (response.statusCode == 404 || response.statusCode == 400) {
      return null;
    }
    if (response.statusCode == 429) {
      throw const ScryfallException(
        'Troppe ricerche ravvicinate. Riprova fra un minuto.',
      );
    }
    if (response.statusCode != 200) {
      throw ScryfallException(
        'Scryfall non risponde (errore ${response.statusCode}). Riprova.',
      );
    }
    final json =
        jsonDecode(utf8.decode(response.bodyBytes)) as Map<String, dynamic>;
    if (body == null) {
      if (_cache.length >= _cacheSize) _cache.remove(_cache.keys.first);
      _cache[uri] = (DateTime.now(), json);
    }
    return json;
  }

  Future<http.Response> _send(Uri uri, String? body) async {
    final previous = _turn;
    final done = Completer<void>();
    _turn = done.future;
    await previous;
    try {
      final request = body == null
          ? _client.get(uri, headers: _headers)
          : _client.post(
              uri,
              headers: {..._headers, 'Content-Type': 'application/json'},
              body: body,
            );
      return await request.timeout(const Duration(seconds: 15));
    } on Exception {
      throw const ScryfallException(
        'Connessione non riuscita. Controlla la rete e riprova.',
      );
    } finally {
      Timer(minInterval, done.complete);
    }
  }
}
