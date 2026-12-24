import 'printing.dart';

/// Copie possedute della stessa stampa, lingua, condizione e finitura.
///
/// [binderId] e [slot] sono entrambi valorizzati, oppure entrambi `null` se la
/// carta e' ancora "da sistemare". [slot] e' un indice assoluto nel
/// raccoglitore: cambiando formato le carte mantengono quindi l'ordine.
class OwnedCard {
  const OwnedCard({
    required this.id,
    required this.printing,
    required this.quantity,
    required this.isFoil,
    this.language,
    this.condition,
    this.binderId,
    this.slot,
  });

  /// [row] unisce le colonne di `owned_cards` e `printings`.
  factory OwnedCard.fromRow(Map<String, Object?> row) => OwnedCard(
    id: row['owned_id']! as String,
    printing: Printing.fromRow(row),
    quantity: row['quantity']! as int,
    isFoil: row['is_foil'] == 1,
    language: row['language'] as String?,
    condition: row['card_condition'] as String?,
    binderId: row['binder_id'] as String?,
    slot: row['slot'] as int?,
  );

  final String id;
  final Printing printing;
  final int quantity;
  final bool isFoil;
  final String? language;
  final String? condition;
  final String? binderId;
  final int? slot;

  bool get isPlaced => binderId != null;

  OwnedCard withQuantity(int quantity) => OwnedCard(
    id: id,
    printing: printing,
    quantity: quantity,
    isFoil: isFoil,
    language: language,
    condition: condition,
    binderId: binderId,
    slot: slot,
  );
}
