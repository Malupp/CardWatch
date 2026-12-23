/// Identificativi dei giochi usati nel database.
abstract final class GameIds {
  static const magic = 'magic';
  static const pokemon = 'pokemon';
  static const yugioh = 'yugioh';
}

/// Una stampa precisa di una carta (set e numero), non una carta posseduta.
class Printing {
  const Printing({
    required this.id,
    required this.gameId,
    required this.name,
    required this.setName,
    this.setCode,
    this.collectorNumber,
    this.imageUrl,
    this.cardmarketId,
    this.needsReview = false,
  });

  factory Printing.fromRow(Map<String, Object?> row) => Printing(
    id: row['id']! as String,
    gameId: row['game_id']! as String,
    name: row['name']! as String,
    setName: row['set_name']! as String,
    setCode: row['set_code'] as String?,
    collectorNumber: row['collector_number'] as String?,
    imageUrl: row['image_url'] as String?,
    cardmarketId: row['cardmarket_id'] as int?,
    needsReview: row['needs_review'] == 1,
  );

  /// `fonte:id`, ad esempio `scryfall:<uuid>` o `cardtrader:<blueprint>`.
  final String id;
  final String gameId;
  final String name;
  final String setName;
  final String? setCode;
  final String? collectorNumber;
  final String? imageUrl;

  /// Versione leggera, per le miniature.
  String? get smallImageUrl => imageUrl?.replaceFirst('/normal/', '/small/');

  /// Prodotto Cardmarket, lo stesso per tutte le lingue.
  final int? cardmarketId;

  /// La stampa arriva dai vecchi dati e va confermata dall'utente.
  final bool needsReview;

  Printing withCardmarketId(int? id) => Printing(
    id: this.id,
    gameId: gameId,
    name: name,
    setName: setName,
    setCode: setCode,
    collectorNumber: collectorNumber,
    imageUrl: imageUrl,
    cardmarketId: id,
    needsReview: needsReview,
  );

  Map<String, Object?> toRow() => {
    'id': id,
    'game_id': gameId,
    'name': name,
    'set_name': setName,
    'set_code': setCode,
    'collector_number': collectorNumber,
    'image_url': imageUrl,
    'cardmarket_id': cardmarketId,
    'needs_review': needsReview ? 1 : 0,
  };
}
