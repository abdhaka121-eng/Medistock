import 'dart:typed_data';
import 'package:flutter/foundation.dart' show kIsWeb;

import 'package:flutter/material.dart';
import 'package:file_picker/file_picker.dart';
import 'package:image_picker/image_picker.dart';
import 'package:image/image.dart' as img;
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:screenshot/screenshot.dart';

import 'package:file_saver/file_saver.dart';
import 'package:share_plus/share_plus.dart';

import 'supplier_invoice_totals.dart';
import 'invoice_ocr.dart';

class SupplierInvoicePage extends StatefulWidget {
  const SupplierInvoicePage({super.key});

  @override
  State<SupplierInvoicePage> createState() => _SupplierInvoicePageState();
}

class _InvoiceLine {
  _InvoiceLine()
      : name = TextEditingController(),
        quantity = TextEditingController(text: '1'),
        unitTp = TextEditingController();

  final TextEditingController name;
  final TextEditingController quantity;
  final TextEditingController unitTp;

  void dispose() {
    name.dispose();
    quantity.dispose();
    unitTp.dispose();
  }
}

class _SupplierInvoicePageState extends State<SupplierInvoicePage> {
  final _supplier = TextEditingController();
  final _invoiceNumber = TextEditingController();
  final _companyPayable = TextEditingController();
  final _screenshot = ScreenshotController();
  final ImagePicker _imagePicker = ImagePicker();
  final List<PlatformFile> _sourceFiles = [];
  final List<_InvoiceLine> _lines = [_InvoiceLine()];
  String? _error;
  bool _busy = false;

  @override
  void dispose() {
    _supplier.dispose();
    _invoiceNumber.dispose();
    _companyPayable.dispose();
    for (final line in _lines) {
      line.dispose();
    }
    super.dispose();
  }


  Future<void> _takeInvoicePhoto() async {
    try {
      final photo = await _imagePicker.pickImage(
        source: ImageSource.camera,
        imageQuality: 92,
        maxWidth: 2400,
      );
      if (photo == null) return;
      final bytes = await photo.readAsBytes();
      if (bytes.length > 15 * 1024 * 1024) {
        _showUploadMessage('ছবিটি ১৫ MB-এর বেশি। একটু ছোট করে আবার তুলুন।');
        return;
      }
      if (!mounted) return;
      setState(() {
        _sourceFiles.add(PlatformFile(
          name: photo.name.isEmpty ? 'invoice_photo.jpg' : photo.name,
          size: bytes.length,
          bytes: bytes,
          path: photo.path,
        ));
      });
    } catch (e) {
      _showUploadMessage('ক্যামেরা চালু করা যায়নি: $e');
    }
  }

  Future<void> _pickInvoiceFiles() async {
    try {
      final result = await FilePicker.platform.pickFiles(
        type: FileType.custom,
        allowedExtensions: ['pdf', 'jpg', 'jpeg', 'png'],
        allowMultiple: true,
        withData: true,
      );
      if (result == null) return;
      final accepted = result.files.where((file) =>
          file.bytes != null && file.size <= 20 * 1024 * 1024).toList();
      if (accepted.length != result.files.length) {
        _showUploadMessage('২০ MB-এর বেশি বা পড়া যায়নি এমন ফাইল বাদ দেওয়া হয়েছে।');
      }
      if (!mounted || accepted.isEmpty) return;
      setState(() => _sourceFiles.addAll(accepted));
    } catch (e) {
      _showUploadMessage('ফাইল নেওয়া যায়নি: $e');
    }
  }

  void _removeSourceFile(int index) {
    setState(() => _sourceFiles.removeAt(index));
  }

