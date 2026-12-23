/// Prezzi Cardmarket di una stampa in una finitura, in centesimi.
///
/// Non distinguono lingua e condizione. `null` se il dato manca.
class CardPrice {
  const CardPrice({this.trend, this.average30, this.average, this.lowest});

  final int? trend;
  final int? average30;
  final int? average;
  final int? lowest;

  /// Valore usato nei totali. L'offerta minima non basta: e' una richiesta,
  /// non una vendita.
  int? get main => trend ?? average30 ?? average;

  bool get isEmpty => main == null && lowest == null;
}
