import 'dart:convert';
import 'dart:typed_data';

import '../domain/card_price.dart';

/// Listino giornaliero di Cardmarket in forma compatta: tutti i prodotti di un
/// gioco stanno in pochi megabyte e si leggono senza passare dal database.
class PriceGuide {
  PriceGuide._(this._data);

  /// Legge il file pubblicato da Cardmarket.
  ///
  /// Decodifica un prodotto alla volta: l'intero documento in memoria sarebbe
  /// troppo pesante per un telefono. Lancia [FormatException] se il file e'
  /// incompleto o ha un formato diverso.
  factory PriceGuide.parse(Uint8List json, {required DateTime downloadedAt}) {
    final text = latin1.decode(json);
    final listStart = text.indexOf('"priceGuides"');
    final created = RegExp(
      r'"createdAt"\s*:\s*"(\d{4})-(\d{2})-(\d{2})',
    ).firstMatch(text.substring(0, listStart < 0 ? 0 : listStart));
    if (created == null || !text.trimRight().endsWith(']}')) {
      throw const FormatException('Listino Cardmarket non riconosciuto');
    }

    final rows = <List<int>>[];
    var start = text.indexOf('{', listStart);
    while (start >= 0) {
      final end = text.indexOf('}', start);
      if (end < 0) throw const FormatException('Listino incompleto');
      final item =
          jsonDecode(text.substring(start, end + 1)) as Map<String, dynamic>;
      rows.add([
        item['idProduct'] as int,
        for (final field in _fields) _cents(item[field]),
      ]);
      start = text.indexOf('{', end);
    }
    if (rows.isEmpty) throw const FormatException('Listino vuoto');
    rows.sort((a, b) => a.first.compareTo(b.first));

    final data = Int32List(_headerSize + rows.length * _rowSize);
    data[0] = _version;
    data[1] = int.parse('${created[1]}${created[2]}${created[3]}');
    data[2] = downloadedAt.millisecondsSinceEpoch ~/ 1000;
    data[3] = json.length;
    var offset = _headerSize;
    for (final row in rows) {
      data.setAll(offset, row);
      offset += _rowSize;
    }
    return PriceGuide._(data);
  }

  /// Rilegge quanto scritto da [toBytes].
  factory PriceGuide.fromBytes(Uint8List bytes) {
    if (bytes.length < _headerSize * 4 || bytes.length % 4 != 0) {
      throw const FormatException('Listino salvato non valido');
    }
    // Una copia garantisce l'allineamento richiesto da Int32List.
    final data = Uint8List.fromList(bytes).buffer.asInt32List();
    if (data[0] != _version || (data.length - _headerSize) % _rowSize != 0) {
      throw const FormatException('Listino salvato non valido');
    }
    return PriceGuide._(data);
  }

  static const _version = 1;
  static const _headerSize = 4;
  static const _rowSize = 9;
  static const _missing = -1;

  /// Prima i prezzi normali, poi gli stessi per le foil.
  static const _fields = [
    'trend',
    'avg30',
    'avg',
    'low',
    'trend-foil',
    'avg30-foil',
    'avg-foil',
    'low-foil',
  ];

  final Int32List _data;

  /// Cardmarket usa sia `null` sia zero quando non ha un prezzo.
  static int _cents(Object? value) =>
      value is num && value > 0 ? (value * 100).round() : _missing;

  /// Giorno del listino, `yyyy-MM-dd`.
  String get day {
    final text = '${_data[1]}';
    return '${text.substring(0, 4)}-${text.substring(4, 6)}-'
        '${text.substring(6)}';
  }

  DateTime get downloadedAt =>
      DateTime.fromMillisecondsSinceEpoch(_data[2] * 1000);

  /// Peso del file originale, in byte.
  int get sourceSize => _data[3];

  int get productCount => (_data.length - _headerSize) ~/ _rowSize;

  Uint8List toBytes() => _data.buffer.asUint8List();

  CardPrice? price(int cardmarketId, {required bool isFoil}) {
    var low = 0;
    var high = productCount - 1;
    while (low <= high) {
      final middle = (low + high) ~/ 2;
      final offset = _headerSize + middle * _rowSize;
      final id = _data[offset];
      if (id == cardmarketId) {
        final first = offset + (isFoil ? 5 : 1);
        int? read(int index) {
          final cents = _data[first + index];
          return cents == _missing ? null : cents;
        }

        final price = CardPrice(
          trend: read(0),
          average30: read(1),
          average: read(2),
          lowest: read(3),
        );
        return price.isEmpty ? null : price;
      }
      if (id < cardmarketId) {
        low = middle + 1;
      } else {
        high = middle - 1;
      }
    }
    return null;
  }
}
