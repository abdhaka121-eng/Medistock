import 'dart:convert';
import 'dart:typed_data';
import 'dart:js_interop';

@JS('window.mediStockOcrBase64')
external JSPromise<JSString> _mediStockOcrBase64(JSString imageBase64);

/// Runs Tesseract.js in the visitor's browser. The image bytes stay local;
/// only the OCR engine and English language data are downloaded from the CDN.
Future<String> readInvoiceText(String imagePath) async {
  throw UnsupportedError('ওয়েবসাইটে ছবি নির্বাচন করে OCR চালান।');
}

Future<String> readInvoiceTextFromBytes(Uint8List bytes) async {
  if (bytes.isEmpty) {
    throw ArgumentError('ছবির ফাইলটি খালি।');
  }
  final encoded = base64Encode(bytes);
  final result = await _mediStockOcrBase64(encoded.toJS).toDart;
  return result.toDart;
}
