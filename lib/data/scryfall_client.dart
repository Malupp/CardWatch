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
      ),
      localizedName: json['printed_name'] as String?,
      hasPlaceholderImage: const {
        'missing',
        'placeholder',
      }.contains(json['image_status']),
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

  /// Completa una stampa tradotta con prezzo e immagine di quella principale.
  SearchResult completedWith(SearchResult main) => SearchResult(
    printing: hasPlaceholderImage ? main.printing : printing,
    localizedName: localizedName,
    priceCents: priceCents ?? main.priceCents,
  );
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
    this.minInterval = const Duration(milliseconds: 500),
  }) : _client = client ?? http.Client();

  final http.Client _client;
  final Duration minInterval;
  Future<void> _turn = Future.value();

  static const _headers = {
    'User-Agent': 'CardWatch/2.0',
    'Accept': 'application/json',
  };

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
        (r.priceCents == null || r.hasPlaceholderImage);

    final identifiers = [
      for (final result in results.where(incomplete))
        {
          'set': result.printing.setCode,
          'collector_number': result.printing.collectorNumber,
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
    return [
      for (final result in results)
        if (found[result.printing.id] case final main? when incomplete(result))
          result.completedWith(main)
        else
          result,
    ];
  }

  /// Cerca con la sintassi di Scryfall, una voce per ogni stampa cartacea.
  Future<SearchPageData> searchExact(String query) => _load(
    Uri.https('api.scryfall.com', '/cards/search', {
      'q': '$query game:paper',
      'unique': 'prints',
      'order': 'name',
    }),
  );

  Future<SearchPageData> loadMore(Uri next) => _load(next);

  Future<SearchPageData> _load(Uri uri, {String? body}) async {
    final response = await _send(uri, body);
    // 404: nessun risultato. 400: testo non interpretabile come ricerca.
    if (response.statusCode == 404 || response.statusCode == 400) {
      return const SearchPageData([]);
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
    final next = json['next_page'] as String?;
    return SearchPageData(
      [
        for (final card in json['data'] as List)
          SearchResult.fromJson(card as Map<String, dynamic>),
      ],
      next: json['has_more'] == true && next != null ? Uri.parse(next) : null,
    );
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
