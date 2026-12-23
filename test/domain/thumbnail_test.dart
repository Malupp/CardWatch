import 'package:card_watch/domain/thumbnail.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/fake_photo.dart';

void main() {
  test('riconosce la stessa immagine con luce e margine diversi', () {
    final photo = pattern(3, withMargin: true, brightness: 90);
    expect(thumbnailSimilarity(photo, pattern(3)), closeTo(1, 0.001));
    expect(thumbnailSimilarity(photo, pattern(7)), lessThan(0.8));
  });

  test('un immagine uniforme non somiglia a nulla', () {
    final flat = pattern(0);
    expect(thumbnailSimilarity(flat, flat).abs(), lessThan(1.001));
  });
}
