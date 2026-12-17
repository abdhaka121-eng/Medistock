import 'dart:typed_data';

import 'invoice_ocr_stub.dart'
    if (dart.library.io) 'invoice_ocr_mobile.dart'
    if (dart.library.js_interop) 'invoice_ocr_web.dart' as platform;

Future<String> readInvoiceText(String imagePath) {
  return platform.readInvoiceText(imagePath);
}

Future<String> readInvoiceTextFromBytes(Uint8List bytes) {
  return platform.readInvoiceTextFromBytes(bytes);
}
