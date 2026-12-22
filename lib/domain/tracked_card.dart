import 'printing.dart';

enum PriceSource {
  /// Prezzo giornaliero di mercato, senza condizione.
  market,

  /// Offerta piu' bassa con lingua e condizione scelte.
  lowestOffer,
}

class TrackedCard {
  const TrackedCard({
    required this.id,
    required this.printing,
    required this.source,
    required this.isFoil,
    this.language,
    this.condition,
    this.targetCents,
    this.lastSuccessAt,
    this.lastError,
  });

  /// [row] unisce le colonne di `tracked_cards` e `printings`.
  factory TrackedCard.fromRow(Map<String, Object?> row) {
    final lastSuccess = row['last_success_at'] as String?;
    return TrackedCard(
      id: row['tracked_id']! as String,
      printing: Printing.fromRow(row),
      source: PriceSource.values.byName(row['source']! as String),
      isFoil: row['is_foil'] == 1,
      language: row['language'] as String?,
      condition: row['card_condition'] as String?,
      targetCents: row['target_cents'] as int?,
      lastSuccessAt: lastSuccess == null ? null : DateTime.parse(lastSuccess),
      lastError: row['last_error'] as String?,
    );
  }

  final String id;
  final Printing printing;
  final PriceSource source;
  final bool isFoil;
  final String? language;
  final String? condition;

  /// `null` se la carta viene solo osservata, senza avviso.
  final int? targetCents;
  final DateTime? lastSuccessAt;

  /// Errore dell'ultimo controllo, `null` se e' riuscito.
  final String? lastError;
}

class PricePoint {
  const PricePoint({required this.day, required this.cents});

  /// Giorno locale nel formato `yyyy-MM-dd`.
  final String day;
  final int cents;
}