  void _showUploadMessage(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(message)),
    );
  }

  Future<void> _analyzeInvoiceImages() async {
    if (kIsWeb) {
      _showUploadMessage('বিনামূল্যের অফলাইন ছবি-পড়া সুবিধাটি আপাতত Android অ্যাপে ব্যবহার করুন।');
      return;
    }
    final images = _sourceFiles.where((file) =>
        ['jpg', 'jpeg', 'png'].contains(file.extension?.toLowerCase())).toList();
    if (images.isEmpty) {
      _showUploadMessage('আগে একটি বিলের ছবি আপলোড করুন।');
      return;
    }

    setState(() {
      _busy = true;
      _error = null;
    });
    final recognized = <String>[];
    try {
      for (final file in images) {
        final path = file.path;
        if (path == null || path.isEmpty) continue;
        final text = await readInvoiceText(path);
        if (text.trim().isNotEmpty) {
          recognized.add('--- ' + file.name + ' ---\n' + text.trim());
        }
      }
      if (!mounted) return;
      final fullText = recognized.join('\n\n');
      if (fullText.trim().isEmpty) {
        setState(() => _busy = false);
        _showUploadMessage('ছবি থেকে লেখা পড়া যায়নি। পরিষ্কার ও সোজা ছবি দিয়ে আবার চেষ্টা করুন।');
        return;
      }
      _applyRecognizedInvoiceText(fullText);
      setState(() => _busy = false);
      final canCreateCopy = _totals != null;
      await showDialog<void>(
        context: context,
        builder: (dialogContext) => AlertDialog(
          title: const Text('ছবি থেকে পাওয়া তথ্য'),
          content: SizedBox(
            width: 520,
            child: SingleChildScrollView(
              child: SelectableText(
                fullText,
                style: const TextStyle(fontSize: 12, height: 1.5),
              ),
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogContext),
              child: const Text('তথ্য যাচাই করব'),
            ),
            if (canCreateCopy)
              FilledButton.icon(
                onPressed: () {
                  Navigator.pop(dialogContext);
                  _exportPdf();
                },
                icon: const Icon(Icons.picture_as_pdf),
                label: const Text('PDF কপি তৈরি'),
              ),
          ],
        ),
      );
    } catch (e) {
      if (mounted) {
        setState(() => _busy = false);
        _showUploadMessage('ছবি পড়া যায়নি: ' + e.toString());
      }
    }
  }

  void _applyRecognizedInvoiceText(String text) {
    final supplierMatch = RegExp(
      r'(?:supplier|vendor|company name|party name)\s*[:\-]\s*(.+)',
      caseSensitive: false,
    ).firstMatch(text);
    final invoiceMatch = RegExp(
      r'(?:invoice|inv)\s*(?:no\.?|number|#)\s*[:#\-]?\s*([A-Z0-9\-/]+)',
      caseSensitive: false,
    ).firstMatch(text);
    final payableMatch = RegExp(
      r'(?:company\s*payable|net\s*payable|amount\s*payable|grand\s*total|invoice\s*total)\s*[:\-]?\s*(?:bdt|tk\.?|৳)?\s*([0-9,]+(?:\.[0-9]{1,2})?)',
      caseSensitive: false,
    ).firstMatch(text);

    final detectedLines = <_InvoiceLine>[];
    final rowPattern = RegExp(
      r'^(.+?)\s+(\d+)\s+([0-9,]+(?:\.[0-9]{1,2})?)\s+([0-9,]+(?:\.[0-9]{1,2})?)$',
    );
    for (final rawLine in text.split(RegExp(r'[\r\n]+'))) {
      final line = rawLine.trim();
      if (line.isEmpty ||
          RegExp(r'total|subtotal|payable|discount|vat|tax|invoice|amount',
                  caseSensitive: false).hasMatch(line)) {
        continue;
      }
      final match = rowPattern.firstMatch(line);
      if (match == null) continue;
      final name = match.group(1)!.trim();
      final qty = int.tryParse(match.group(2)!);
      final unitPaisa = _tryParsePaisa(match.group(3)!);
      final totalPaisa = _tryParsePaisa(match.group(4)!);
      if (name.isEmpty || qty == null || qty <= 0 ||
          unitPaisa == null || totalPaisa == null) continue;
      if ((qty * unitPaisa - totalPaisa).abs() > 1) continue;
      final item = _InvoiceLine();
      item.name.text = name;
      item.quantity.text = qty.toString();
      item.unitTp.text = SupplierInvoiceTotals.formatPaisa(unitPaisa);
      detectedLines.add(item);
    }

    setState(() {
      if (supplierMatch != null) _supplier.text = supplierMatch.group(1)!.trim();
      if (invoiceMatch != null) _invoiceNumber.text = invoiceMatch.group(1)!.trim();
      if (payableMatch != null) {
        _companyPayable.text = payableMatch.group(1)!.replaceAll(',', '');
      }
      if (detectedLines.isNotEmpty) {
        for (final line in _lines) {
          line.dispose();
        }
        _lines
          ..clear()
          ..addAll(detectedLines);
      }
      _error = null;
    });
  }

  Widget _invoiceUploadBox() {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: const Color(0xFFF7FBFC),
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: const Color(0xFFB8D9DC), width: 1.2),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(children: [
            const Icon(Icons.document_scanner_outlined, color: Color(0xFF087F8C)),
            const SizedBox(width: 9),
            const Expanded(child: Text('বিলের ছবি / PDF আপলোড',
                style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800,
                    color: Color(0xFF102A43)))),
            const SizedBox(width: 4),
            OutlinedButton.icon(
              onPressed: !_busy && _sourceFiles.any((file) =>
                      ['jpg', 'jpeg', 'png'].contains(file.extension?.toLowerCase()))
                  ? _analyzeInvoiceImages
                  : null,
              icon: const Icon(Icons.visibility_outlined, size: 14),
              label: const Text('আবিরের চোখে দেখা',
                  style: TextStyle(fontSize: 10, fontWeight: FontWeight.w700)),
              style: OutlinedButton.styleFrom(
                foregroundColor: const Color(0xFF087F8C),
                padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 7),
                minimumSize: const Size(0, 32),
                visualDensity: VisualDensity.compact,
                tapTargetSize: MaterialTapTargetSize.shrinkWrap,
              ),
            ),
          ]),
          const SizedBox(height: 6),
          const Text(
            'ক্যামেরায় বিলের ছবি তুলুন অথবা ফোন/কম্পিউটার থেকে PDF বা ছবি নির্বাচন করুন।',
            style: TextStyle(fontSize: 12, height: 1.45, color: Color(0xFF627D98)),
          ),
          const SizedBox(height: 14),
          Row(children: [
            Expanded(
              child: FilledButton.icon(
                onPressed: _busy ? null : _takeInvoicePhoto,
                icon: const Icon(Icons.camera_alt_rounded),
                label: const Text('ক্যামেরা'),
                style: FilledButton.styleFrom(
                  backgroundColor: const Color(0xFF087F8C),
                  padding: const EdgeInsets.symmetric(vertical: 13),
                ),
              ),
            ),
            const SizedBox(width: 9),
            Expanded(
              child: OutlinedButton.icon(
                onPressed: _busy ? null : _pickInvoiceFiles,
                icon: const Icon(Icons.folder_open_rounded),
                label: const Text('ছবি / PDF'),
                style: OutlinedButton.styleFrom(
                  padding: const EdgeInsets.symmetric(vertical: 13),
                ),
              ),
            ),
          ]),
          if (_sourceFiles.isNotEmpty) ...[
            const SizedBox(height: 14),
            Text('নির্বাচিত ফাইল • ${_sourceFiles.length}টি',
                style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700)),
            const SizedBox(height: 8),
            for (var i = 0; i < _sourceFiles.length; i++)
              Container(
                margin: const EdgeInsets.only(bottom: 7),
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(11),
                  border: Border.all(color: const Color(0xFFE3EAF0)),
                ),
                child: Row(children: [
                  if (_sourceFiles[i].extension?.toLowerCase() == 'pdf')
                    const Icon(Icons.picture_as_pdf_rounded,
                        color: Color(0xFFC2413B), size: 30)
                  else
                    ClipRRect(
                      borderRadius: BorderRadius.circular(6),
                      child: Image.memory(
                        _sourceFiles[i].bytes!,
                        width: 42, height: 42, fit: BoxFit.cover,
                      ),
                    ),
                  const SizedBox(width: 10),
                  Expanded(child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(_sourceFiles[i].name,
                          maxLines: 1, overflow: TextOverflow.ellipsis,
                          style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600)),
                      Text('${(_sourceFiles[i].size / 1024).toStringAsFixed(0)} KB',
                          style: const TextStyle(fontSize: 10, color: Color(0xFF829AB1))),
                    ],
                  )),
                  IconButton(
                    tooltip: 'ফাইল বাদ দিন',
                    onPressed: _busy ? null : () => _removeSourceFile(i),
                    icon: const Icon(Icons.close_rounded, size: 19),
                  ),
                ]),
              ),
          ],
          const SizedBox(height: 5),
          const Text(
            'পরিষ্কার, সোজা ও সম্পূর্ণ বিলের ছবি দিন। একাধিক পৃষ্ঠা আলাদা ফাইল হিসেবে যোগ করুন।',
            style: TextStyle(fontSize: 10, color: Color(0xFF829AB1)),
          ),
        ],
      ),
    );
  }

  int? _lineTotal(_InvoiceLine line) {
    final qty = int.tryParse(line.quantity.text.trim());
    final unit = _tryParsePaisa(line.unitTp.text);
    if (qty == null || qty <= 0 || unit == null || unit < 0) return null;
    return qty * unit;
  }

  int? _tryParsePaisa(String value) {
    try {
      return SupplierInvoiceTotals.parsePaisa(value);
    } on FormatException {
      return null;
    }
  }

  int get _totalTpPaisa => _lines.fold<int>(
        0,
        (sum, line) => sum + (_lineTotal(line) ?? 0),
      );

  SupplierInvoiceTotals? get _totals {
    final payable = _tryParsePaisa(_companyPayable.text);
    if (payable == null || _lines.any((line) => _lineTotal(line) == null)) {
      return null;
    }
    try {
      return SupplierInvoiceTotals.calculate(
        totalTpPaisa: _totalTpPaisa,
        companyPayablePaisa: payable,
      );
    } on ArgumentError {
      return null;
    }
  }

  String _money(int value) => 'BDT ${SupplierInvoiceTotals.formatPaisa(value)}';

  void _refresh() => setState(() => _error = null);

  Future<void> _exportPdf({bool share = false}) async {
    final totals = _totals;
    if (totals == null) {
      setState(() => _error = 'সকল পণ্যের নাম, পরিমাণ, TP এবং Company Payable সঠিকভাবে দিন।');
      return;
    }
    setState(() => _busy = true);
    try {
      final doc = pw.Document();
      doc.addPage(
        pw.Page(
          pageFormat: PdfPageFormat.a4,
          margin: const pw.EdgeInsets.all(32),
          build: (context) => pw.Column(
            crossAxisAlignment: pw.CrossAxisAlignment.start,
            children: [
              pw.Text('MEDISTOCK - SUPPLIER INVOICE',
                  style: pw.TextStyle(fontSize: 18, fontWeight: pw.FontWeight.bold)),
              pw.SizedBox(height: 14),
              pw.Text('Supplier: ${_supplier.text.trim()}'),
              pw.Text('Invoice No: ${_invoiceNumber.text.trim()}'),
              pw.SizedBox(height: 20),
              pw.TableHelper.fromTextArray(
                headers: ['Product', 'Qty', 'Unit TP (BDT)', 'Total TP (BDT)'],
                data: _lines.map((line) => [
                  line.name.text.trim(),
                  line.quantity.text.trim(),
                  line.unitTp.text.trim(),
                  SupplierInvoiceTotals.formatPaisa(_lineTotal(line)!),
                ]).toList(),
                headerStyle: pw.TextStyle(fontWeight: pw.FontWeight.bold),
                cellStyle: const pw.TextStyle(fontSize: 9),
              ),
              pw.Spacer(),
              pw.Divider(),
              _pdfTotal('Total TP', _money(totals.totalTpPaisa)),
              _pdfTotal('Company Payable', _money(totals.companyPayablePaisa)),
              _pdfTotal('Tax (5%)', _money(totals.vatPaisa)),
              _pdfTotal('MediStock Payable', _money(totals.medistockPayablePaisa), bold: true),
              pw.SizedBox(height: 8),
              pw.Text('Reconciliation: Tax + MediStock Payable = Company Payable',
                  style: const pw.TextStyle(fontSize: 8)),
            ],
          ),
        ),
      );
      final pdfBytes = await doc.save();
      if (share) {
        await Share.shareXFiles(
          [XFile.fromData(pdfBytes, mimeType: 'application/pdf', name: 'medistock_invoice.pdf')],
          subject: 'MediStock Supplier Invoice',
          text: 'Supplier Invoice',
        );
      } else {
        await FileSaver.instance.saveToDownloads(
          name: 'medistock_invoice',
          bytes: pdfBytes,
          fileExtension: 'pdf',
          mimeType: MimeType.pdf,
        );
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('PDF ডাউনলোড শুরু হয়েছে।')),
          );
        }
      }
    } catch (e) {
      if (mounted) setState(() => _error = 'PDF তৈরি করা যায়নি: $e');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  pw.Widget _pdfTotal(String label, String value, {bool bold = false}) {
    return pw.Padding(
      padding: const pw.EdgeInsets.symmetric(vertical: 4),
      child: pw.Row(
        mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
        children: [
          pw.Text(label, style: pw.TextStyle(fontWeight: bold ? pw.FontWeight.bold : pw.FontWeight.normal)),
          pw.Text(value, style: pw.TextStyle(fontWeight: bold ? pw.FontWeight.bold : pw.FontWeight.normal)),
        ],
      ),
    );
  }

  Future<void> _exportJpg({bool share = false}) async {
    final totals = _totals;
    if (totals == null) {
      setState(() => _error = 'JPG তৈরির আগে ইনভয়েসের সব তথ্য সঠিকভাবে পূরণ করুন।');
      return;
    }
    setState(() => _busy = true);
    try {
      final pngBytes = await _screenshot.captureFromWidget(
        InheritedTheme.captureAll(
          context,
          Material(
            color: Colors.white,
            child: SizedBox(width: 794, child: _invoicePreview(totals)),
          ),
        ),
        pixelRatio: 2,
      );
      final decoded = img.decodeImage(pngBytes);
      if (decoded == null) throw Exception('ইনভয়েস ছবিটি পড়া যায়নি।');
      final jpgBytes = Uint8List.fromList(img.encodeJpg(decoded, quality: 92));
      if (share) {
        await Share.shareXFiles(
          [XFile.fromData(jpgBytes, mimeType: 'image/jpeg', name: 'medistock_invoice.jpg')],
          subject: 'MediStock Supplier Invoice',
          text: 'Supplier Invoice',
        );
      } else {
        await FileSaver.instance.saveToDownloads(
          name: 'medistock_invoice',
          bytes: jpgBytes,
          fileExtension: 'jpg',
          mimeType: MimeType.jpeg,
        );
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('JPG ডাউনলোড শুরু হয়েছে।')),
          );
        }
      }
    } catch (e) {
      if (mounted) setState(() => _error = 'JPG তৈরি করা যায়নি: $e');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Widget _invoicePreview(SupplierInvoiceTotals totals) {
    return Container(
      color: Colors.white,
      padding: const EdgeInsets.all(28),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          const Text('MEDISTOCK - SUPPLIER INVOICE',
              style: TextStyle(fontSize: 22, fontWeight: FontWeight.bold, color: Color(0xFF102A43))),
          const SizedBox(height: 12),
          Text('Supplier: ${_supplier.text.trim()}'),
          Text('Invoice No: ${_invoiceNumber.text.trim()}'),
          const SizedBox(height: 18),
          const Divider(),
          const Row(children: [
            Expanded(flex: 4, child: Text('Product', style: TextStyle(fontWeight: FontWeight.bold))),
            Expanded(child: Text('Qty', textAlign: TextAlign.end)),
            Expanded(flex: 2, child: Text('Total TP', textAlign: TextAlign.end)),
          ]),
          const Divider(),
          for (final line in _lines)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 5),
              child: Row(children: [
                Expanded(flex: 4, child: Text(line.name.text.trim())),
                Expanded(child: Text(line.quantity.text.trim(), textAlign: TextAlign.end)),
                Expanded(flex: 2, child: Text(SupplierInvoiceTotals.formatPaisa(_lineTotal(line)!), textAlign: TextAlign.end)),
              ]),
            ),
          const Divider(),
          _previewTotal('Total TP', totals.totalTpPaisa),
          _previewTotal('Company Payable', totals.companyPayablePaisa),
          _previewTotal('Tax (5%)', totals.vatPaisa),
          _previewTotal('MediStock Payable', totals.medistockPayablePaisa, bold: true),
        ],
      ),
    );
  }

  Widget _previewTotal(String label, int value, {bool bold = false}) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 5),
      child: Row(children: [
        Expanded(child: Text(label, style: TextStyle(fontWeight: bold ? FontWeight.bold : FontWeight.normal))),
        Text(_money(value), style: TextStyle(fontWeight: bold ? FontWeight.bold : FontWeight.normal)),
      ]),
    );
  }

  Widget _field(TextEditingController controller, String label, {bool decimal = false}) {
    return TextField(
      controller: controller,
      onChanged: (_) => _refresh(),
      keyboardType: decimal ? const TextInputType.numberWithOptions(decimal: true) : TextInputType.text,
      decoration: InputDecoration(labelText: label, border: const OutlineInputBorder(), isDense: true),
    );
  }

  @override
  Widget build(BuildContext context) {
    final totals = _totals;
    return Scaffold(
      appBar: AppBar(title: const Text('Supplier Invoice')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          _invoiceUploadBox(),
          const SizedBox(height: 16),
          _field(_supplier, 'Supplier Name'),
          const SizedBox(height: 10),
          _field(_invoiceNumber, 'Invoice Number'),
          const SizedBox(height: 18),
          const Text('পণ্যের বিবরণ', style: TextStyle(fontSize: 17, fontWeight: FontWeight.bold)),
          const SizedBox(height: 10),
          for (var i = 0; i < _lines.length; i++)
            Card(
              child: Padding(
                padding: const EdgeInsets.all(12),
                child: Column(children: [
                  _field(_lines[i].name, 'Product Name'),
                  const SizedBox(height: 8),
                  Row(children: [
                    Expanded(child: _field(_lines[i].quantity, 'Quantity')),
                    const SizedBox(width: 8),
                    Expanded(child: _field(_lines[i].unitTp, 'Unit TP (BDT)', decimal: true)),
                  ]),
                  if (_lines.length > 1)
                    Align(
                      alignment: Alignment.centerRight,
                      child: TextButton.icon(
                        onPressed: () {
                          setState(() {
                            _lines.removeAt(i).dispose();
                          });
                        },
                        icon: const Icon(Icons.delete_outline),
                        label: const Text('Remove'),
                      ),
                    ),
                ]),
              ),
            ),
          OutlinedButton.icon(
            onPressed: () => setState(() => _lines.add(_InvoiceLine())),
            icon: const Icon(Icons.add),
            label: const Text('আরও পণ্য যোগ করুন'),
          ),
          const SizedBox(height: 12),
          _field(_companyPayable, 'Company Payable (BDT)', decimal: true),
          const SizedBox(height: 14),
          if (totals != null) ...[
            _previewTotal('Total TP', totals.totalTpPaisa),
            _previewTotal('Tax (5%)', totals.vatPaisa),
            _previewTotal('Company Payable', totals.companyPayablePaisa),
            _previewTotal('MediStock Payable', totals.medistockPayablePaisa, bold: true),
            Text(
              totals.reconciles ? 'হিসাব মিলেছে ✓' : 'হিসাব মেলেনি',
              style: TextStyle(color: totals.reconciles ? Colors.green : Colors.red, fontWeight: FontWeight.bold),
            ),
          ],
          if (_error != null) Padding(
            padding: const EdgeInsets.only(top: 10),
            child: Text(_error!, style: const TextStyle(color: Colors.red)),
          ),
          const SizedBox(height: 16),
          Wrap(spacing: 10, runSpacing: 10, children: [
            FilledButton.icon(
              onPressed: _busy ? null : _exportPdf,
              icon: const Icon(Icons.picture_as_pdf),
              label: const Text('PDF ডাউনলোড'),
            ),
            OutlinedButton.icon(
              onPressed: _busy ? null : _exportJpg,
              icon: const Icon(Icons.image_outlined),
              label: const Text('JPG ডাউনলোড'),
            ),
            FilledButton.tonalIcon(
              onPressed: _busy ? null : () => _exportPdf(share: true),
              icon: const Icon(Icons.share),
              label: const Text('PDF WhatsApp-এ শেয়ার'),
            ),
            OutlinedButton.icon(
              onPressed: _busy ? null : () => _exportJpg(share: true),
              icon: const Icon(Icons.share_outlined),
              label: const Text('JPG WhatsApp-এ শেয়ার'),
            ),
          ]),
          if (_busy) const Padding(
            padding: EdgeInsets.all(12),
            child: Center(child: CircularProgressIndicator()),
          ),
          const SizedBox(height: 12),
          const Text('মুদ্রার হিসাব integer paisa-তে করা হয়; float/double ব্যবহার করা হয় না। Tax একবারই চূড়ান্ত ২ দশমিক স্থানে round করা হয়।',
              style: TextStyle(fontSize: 11, color: Color(0xFF627D98))),
        ],
      ),
    );
  }
}
,
    );
    for (final rawLine in text.split(RegExp(r'[\\r\\n]+'))) {
      final line = rawLine.trim();
      if (line.isEmpty ||
          RegExp(r'total|subtotal|payable|discount|vat|tax|invoice|amount',
                  caseSensitive: false).hasMatch(line)) {
        continue;
      }
      final match = rowPattern.firstMatch(line);
      if (match == null) continue;
      final name = match.group(1)!.trim();
      final qty = int.tryParse(match.group(2)!);
      final unitPaisa = _tryParsePaisa(match.group(3)!);
      final totalPaisa = _tryParsePaisa(match.group(4)!);
      if (name.isEmpty || qty == null || qty <= 0 ||
          unitPaisa == null || totalPaisa == null) continue;
      // Only accept rows whose printed quantity × unit price matches the printed total.
      if ((qty * unitPaisa - totalPaisa).abs() > 1) continue;
      final item = _InvoiceLine();
      item.name.text = name;
      item.quantity.text = qty.toString();
      item.unitTp.text = SupplierInvoiceTotals.formatPaisa(unitPaisa);
      detectedLines.add(item);
    }

    setState(() {
      if (supplierMatch != null) _supplier.text = supplierMatch.group(1)!.trim();
      if (invoiceMatch != null) _invoiceNumber.text = invoiceMatch.group(1)!.trim();
      if (payableMatch != null) _companyPayable.text = payableMatch.group(1)!.replaceAll(',', '');
      if (detectedLines.isNotEmpty) {
        for (final line in _lines) {
          line.dispose();
        }
        _lines
          ..clear()
          ..addAll(detectedLines);
      }
      _error = null;
    });
  }

  Widget _invoiceUploadBox() {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: const Color(0xFFF7FBFC),
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: const Color(0xFFB8D9DC), width: 1.2),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(children: [
            const Icon(Icons.document_scanner_outlined, color: Color(0xFF087F8C)),
            const SizedBox(width: 9),
            const Expanded(child: Text('বিলের ছবি / PDF আপলোড',
                style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800,
                    color: Color(0xFF102A43)))),
            const SizedBox(width: 4),
            OutlinedButton.icon(
              onPressed: !_busy && _sourceFiles.any((file) =>
                      ['jpg', 'jpeg', 'png'].contains(file.extension?.toLowerCase()))
                  ? _analyzeInvoiceImages
                  : null,
              icon: const Icon(Icons.visibility_outlined, size: 14),
              label: const Text('আবিরের চোখে দেখা',
                  style: TextStyle(fontSize: 10, fontWeight: FontWeight.w700)),
              style: OutlinedButton.styleFrom(
                foregroundColor: const Color(0xFF087F8C),
                padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 7),
                minimumSize: const Size(0, 32),
                visualDensity: VisualDensity.compact,
                tapTargetSize: MaterialTapTargetSize.shrinkWrap,
              ),
            ),
          ]),
          const SizedBox(height: 6),
          const Text(
            'ক্যামেরায় বিলের ছবি তুলুন অথবা ফোন/কম্পিউটার থেকে PDF বা ছবি নির্বাচন করুন।',
            style: TextStyle(fontSize: 12, height: 1.45, color: Color(0xFF627D98)),
          ),
          const SizedBox(height: 14),
          Row(children: [
            Expanded(
              child: FilledButton.icon(
                onPressed: _busy ? null : _takeInvoicePhoto,
                icon: const Icon(Icons.camera_alt_rounded),
                label: const Text('ক্যামেরা'),
                style: FilledButton.styleFrom(
                  backgroundColor: const Color(0xFF087F8C),
                  padding: const EdgeInsets.symmetric(vertical: 13),
                ),
              ),
            ),
            const SizedBox(width: 9),
            Expanded(
              child: OutlinedButton.icon(
                onPressed: _busy ? null : _pickInvoiceFiles,
                icon: const Icon(Icons.folder_open_rounded),
                label: const Text('ছবি / PDF'),
                style: OutlinedButton.styleFrom(
                  padding: const EdgeInsets.symmetric(vertical: 13),
                ),
              ),
            ),
          ]),
          if (_sourceFiles.isNotEmpty) ...[
            const SizedBox(height: 14),
            Text('নির্বাচিত ফাইল • ${_sourceFiles.length}টি',
                style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700)),
            const SizedBox(height: 8),
            for (var i = 0; i < _sourceFiles.length; i++)
              Container(
                margin: const EdgeInsets.only(bottom: 7),
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(11),
                  border: Border.all(color: const Color(0xFFE3EAF0)),
                ),
                child: Row(children: [
                  if (_sourceFiles[i].extension?.toLowerCase() == 'pdf')
                    const Icon(Icons.picture_as_pdf_rounded,
                        color: Color(0xFFC2413B), size: 30)
                  else
                    ClipRRect(
                      borderRadius: BorderRadius.circular(6),
                      child: Image.memory(
                        _sourceFiles[i].bytes!,
                        width: 42, height: 42, fit: BoxFit.cover,
                      ),
                    ),
                  const SizedBox(width: 10),
                  Expanded(child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(_sourceFiles[i].name,
                          maxLines: 1, overflow: TextOverflow.ellipsis,
                          style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600)),
                      Text('${(_sourceFiles[i].size / 1024).toStringAsFixed(0)} KB',
                          style: const TextStyle(fontSize: 10, color: Color(0xFF829AB1))),
                    ],
                  )),
                  IconButton(
                    tooltip: 'ফাইল বাদ দিন',
                    onPressed: _busy ? null : () => _removeSourceFile(i),
                    icon: const Icon(Icons.close_rounded, size: 19),
                  ),
                ]),
              ),
          ],
          const SizedBox(height: 5),
          const Text(
            'পরিষ্কার, সোজা ও সম্পূর্ণ বিলের ছবি দিন। একাধিক পৃষ্ঠা আলাদা ফাইল হিসেবে যোগ করুন।',
            style: TextStyle(fontSize: 10, color: Color(0xFF829AB1)),
          ),
        ],
      ),
    );
  }

  int? _lineTotal(_InvoiceLine line) {
    final qty = int.tryParse(line.quantity.text.trim());
    final unit = _tryParsePaisa(line.unitTp.text);
    if (qty == null || qty <= 0 || unit == null || unit < 0) return null;
    return qty * unit;
  }

  int? _tryParsePaisa(String value) {
    try {
      return SupplierInvoiceTotals.parsePaisa(value);
    } on FormatException {
      return null;
    }
  }

  int get _totalTpPaisa => _lines.fold<int>(
        0,
        (sum, line) => sum + (_lineTotal(line) ?? 0),
      );

  SupplierInvoiceTotals? get _totals {
    final payable = _tryParsePaisa(_companyPayable.text);
    if (payable == null || _lines.any((line) => _lineTotal(line) == null)) {
      return null;
    }
    try {
      return SupplierInvoiceTotals.calculate(
        totalTpPaisa: _totalTpPaisa,
        companyPayablePaisa: payable,
      );
    } on ArgumentError {
      return null;
    }
  }

  String _money(int value) => 'BDT ${SupplierInvoiceTotals.formatPaisa(value)}';

  void _refresh() => setState(() => _error = null);

  Future<void> _exportPdf({bool share = false}) async {
    final totals = _totals;
    if (totals == null) {
      setState(() => _error = 'সকল পণ্যের নাম, পরিমাণ, TP এবং Company Payable সঠিকভাবে দিন।');
      return;
    }
    setState(() => _busy = true);
    try {
      final doc = pw.Document();
      doc.addPage(
        pw.Page(
          pageFormat: PdfPageFormat.a4,
          margin: const pw.EdgeInsets.all(32),
          build: (context) => pw.Column(
            crossAxisAlignment: pw.CrossAxisAlignment.start,
            children: [
              pw.Text('MEDISTOCK - SUPPLIER INVOICE',
                  style: pw.TextStyle(fontSize: 18, fontWeight: pw.FontWeight.bold)),
              pw.SizedBox(height: 14),
              pw.Text('Supplier: ${_supplier.text.trim()}'),
              pw.Text('Invoice No: ${_invoiceNumber.text.trim()}'),
              pw.SizedBox(height: 20),
              pw.TableHelper.fromTextArray(
                headers: ['Product', 'Qty', 'Unit TP (BDT)', 'Total TP (BDT)'],
                data: _lines.map((line) => [
                  line.name.text.trim(),
                  line.quantity.text.trim(),
                  line.unitTp.text.trim(),
                  SupplierInvoiceTotals.formatPaisa(_lineTotal(line)!),
                ]).toList(),
                headerStyle: pw.TextStyle(fontWeight: pw.FontWeight.bold),
                cellStyle: const pw.TextStyle(fontSize: 9),
              ),
              pw.Spacer(),
              pw.Divider(),
              _pdfTotal('Total TP', _money(totals.totalTpPaisa)),
              _pdfTotal('Company Payable', _money(totals.companyPayablePaisa)),
              _pdfTotal('Tax (5%)', _money(totals.vatPaisa)),
              _pdfTotal('MediStock Payable', _money(totals.medistockPayablePaisa), bold: true),
              pw.SizedBox(height: 8),
              pw.Text('Reconciliation: Tax + MediStock Payable = Company Payable',
                  style: const pw.TextStyle(fontSize: 8)),
            ],
          ),
        ),
      );
      final pdfBytes = await doc.save();
      if (share) {
        await Share.shareXFiles(
          [XFile.fromData(pdfBytes, mimeType: 'application/pdf', name: 'medistock_invoice.pdf')],
          subject: 'MediStock Supplier Invoice',
          text: 'Supplier Invoice',
        );
      } else {
        await FileSaver.instance.saveToDownloads(
          name: 'medistock_invoice',
          bytes: pdfBytes,
          fileExtension: 'pdf',
          mimeType: MimeType.pdf,
        );
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('PDF ডাউনলোড শুরু হয়েছে।')),
          );
        }
      }
    } catch (e) {
      if (mounted) setState(() => _error = 'PDF তৈরি করা যায়নি: $e');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  pw.Widget _pdfTotal(String label, String value, {bool bold = false}) {
    return pw.Padding(
      padding: const pw.EdgeInsets.symmetric(vertical: 4),
      child: pw.Row(
        mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
        children: [
          pw.Text(label, style: pw.TextStyle(fontWeight: bold ? pw.FontWeight.bold : pw.FontWeight.normal)),
          pw.Text(value, style: pw.TextStyle(fontWeight: bold ? pw.FontWeight.bold : pw.FontWeight.normal)),
        ],
      ),
    );
  }

  Future<void> _exportJpg({bool share = false}) async {
    final totals = _totals;
    if (totals == null) {
      setState(() => _error = 'JPG তৈরির আগে ইনভয়েসের সব তথ্য সঠিকভাবে পূরণ করুন।');
      return;
    }
    setState(() => _busy = true);
    try {
      final pngBytes = await _screenshot.captureFromWidget(
        InheritedTheme.captureAll(
          context,
          Material(
            color: Colors.white,
            child: SizedBox(width: 794, child: _invoicePreview(totals)),
          ),
        ),
        pixelRatio: 2,
      );
      final decoded = img.decodeImage(pngBytes);
      if (decoded == null) throw Exception('ইনভয়েস ছবিটি পড়া যায়নি।');
      final jpgBytes = Uint8List.fromList(img.encodeJpg(decoded, quality: 92));
      if (share) {
        await Share.shareXFiles(
          [XFile.fromData(jpgBytes, mimeType: 'image/jpeg', name: 'medistock_invoice.jpg')],
          subject: 'MediStock Supplier Invoice',
          text: 'Supplier Invoice',
        );
      } else {
        await FileSaver.instance.saveToDownloads(
          name: 'medistock_invoice',
          bytes: jpgBytes,
          fileExtension: 'jpg',
          mimeType: MimeType.jpeg,
        );
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('JPG ডাউনলোড শুরু হয়েছে।')),
          );
        }
      }
    } catch (e) {
      if (mounted) setState(() => _error = 'JPG তৈরি করা যায়নি: $e');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Widget _invoicePreview(SupplierInvoiceTotals totals) {
    return Container(
      color: Colors.white,
      padding: const EdgeInsets.all(28),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          const Text('MEDISTOCK - SUPPLIER INVOICE',
              style: TextStyle(fontSize: 22, fontWeight: FontWeight.bold, color: Color(0xFF102A43))),
          const SizedBox(height: 12),
          Text('Supplier: ${_supplier.text.trim()}'),
          Text('Invoice No: ${_invoiceNumber.text.trim()}'),
          const SizedBox(height: 18),
          const Divider(),
          const Row(children: [
            Expanded(flex: 4, child: Text('Product', style: TextStyle(fontWeight: FontWeight.bold))),
            Expanded(child: Text('Qty', textAlign: TextAlign.end)),
            Expanded(flex: 2, child: Text('Total TP', textAlign: TextAlign.end)),
          ]),
          const Divider(),
          for (final line in _lines)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 5),
              child: Row(children: [
                Expanded(flex: 4, child: Text(line.name.text.trim())),
                Expanded(child: Text(line.quantity.text.trim(), textAlign: TextAlign.end)),
                Expanded(flex: 2, child: Text(SupplierInvoiceTotals.formatPaisa(_lineTotal(line)!), textAlign: TextAlign.end)),
              ]),
            ),
          const Divider(),
          _previewTotal('Total TP', totals.totalTpPaisa),
          _previewTotal('Company Payable', totals.companyPayablePaisa),
          _previewTotal('Tax (5%)', totals.vatPaisa),
          _previewTotal('MediStock Payable', totals.medistockPayablePaisa, bold: true),
        ],
      ),
    );
  }

  Widget _previewTotal(String label, int value, {bool bold = false}) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 5),
      child: Row(children: [
        Expanded(child: Text(label, style: TextStyle(fontWeight: bold ? FontWeight.bold : FontWeight.normal))),
        Text(_money(value), style: TextStyle(fontWeight: bold ? FontWeight.bold : FontWeight.normal)),
      ]),
    );
  }

  Widget _field(TextEditingController controller, String label, {bool decimal = false}) {
    return TextField(
      controller: controller,
      onChanged: (_) => _refresh(),
      keyboardType: decimal ? const TextInputType.numberWithOptions(decimal: true) : TextInputType.text,
      decoration: InputDecoration(labelText: label, border: const OutlineInputBorder(), isDense: true),
    );
  }

  @override
  Widget build(BuildContext context) {
    final totals = _totals;
    return Scaffold(
      appBar: AppBar(title: const Text('Supplier Invoice')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          _invoiceUploadBox(),
          const SizedBox(height: 16),
          _field(_supplier, 'Supplier Name'),
          const SizedBox(height: 10),
          _field(_invoiceNumber, 'Invoice Number'),
          const SizedBox(height: 18),
          const Text('পণ্যের বিবরণ', style: TextStyle(fontSize: 17, fontWeight: FontWeight.bold)),
          const SizedBox(height: 10),
          for (var i = 0; i < _lines.length; i++)
            Card(
              child: Padding(
                padding: const EdgeInsets.all(12),
                child: Column(children: [
                  _field(_lines[i].name, 'Product Name'),
                  const SizedBox(height: 8),
                  Row(children: [
                    Expanded(child: _field(_lines[i].quantity, 'Quantity')),
                    const SizedBox(width: 8),
                    Expanded(child: _field(_lines[i].unitTp, 'Unit TP (BDT)', decimal: true)),
                  ]),
                  if (_lines.length > 1)
                    Align(
                      alignment: Alignment.centerRight,
                      child: TextButton.icon(
                        onPressed: () {
                          setState(() {
                            _lines.removeAt(i).dispose();
                          });
                        },
                        icon: const Icon(Icons.delete_outline),
                        label: const Text('Remove'),
                      ),
                    ),
                ]),
              ),
            ),
          OutlinedButton.icon(
            onPressed: () => setState(() => _lines.add(_InvoiceLine())),
            icon: const Icon(Icons.add),
            label: const Text('আরও পণ্য যোগ করুন'),
          ),
          const SizedBox(height: 12),
          _field(_companyPayable, 'Company Payable (BDT)', decimal: true),
          const SizedBox(height: 14),
          if (totals != null) ...[
            _previewTotal('Total TP', totals.totalTpPaisa),
            _previewTotal('Tax (5%)', totals.vatPaisa),
            _previewTotal('Company Payable', totals.companyPayablePaisa),
            _previewTotal('MediStock Payable', totals.medistockPayablePaisa, bold: true),
            Text(
              totals.reconciles ? 'হিসাব মিলেছে ✓' : 'হিসাব মেলেনি',
              style: TextStyle(color: totals.reconciles ? Colors.green : Colors.red, fontWeight: FontWeight.bold),
            ),
          ],
          if (_error != null) Padding(
            padding: const EdgeInsets.only(top: 10),
            child: Text(_error!, style: const TextStyle(color: Colors.red)),
          ),
          const SizedBox(height: 16),
          Wrap(spacing: 10, runSpacing: 10, children: [
            FilledButton.icon(
              onPressed: _busy ? null : _exportPdf,
              icon: const Icon(Icons.picture_as_pdf),
              label: const Text('PDF ডাউনলোড'),
            ),
            OutlinedButton.icon(
              onPressed: _busy ? null : _exportJpg,
              icon: const Icon(Icons.image_outlined),
              label: const Text('JPG ডাউনলোড'),
            ),
            FilledButton.tonalIcon(
              onPressed: _busy ? null : () => _exportPdf(share: true),
              icon: const Icon(Icons.share),
              label: const Text('PDF WhatsApp-এ শেয়ার'),
            ),
            OutlinedButton.icon(
              onPressed: _busy ? null : () => _exportJpg(share: true),
              icon: const Icon(Icons.share_outlined),
              label: const Text('JPG WhatsApp-এ শেয়ার'),
            ),
          ]),
          if (_busy) const Padding(
            padding: EdgeInsets.all(12),
            child: Center(child: CircularProgressIndicator()),
          ),
          const SizedBox(height: 12),
          const Text('মুদ্রার হিসাব integer paisa-তে করা হয়; float/double ব্যবহার করা হয় না। Tax একবারই চূড়ান্ত ২ দশমিক স্থানে round করা হয়।',
              style: TextStyle(fontSize: 11, color: Color(0xFF627D98))),
        ],
      ),
    );
  }
}
