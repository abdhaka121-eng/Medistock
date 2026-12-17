import 'dart:io';
import 'dart:typed_data';

import 'package:google_mlkit_text_recognition/google_mlkit_text_recognition.dart';

Future<String> readInvoiceText(String imagePath) async {
  final recognizer = TextRecognizer(script: TextRecognitionScript.latin);
  try {
    final image = InputImage.fromFilePath(imagePath);
    final result = await recognizer.processImage(image);
    return result.text;
  } finally {
    await recognizer.close();
  }
}

/// Runs ML Kit locally on the supplied image bytes. A temporary local file is
/// used because ML Kit's Flutter API accepts a file path for this input type.
Future<String> readInvoiceTextFromBytes(Uint8List bytes) async {
  if (bytes.isEmpty) {
    throw ArgumentError('ছবির ফাইলটি খালি।');
  }

  final tempDirectory = await Directory.systemTemp.createTemp('medistock_ocr_');
  final imageFile = File('${tempDirectory.path}/invoice_image.jpg');
  final recognizer = TextRecognizer(script: TextRecognitionScript.latin);

  try {
    await imageFile.writeAsBytes(bytes, flush: true);
    final image = InputImage.fromFilePath(imageFile.path);
    final result = await recognizer.processImage(image);
    return result.text;
  } finally {
    await recognizer.close();
    if (await tempDirectory.exists()) {
      await tempDirectory.delete(recursive: true);
    }
  }
}
