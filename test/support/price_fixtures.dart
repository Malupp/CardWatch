import 'dart:convert';
import 'dart:typed_data';

import 'package:card_watch/data/price_guide.dart';

/// File con la stessa struttura di quello di Cardmarket.
Uint8List priceGuideJson(
  List<Map<String, Object?>> products, {
  String createdAt = '2026-12-22T02:47:08+0100',
}) => utf8.encode(
  jsonEncode({'version': 1, 'createdAt': createdAt, 'priceGuides': products}),
);

PriceGuide priceGuide(
  List<Map<String, Object?>> products, {
  String createdAt = '2026-12-22T02:47:08+0100',
}) => PriceGuide.parse(
  priceGuideJson(products, createdAt: createdAt),
  downloadedAt: DateTime(2026, 12, 22, 9),
);
