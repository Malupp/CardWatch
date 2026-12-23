import 'dart:io';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:google_mlkit_text_recognition/google_mlkit_text_recognition.dart';
import 'package:image_picker/image_picker.dart';

import '../domain/card_reading.dart';
import '../domain/thumbnail.dart';

/// Scatta o sceglie una foto e ne legge il testo, senza inviarla in rete.
class CardCamera {
  /// `null` se l'utente annulla.
  Future<CardPhoto?> capture({required bool fromGallery}) async {
    final picked = await ImagePicker().pickImage(
      source: fromGallery ? ImageSource.gallery : ImageSource.camera,
    );
    if (picked == null) return null;
    final recognizer = TextRecognizer();
    ui.Image? image;
    try {
      final lines = await _read(
        recognizer,
        InputImage.fromFilePath(picked.path),
      );
      final codec = await ui.instantiateImageCodec(await picked.readAsBytes());
      image = (await codec.getNextFrame()).image;
      codec.dispose();
      return _DevicePhoto(lines, recognizer, image);
    } catch (_) {
      image?.dispose();
      await recognizer.close();
      rethrow;
    } finally {
      // Da qui in poi basta l'immagine in memoria.
      if (!fromGallery) await _delete(picked.path);
    }
  }

  static Future<void> _delete(String path) async {
    try {
      await File(path).delete();
    } on FileSystemException {
      // E' nella cache: ci pensera' il sistema.
    }
  }
}

Future<List<TextBox>> _read(TextRecognizer recognizer, InputImage image) async {
  final result = await recognizer.processImage(image);
  return [
    for (final block in result.blocks)
      for (final line in block.lines)
        (
          text: line.text,
          left: line.boundingBox.left,
          top: line.boundingBox.top,
          right: line.boundingBox.right,
          bottom: line.boundingBox.bottom,
        ),
  ];
}

/// Foto da cui si possono rileggere i dettagli di una carta. Va chiusa.
abstract interface class CardPhoto {
  List<TextBox> get lines;

  /// Rilegge ingrandito il fondo della carta, dove sono set e numero.
  Future<List<TextBox>> readFooter(CardFrame frame);

  /// Carta con un margine, da confrontare con le immagini delle stampe.
  Future<Thumbnail> thumbnail(CardFrame frame);

  Future<void> close();
}

class _DevicePhoto implements CardPhoto {
  _DevicePhoto(this.lines, this._recognizer, this._image);

  @override
  final List<TextBox> lines;
  final TextRecognizer _recognizer;
  final ui.Image _image;

  /// Zona dei codici, in proporzione alla carta. E' abbondante perche' la
  /// posizione della carta e' stimata.
  static const _footer = ui.Rect.fromLTRB(-0.03, 0.87, 0.68, 1.06);
  static const _footerWidth = 1400;

  @override
  Future<List<TextBox>> readFooter(CardFrame frame) async {
    final area = ui.Rect.fromLTRB(
      frame.left + _footer.left * frame.width,
      frame.top + _footer.top * frame.height,
      frame.left + _footer.right * frame.width,
      frame.top + _footer.bottom * frame.height,
    );
    final height = (_footerWidth * area.height / area.width).round();
    final pixels = await _crop(_image, area, _footerWidth, height);
    return _read(
      _recognizer,
      InputImage.fromBitmap(
        bitmap: pixels,
        width: _footerWidth,
        height: height,
      ),
    );
  }

  @override
  Future<Thumbnail> thumbnail(CardFrame frame) {
    final marginX = frame.width * Thumbnail.marginX / Thumbnail.cardWidth;
    final marginY = frame.height * Thumbnail.marginY / Thumbnail.cardHeight;
    return _thumbnail(
      _image,
      ui.Rect.fromLTWH(
        frame.left - marginX,
        frame.top - marginY,
        frame.width + marginX * 2,
        frame.height + marginY * 2,
      ),
      Thumbnail.cardWidth + Thumbnail.marginX * 2,
      Thumbnail.cardHeight + Thumbnail.marginY * 2,
    );
  }

  @override
  Future<void> close() async {
    _image.dispose();
    await _recognizer.close();
  }
}

/// Miniatura di un'immagine di riferimento.
Future<Thumbnail> decodeThumbnail(Uint8List bytes) async {
  final codec = await ui.instantiateImageCodec(bytes);
  final image = (await codec.getNextFrame()).image;
  codec.dispose();
  try {
    return await _thumbnail(
      image,
      ui.Rect.fromLTWH(0, 0, image.width.toDouble(), image.height.toDouble()),
      Thumbnail.cardWidth,
      Thumbnail.cardHeight,
    );
  } finally {
    image.dispose();
  }
}

Future<Thumbnail> _thumbnail(
  ui.Image image,
  ui.Rect area,
  int width,
  int height,
) async {
  final pixels = await _crop(image, area, width, height);
  final rgb = Uint8List(width * height * 3);
  for (var i = 0; i < width * height; i++) {
    rgb.setRange(i * 3, i * 3 + 3, pixels, i * 4);
  }
  return Thumbnail(width, height, rgb);
}

/// Ritaglia e ridimensiona. Restituisce quattro byte RGBA per punto.
Future<Uint8List> _crop(
  ui.Image image,
  ui.Rect area,
  int width,
  int height,
) async {
  final recorder = ui.PictureRecorder();
  final target = ui.Rect.fromLTWH(0, 0, width.toDouble(), height.toDouble());
  ui.Canvas(recorder)
    ..drawRect(target, ui.Paint()..color = const ui.Color(0xFF000000))
    ..drawImageRect(
      image,
      area,
      target,
      // Media i punti quando rimpicciolisce molto.
      ui.Paint()..filterQuality = ui.FilterQuality.medium,
    );
  final picture = recorder.endRecording();
  final result = await picture.toImage(width, height);
  picture.dispose();
  try {
    return (await result.toByteData())!.buffer.asUint8List();
  } finally {
    result.dispose();
  }
}
