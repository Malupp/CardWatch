import 'dart:convert';

import 'package:http/http.dart' as http;

Map<String, dynamic> scryfallCard(
  String name, {
  String set = 'tst',
  String number = '1',
  String? eur,
  String? printedName,
  int? cardmarketId,
}) => {
  'name': name,
  'printed_name': ?printedName,
  'set': set,
  'set_name': 'Set di prova',
  'collector_number': number,
  'image_uris': {'normal': 'https://example.test/$set-$number.jpg'},
  'prices': {'eur': eur},
  'cardmarket_id': ?cardmarketId,
};

http.Response jsonResponse(List<Object?> cards, {String? next}) =>
    http.Response.bytes(
      utf8.encode(
        jsonEncode({'data': cards, 'has_more': next != null, 'next_page': next}),
      ),
      200,
    );
