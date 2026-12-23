import 'dart:math';
import 'dart:typed_data';

/// Immagine ridotta a pochi punti, per confrontare due carte.
class Thumbnail {
  const Thumbnail(this.width, this.height, this.rgb);

  /// Misure delle immagini di riferimento.
  static const cardWidth = 24;
  static const cardHeight = 33;

  /// Bordo in piu' attorno alla carta fotografata, su ogni lato: la sua
  /// posizione e' solo stimata.
  static const marginX = 3;
  static const marginY = 4;

  final int width;
  final int height;

  /// Tre valori per punto, riga per riga.
  final Uint8List rgb;
}

/// Somiglianza da -1 a 1 fra una carta fotografata, con il suo margine, e
/// un'immagine di riferimento.
///
/// Prova tutte le posizioni dentro il margine. Media e contrasto di ogni colore
/// sono annullati, cosi' luce e bilanciamento della foto contano poco.
double thumbnailSimilarity(Thumbnail photo, Thumbnail card) {
  var best = -1.0;
  for (var y = 0; y <= photo.height - card.height; y++) {
    for (var x = 0; x <= photo.width - card.width; x++) {
      best = max(best, _correlation(photo, card, x, y));
    }
  }
  return best;
}

double _correlation(Thumbnail photo, Thumbnail card, int dx, int dy) {
  final count = card.width * card.height;
  var total = 0.0;
  for (var channel = 0; channel < 3; channel++) {
    var sumA = 0, sumB = 0, sumAA = 0, sumBB = 0, sumAB = 0;
    for (var y = 0; y < card.height; y++) {
      var a = ((y + dy) * photo.width + dx) * 3 + channel;
      var b = y * card.width * 3 + channel;
      for (var x = 0; x < card.width; x++, a += 3, b += 3) {
        final first = photo.rgb[a];
        final second = card.rgb[b];
        sumA += first;
        sumB += second;
        sumAA += first * first;
        sumBB += second * second;
        sumAB += first * second;
      }
    }
    final spread =
        sqrt((count * sumAA - sumA * sumA).toDouble()) *
        sqrt((count * sumBB - sumB * sumB).toDouble());
    if (spread > 0) total += (count * sumAB - sumA * sumB) / spread;
  }
  return total / 3;
}
