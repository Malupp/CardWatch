import 'dart:io';

import 'package:google_mlkit_text_recognition/google_mlkit_text_recognition.dart';
import 'package:image_picker/image_picker.dart';

import '../domain/card_reading.dart';

/// Scatta o sceglie una foto e ne legge il testo, senza inviarla in rete.
class CardCamera {
  /// `null` se l'utente annulla.
  Future<List<TextBox>?> capture({required bool fromGallery}) async {
    final photo = await ImagePicker().pickImage(
      source: fromGallery ? ImageSource.gallery : ImageSource.camera,
    );
    if (photo == null) return null;
    final recognizer = TextRecognizer();
    try {
      final result = await recognizer.processImage(
        InputImage.fromFilePath(photo.path),
      );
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
    } finally {
      await recognizer.close();
      // La foto scattata serve solo alla lettura.
      if (!fromGallery) await _delete(photo.path);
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
