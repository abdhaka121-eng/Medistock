import 'invoice_ocr_stub.dart'
    if (dart.library.io) 'invoice_ocr_mobile.dart' as platform;

Future<String> readInvoiceText(String imagePath) {
  return platform.readInvoiceText(imagePath);
}
