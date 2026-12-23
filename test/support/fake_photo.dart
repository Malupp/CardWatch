import 'dart:typed_data';

import 'package:card_watch/data/card_camera.dart';
import 'package:card_watch/domain/card_reading.dart';
import 'package:card_watch/domain/thumbnail.dart';

class FakePhoto implements CardPhoto {
  FakePhoto({this.lines = const [], this.footer = const [], this.image});

  @override
  final List<TextBox> lines;

  /// Righe lette ingrandendo il fondo di una carta.
  final List<TextBox> footer;
  final Thumbnail? image;

  @override
  Future<List<TextBox>> readFooter(CardFrame frame) async => footer;

  @override
  Future<Thumbnail> thumbnail(CardFrame frame) async => image!;

  @override
  Future<void> close() async {}
}

/// Immagine riproducibile, diversa per ogni [seed]. Il disegno resta al centro
/// se si aggiunge un margine.
Thumbnail pattern(int seed, {bool withMargin = false, int brightness = 0}) {
  final marginX = withMargin ? Thumbnail.marginX : 0;
  final marginY = withMargin ? Thumbnail.marginY : 0;
  final width = Thumbnail.cardWidth + marginX * 2;
  final height = Thumbnail.cardHeight + marginY * 2;
  final rgb = Uint8List(width * height * 3);
  for (var y = 0; y < height; y++) {
    for (var x = 0; x < width; x++) {
      for (var channel = 0; channel < 3; channel++) {
        final value =
            ((x - marginX + 50) ~/ 4 * 37 * seed +
                (y - marginY + 50) ~/ 4 * 53 * (seed + channel)) %
            120;
        rgb[(y * width + x) * 3 + channel] = value + brightness;
      }
    }
  }
  return Thumbnail(width, height, rgb);
}
