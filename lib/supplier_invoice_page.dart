import 'dart:convert';
import 'dart:typed_data';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:file_picker/file_picker.dart';
import 'package:image_picker/image_picker.dart';
import 'package:image/image.dart' as img;
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:pdfx/pdfx.dart' as pdfx;
import 'package:screenshot/screenshot.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'package:file_saver/file_saver.dart';
import 'package:share_plus/share_plus.dart';

import 'supplier_invoice_totals.dart';
import 'invoice_ocr.dart';

class SupplierInvoicePage extends StatefulWidget {
  const SupplierInvoicePage({super.key});

  @override
  State<SupplierInvoicePage> createState() => _SupplierInvoicePageState();
}

class _UploadFeature extends StatelessWidget {
  final IconData icon;
  final String label;
  const _UploadFeature({required this.icon, required this.label});

  @override
  Widget build(BuildContext context) => Column(
    mainAxisSize: MainAxisSize.min,
    children: [
      Icon(icon, color: const Color(0xFFB8F3E3), size: 21),
      const SizedBox(height: 5),
      Text(label, textAlign: TextAlign.center,
        style: const TextStyle(color: Colors.white, fontSize: 9, fontWeight: FontWeight.w700)),
    ],
  );
}

class _InvoiceLine {
  _InvoiceLine()
      : name = TextEditingController(),
        genericName = TextEditingController(),
        strength = TextEditingController(),
        dosageForm = TextEditingController(),
        quantity = TextEditingController(),
        packSize = TextEditingController(),
        unitTp = TextEditingController();

  final TextEditingController name;
  final TextEditingController genericName;
  final TextEditingController strength;
  final TextEditingController dosageForm;
  final TextEditingController quantity;
  final TextEditingController packSize;
  final TextEditingController unitTp;

  void dispose() {
    name.dispose();
    genericName.dispose();
    strength.dispose();
    dosageForm.dispose();
    quantity.dispose();
    packSize.dispose();
    unitTp.dispose();
  }
}

class _SupplierInvoicePageState extends State<SupplierInvoicePage> {
  final _supplier = TextEditingController();
  final _invoiceNumber = TextEditingController();
  final _companyPayable = TextEditingController();
  final _screenshot = ScreenshotController();
  final GlobalKey _productReviewKey = GlobalKey();
  final ImagePicker _imagePicker = ImagePicker();
  final List<PlatformFile> _sourceFiles = [];
  final List<_InvoiceLine> _lines = [_InvoiceLine()];
  final List<String> _pharmaCompanyNames = [];
  bool _loadingPharmaCompanies = false;
  String? _error;
  bool _busy = false;
  String _aiStatus = '';
  String? _aiCurrentFile;
  int _aiCompletedFiles = 0;
  int _aiTotalFiles = 0;
  bool _aiWaitingForResponse = false;
  final Set<String> _aiMismatchFields = {};

  @override
  void initState() {
    super.initState();
    _loadPharmaCompanies();
  }

  Future<void> _loadPharmaCompanies() async {
    if (mounted) setState(() => _loadingPharmaCompanies = true);
    try {
      // Invoice supplier selection must include the complete pharmaceutical
      // reference list, including entries not currently published/active.
      final rows = await Supabase.instance.client
          .from('pharma_companies')
          .select('name')
          .order('display_order')
          .order('name');
      final names = rows
          .map<String>((row) => (row['name'] ?? '').toString().trim())
          .where((name) => name.isNotEmpty)
          .toSet()
          .toList();
      if (!mounted) return;
      setState(() {
        _pharmaCompanyNames
          ..clear()
          ..addAll(names);
        _loadingPharmaCompanies = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() => _loadingPharmaCompanies = false);
      _showUploadMessage('ফার্মাসিউটিক্যাল কোম্পানির তালিকা আনা যায়নি: $e');
    }
  }

  Future<void> _chooseSupplier() async {
    final searchController = TextEditingController();
    final selected = await showDialog<String>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (context, setDialogState) {
          final query = searchController.text.trim().toLowerCase();
          final matches = _pharmaCompanyNames
              .where((name) => name.toLowerCase().contains(query))
              .toList();
          return AlertDialog(
            title: const Text('Supplier নির্বাচন করুন'),
            content: SizedBox(
              width: 440,
              height: 460,
              child: Column(
                children: [
                  TextField(
                    controller: searchController,
                    autofocus: true,
                    onChanged: (_) => setDialogState(() {}),
                    decoration: InputDecoration(
                      hintText: 'কোম্পানির নাম লিখে খুঁজুন',
                      prefixIcon: const Icon(Icons.search),
                      suffixIcon: searchController.text.isEmpty
                          ? null
                          : IconButton(
                              onPressed: () {
                                searchController.clear();
                                setDialogState(() {});
                              },
                              icon: const Icon(Icons.close),
                            ),
                      border: const OutlineInputBorder(),
                    ),
                  ),
                  const SizedBox(height: 10),
                  Expanded(
                    child: ListView(
                      children: [
                        ListTile(
                          leading: const CircleAvatar(
                            backgroundColor: Color(0xFFFFF0D9),
                            child: Icon(Icons.storefront_rounded, color: Color(0xFF9A5B00)),
                          ),
                          title: const Text('Local purchases',
                              style: TextStyle(fontWeight: FontWeight.w800)),
                          subtitle: const Text('স্থানীয় দোকান / স্থানীয় ক্রয়'),
                          onTap: () => Navigator.pop(dialogContext, 'Local purchases'),
                        ),
                        const Divider(height: 1),
                        if (_loadingPharmaCompanies)
                          const Padding(
                            padding: EdgeInsets.all(22),
                            child: Center(child: CircularProgressIndicator()),
                          )
                        else if (matches.isEmpty)
                          const Padding(
                            padding: EdgeInsets.all(20),
                            child: Text('কোনো কোম্পানির নাম পাওয়া যায়নি।'),
                          )
                        else
                          for (final name in matches)
                            ListTile(
                              dense: true,
                              leading: const Icon(Icons.business_rounded,
                                  color: Color(0xFF087F8C), size: 20),
                              title: Text(name),
                              onTap: () => Navigator.pop(dialogContext, name),
                            ),
                      ],
                    ),
                  ),
                  Align(
                    alignment: Alignment.centerLeft,
                    child: Text(
                      '${_pharmaCompanyNames.length}টি কোম্পানি তালিকাভুক্ত',
                      style: const TextStyle(fontSize: 11, color: Color(0xFF627D98)),
                    ),
                  ),
                ],
              ),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(dialogContext),
                child: const Text('বন্ধ করুন'),
              ),
            ],
          );
        },
      ),
    );
    searchController.dispose();
    if (selected != null && mounted) {
      setState(() {
        _supplier.text = selected;
        _error = null;
      });
    }
  }

  Widget _supplierSelector() {
    return InkWell(
      onTap: _chooseSupplier,
      borderRadius: BorderRadius.circular(10),
      child: InputDecorator(
        decoration: InputDecoration(
          labelText: 'Supplier Name',
          hintText: 'কোম্পানি নির্বাচন করতে চাপ দিন',
          border: const OutlineInputBorder(),
          enabledBorder: const OutlineInputBorder(
            borderSide: BorderSide(color: Color(0xFFCBD5E1)),
          ),
          suffixIcon: Icon(
            _loadingPharmaCompanies ? Icons.hourglass_top_rounded : Icons.search_rounded,
            color: const Color(0xFF087F8C),
          ),
          isDense: true,
        ),
        child: Text(
          _supplier.text.isEmpty ? 'কোম্পানি / Local purchases নির্বাচন করুন' : _supplier.text,
          style: TextStyle(
            color: _supplier.text.isEmpty ? const Color(0xFF829AB1) : const Color(0xFF102A43),
            fontWeight: _supplier.text.isEmpty ? FontWeight.normal : FontWeight.w700,
          ),
        ),
      ),
    );
  }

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
        allowedExtensions: ['pdf', 'jpg', 'jpeg', 'png', 'webp'],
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
    final documents = _sourceFiles.where((file) =>
        ['pdf', 'jpg', 'jpeg', 'png', 'webp'].contains(file.extension?.toLowerCase())).toList();
    if (documents.isEmpty) {
      _showUploadMessage('আগে একটি বিলের PDF বা ছবি আপলোড করুন।');
      return;
    }

    setState(() {
      _busy = true;
      _error = null;
      _aiStatus = 'ডিভাইসের OCR ইঞ্জিন প্রস্তুত হচ্ছে…';
      _aiCurrentFile = null;
      _aiCompletedFiles = 0;
      _aiTotalFiles = documents.length;
      _aiWaitingForResponse = false;
    });

    final results = <Map<String, dynamic>>[];
    final recognizedDocuments = <String>[];
    try {
      for (var fileIndex = 0; fileIndex < documents.length; fileIndex++) {
        final file = documents[fileIndex];
        final bytes = file.bytes;
        if (bytes == null || bytes.isEmpty) continue;
        if (bytes.length > 20 * 1024 * 1024) {
          throw Exception('${file.name}: ফাইলটি ২০ MB-এর বেশি। ছোট PDF/ছবি দিন।');
        }

        if (mounted) {
          setState(() {
            _aiCurrentFile = file.name;
            _aiStatus = file.extension?.toLowerCase() == 'pdf'
                ? 'এই PDF-এর প্রতিটি পৃষ্ঠা ডিভাইসেই render করে OCR করা হচ্ছে…'
                : 'এই ছবির লেখা ডিভাইসেই OCR করা হচ্ছে…';
            _aiWaitingForResponse = true;
          });
        }

        final pageTexts = <String>[];
        if (file.extension?.toLowerCase() == 'pdf') {
          pdfx.PdfDocument? document;
          try {
            document = await pdfx.PdfDocument.openData(bytes);
            for (var pageNumber = 1; pageNumber <= document.pagesCount; pageNumber++) {
              if (!mounted) return;
              final pdfPage = await document.getPage(pageNumber);
              try {
                const maxDimension = 1800.0;
                final pageWidth = (pdfPage.width as num).toDouble();
                final pageHeight = (pdfPage.height as num).toDouble();
                final scale = maxDimension / math.max<double>(pageWidth, pageHeight);
                final rendered = await pdfPage.render(
                  width: math.max<double>(1, pageWidth * scale),
                  height: math.max<double>(1, pageHeight * scale),
                  format: pdfx.PdfPageImageFormat.png,
                );
                final pageBytes = rendered?.bytes;
                if (pageBytes == null || pageBytes.isEmpty) {
                  throw Exception('${file.name}: PDF-এর ${pageNumber} নম্বর পৃষ্ঠা render করা যায়নি।');
                }
                final pageText = await readInvoiceTextFromBytes(pageBytes);
                pageTexts.add('--- PAGE $pageNumber ---\n$pageText');
              } finally {
                await pdfPage.close();
              }
              if (mounted) {
                setState(() {
                  _aiStatus = '${file.name}: PDF পৃষ্ঠা $pageNumber / ${document!.pagesCount} OCR সম্পন্ন…';
                });
              }
            }
          } finally {
            await document?.close();
          }
        } else {
          final text = await readInvoiceTextFromBytes(bytes);
          pageTexts.add(text);
        }

        final fullText = pageTexts.join('\n\n').trim();
        if (fullText.isEmpty) {
          throw Exception('${file.name}: OCR কোনো লেখা শনাক্ত করতে পারেনি। পরিষ্কার ও সোজা ছবি দিয়ে আবার চেষ্টা করুন।');
        }
        recognizedDocuments.add('===== ${file.name} =====\n$fullText');
        results.add(_buildOcrInvoiceResult(fullText, file.name));

        if (mounted) {
          setState(() {
            _aiWaitingForResponse = false;
            _aiCompletedFiles = fileIndex + 1;
            _aiStatus = '${file.name}: OCR সম্পন্ন। পরের ফাইল থাকলে সেটি পড়া হচ্ছে…';
          });
        }
      }

      if (!mounted) return;
      if (results.isEmpty) throw Exception('কোনো ফাইল থেকে OCR লেখা পাওয়া যায়নি.');
      setState(() {
        _aiStatus = 'OCR সম্পন্ন। শনাক্ত তথ্য যাচাইয়ের জন্য প্রস্তুত।';
        _aiCurrentFile = null;
        _aiWaitingForResponse = false;
        _busy = false;
      });
      _applyVisionResults(results);

      final rawText = recognizedDocuments.join('\n\n');
      final invoiceLines = rawText.split(RegExp(r'\r?\n'));
      await showDialog<void>(
        context: context,
        builder: (dialogContext) => AlertDialog(
          title: const Text('ইনভয়েস অনুযায়ী OCR তথ্য'),
          content: SizedBox(
            width: 900,
            height: MediaQuery.of(dialogContext).size.height * 0.68,
            child: DecoratedBox(
              decoration: BoxDecoration(
                color: const Color(0xFFF8FAFC),
                border: Border.all(color: const Color(0xFFCBD5E1)),
                borderRadius: BorderRadius.circular(8),
              ),
              child: ListView.separated(
                padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 10),
                itemCount: invoiceLines.length,
                separatorBuilder: (_, __) => const Divider(
                  height: 1,
                  thickness: 0.6,
                  color: Color(0xFFE2E8F0),
                ),
                itemBuilder: (context, index) {
                  final line = invoiceLines[index];
                  final isDocumentTitle = line.startsWith('=====') ||
                      line.startsWith('--- PAGE');
                  return Container(
                    width: double.infinity,
                    padding: EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: line.trim().isEmpty ? 5 : 9,
                    ),
                    color: isDocumentTitle ? const Color(0xFFE8F1F8) : Colors.transparent,
                    child: SelectableText(
                      line.isEmpty ? ' ' : line,
                      style: TextStyle(
                        fontSize: isDocumentTitle ? 14 : 15,
                        height: 1.45,
                        fontWeight: isDocumentTitle ? FontWeight.w700 : FontWeight.w400,
                        color: const Color(0xFF172B4D),
                      ),
                    ),
                  );
                },
              ),
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogContext),
              child: const Text('তথ্য যাচাই করব'),
            ),
          ],
        ),
      );
      if (mounted && _productReviewKey.currentContext != null) {
        await Scrollable.ensureVisible(
          _productReviewKey.currentContext!,
          duration: const Duration(milliseconds: 450),
          curve: Curves.easeInOut,
          alignment: 0.08,
        );
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _busy = false;
          _aiStatus = 'OCR বিশ্লেষণ থেমে গেছে: ${e.toString()}';
          _aiCurrentFile = null;
          _aiWaitingForResponse = false;
        });
        _showUploadMessage('OCR বিশ্লেষণ ব্যর্থ: ${e.toString()}');
      }
    }
  }

  Map<String, dynamic> _buildOcrInvoiceResult(String text, String fileName) {
    String? capture(RegExp pattern) => pattern.firstMatch(text)?.group(1)?.trim();

    final supplier = capture(RegExp(
      r'(?:supplier|vendor|company name|party name)\s*[:\-]\s*([^\r\n]+)',
      caseSensitive: false,
    ));
    final invoiceNumber = capture(RegExp(
      r'(?:invoice|inv)\s*(?:no\.?|number|#)\s*[:#\-]?\s*([A-Z0-9\-/]+)',
      caseSensitive: false,
    ));
    final payable = capture(RegExp(
      r'(?:company\s*payable|net\s*payable|amount\s*payable|grand\s*total|invoice\s*total)\s*[:\-]?\s*(?:bdt|tk\.?|৳)?\s*([0-9,]+(?:\.[0-9]{1,2})?)',
      caseSensitive: false,
    ));

    // Only map quantity/TP/amount into financial fields when the invoice's
    // own column headings identify those meanings. OCR must never infer pack
    // size or reinterpret a generic quantity as box quantity.
    final hasBoxQuantityColumn = RegExp(
      r'(?:(?:box|pack|carton)\s*(?:qty|quantity)|(?:qty|quantity)\s*(?:of\s*)?(?:box|pack|carton))',
      caseSensitive: false,
    ).hasMatch(text);
    final hasTpColumn = RegExp(r'\bTP\b|trade\s*price', caseSensitive: false).hasMatch(text);
    final hasAmountColumn = RegExp(r'line\s*(?:total|amount)|amount|total', caseSensitive: false).hasMatch(text);

    final items = <Map<String, dynamic>>[];
    for (final rawLine in text.split(RegExp(r'[\r\n]+'))) {
      final line = rawLine.trim();
      if (line.isEmpty ||
          RegExp(r'total|subtotal|payable|discount|vat|tax|invoice|amount|page',
                  caseSensitive: false).hasMatch(line)) {
        continue;
      }

      final match = RegExp(
        r'^(.+?)\s+([0-9,]+)\s+([0-9,]+(?:\.[0-9]{1,2})?)\s+([0-9,]+(?:\.[0-9]{1,2})?)$',
      ).firstMatch(line);
      if (match == null || !hasTpColumn || !hasAmountColumn) continue;

      final itemName = match.group(1)!.trim();
      final quantityText = match.group(2)!.replaceAll(',', '');
      final quantity = int.tryParse(quantityText);
      final tpText = match.group(3)!.replaceAll(',', '');
      final totalText = match.group(4)!.replaceAll(',', '');
      final tpPaisa = _tryParsePaisa(tpText);
      final totalPaisa = _tryParsePaisa(totalText);
      if (itemName.isEmpty || quantity == null || quantity <= 0 ||
          tpPaisa == null || totalPaisa == null) continue;
      if ((quantity * tpPaisa - totalPaisa).abs() > 1) continue;

      final uncertain = <String>['generic_name', 'strength', 'dosage_form', 'pieces_per_box'];
      if (!hasBoxQuantityColumn) uncertain.add('box_quantity');
      items.add({
        'item_name': itemName,
        'brand_name': itemName,
        'generic_name': null,
        'strength': null,
        'dosage_form': null,
        'box_quantity': hasBoxQuantityColumn ? quantity.toString() : null,
        'pieces_per_box': null,
        'unit_tp_bdt': tpText,
        'line_total_bdt': totalText,
        'confidence': 0.55,
        'uncertain_fields': uncertain,
      });
    }

    return {
      'supplier_name': supplier,
      'invoice_number': invoiceNumber,
      'company_payable_bdt': payable?.replaceAll(',', ''),
      'items': items,
      'visual_description': 'On-device OCR text extraction from $fileName',
      'overall_confidence': items.isEmpty ? 0.25 : 0.55,
      'review_notes_bn': items.isEmpty
          ? 'OCR লেখা পাওয়া গেছে, তবে invoice column heading ও সংখ্যা নির্ভরযোগ্যভাবে মেলেনি। OCR লেখা দেখে হাতে তথ্য পূরণ করুন।'
          : 'OCR থেকে প্রাথমিক তথ্য শনাক্ত হয়েছে। Pieces per Box এবং অন্য অনুপস্থিত তথ্য অনুমান করা হয়নি; সব তথ্য যাচাই করুন।',
    };
  }

  Widget _aiProgressPanel() {
    if (_aiStatus.isEmpty) return const SizedBox.shrink();
    final failed = _aiStatus.startsWith('OCR বিশ্লেষণ থেমে গেছে:');
    final complete = _aiStatus.startsWith('OCR সম্পন্ন') || _aiStatus.startsWith('বিশ্লেষণ সম্পন্ন') || _aiStatus.startsWith('AI যাচাই সম্পন্ন');
    final statusColor = failed
        ? const Color(0xFFB42318)
        : complete
            ? const Color(0xFF16803C)
            : const Color(0xFF087F8C);
    return Container(
      margin: const EdgeInsets.only(top: 12),
      padding: const EdgeInsets.all(13),
      decoration: BoxDecoration(
        color: failed
            ? const Color(0xFFFFF1F0)
            : complete
                ? const Color(0xFFECFDF3)
                : const Color(0xFFEAF7FA),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: statusColor.withValues(alpha: 0.35)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(children: [
            Icon(
              failed ? Icons.error_outline : complete ? Icons.check_circle_outline : Icons.auto_awesome,
              color: statusColor,
            ),
            const SizedBox(width: 8),
            const Expanded(
              child: Text('MediStock On-device OCR',
                  style: TextStyle(fontWeight: FontWeight.w800, fontSize: 14)),
            ),
            Text('On-device OCR',
                style: TextStyle(fontSize: 10, color: statusColor, fontWeight: FontWeight.w700)),
          ]),
          const SizedBox(height: 8),
          Text(_aiStatus,
              style: TextStyle(fontSize: 12, height: 1.45, color: statusColor)),
          if (_busy && _aiTotalFiles > 0) ...[
            const SizedBox(height: 10),
            LinearProgressIndicator(
              value: _aiWaitingForResponse || _aiTotalFiles == 0 ? null : _aiCompletedFiles / _aiTotalFiles,
              minHeight: 6,
              borderRadius: BorderRadius.circular(8),
              backgroundColor: Colors.white,
              color: statusColor,
            ),
            const SizedBox(height: 6),
            Text(
              'সম্পন্ন: $_aiCompletedFiles / $_aiTotalFilesটি ফাইল'
              '${_aiCurrentFile == null ? '' : ' • $_aiCurrentFile'}',
              style: const TextStyle(fontSize: 10, color: Color(0xFF486581)),
            ),
          ],
          if (failed) ...[
            const SizedBox(height: 8),
            const Text('আপনার দেওয়া তথ্য মুছে ফেলা হয়নি। সমস্যা ঠিক করে আবার বিশ্লেষণ চালাতে পারবেন।',
                style: TextStyle(fontSize: 11, color: Color(0xFF7A271A))),
          ],
        ],
      ),
    );
  }

  void _applyVisionResults(List<Map<String, dynamic>> results) {
    // Fill only empty fields from the visual analysis. Never overwrite values
    // already entered by the admin; mismatches remain highlighted for review.
    final detectedItems = <Map<String, dynamic>>[];
    String? supplierName;
    String? invoiceNumber;
    String? companyPayable;
    for (final result in results) {
      supplierName ??= result['supplier_name']?.toString();
      invoiceNumber ??= result['invoice_number']?.toString();
      companyPayable ??= result['company_payable_bdt']?.toString();
      final items = result['items'];
      if (items is List) {
        for (final item in items) {
          if (item is Map) detectedItems.add(Map<String, dynamic>.from(item));
        }
      }
    }

    String norm(Object? value) => (value ?? '').toString()
        .trim().toLowerCase().replaceAll(RegExp(r'[,\s]+'), '');
    void fillIfEmpty(TextEditingController controller, Object? value) {
      final detected = (value ?? '').toString().trim();
      if (controller.text.trim().isEmpty && detected.isNotEmpty) {
        controller.text = detected;
      }
    }

    if (_supplier.text.trim().isEmpty) fillIfEmpty(_supplier, supplierName);
    if (_invoiceNumber.text.trim().isEmpty) fillIfEmpty(_invoiceNumber, invoiceNumber);
    if (_companyPayable.text.trim().isEmpty) fillIfEmpty(_companyPayable, companyPayable);

    while (_lines.length < detectedItems.length) {
      _lines.add(_InvoiceLine());
    }

    final mismatches = <String>{};
    void compare(int index, String key, TextEditingController controller, Object? aiValue) {
      final manualText = controller.text.trim();
      final detectedText = (aiValue ?? '').toString().trim();
      if (manualText.isEmpty || detectedText.isEmpty) return;
      bool same;
      if (key == 'box_quantity' || key == 'pieces_per_box') {
        same = int.tryParse(manualText) == int.tryParse(detectedText);
      } else if (key == 'unit_tp') {
        same = _tryParsePaisa(manualText) == _tryParsePaisa(detectedText);
      } else {
        same = norm(manualText) == norm(detectedText);
      }
      if (!same) mismatches.add('$index-$key');
    }

    for (var i = 0; i < detectedItems.length; i++) {
      final item = detectedItems[i];
      final line = _lines[i];
      final detectedName = item['item_name'] ?? item['brand_name'];
      fillIfEmpty(line.name, detectedName);
      fillIfEmpty(line.genericName, item['generic_name']);
      fillIfEmpty(line.strength, item['strength']);
      fillIfEmpty(line.dosageForm, item['dosage_form']);
      fillIfEmpty(line.quantity, item['box_quantity']);
      fillIfEmpty(line.packSize, item['pieces_per_box']);
      fillIfEmpty(line.unitTp, item['unit_tp_bdt']);

      compare(i, 'product_name', line.name, detectedName);
      compare(i, 'generic_name', line.genericName, item['generic_name']);
      compare(i, 'strength', line.strength, item['strength']);
      compare(i, 'dosage_form', line.dosageForm, item['dosage_form']);
      compare(i, 'box_quantity', line.quantity, item['box_quantity']);
      compare(i, 'pieces_per_box', line.packSize, item['pieces_per_box']);
      compare(i, 'unit_tp', line.unitTp, item['unit_tp_bdt']);

      final uncertain = (item['uncertain_fields'] is List)
          ? (item['uncertain_fields'] as List).map((v) => v.toString().toLowerCase()).toSet()
          : <String>{};
      const fieldKeys = {
        'item_name': 'product_name',
        'brand_name': 'product_name',
        'generic_name': 'generic_name',
        'strength': 'strength',
        'dosage_form': 'dosage_form',
        'box_quantity': 'box_quantity',
        'pieces_per_box': 'pieces_per_box',
        'unit_tp_bdt': 'unit_tp',
        'line_total_bdt': 'line_total',
      };
      for (final entry in fieldKeys.entries) {
        if (uncertain.contains(entry.key)) mismatches.add('$i-${entry.value}');
      }
      final aiTotal = norm(item['line_total_bdt']);
      final localTotal = _lineTotal(line) == null
          ? ''
          : norm(SupplierInvoiceTotals.formatPaisa(_lineTotal(line)!));
      if (aiTotal.isNotEmpty && localTotal.isNotEmpty && aiTotal != localTotal) {
        mismatches.add('$i-line_total');
      }
    }

    setState(() {
      _aiMismatchFields..clear()..addAll(mismatches);
      _aiStatus = mismatches.isEmpty
          ? 'On-device OCR বিশ্লেষণ সম্পন্ন। শনাক্ত তথ্য খালি ঘরে বসানো হয়েছে; হাতে দেওয়া তথ্য অপরিবর্তিত আছে।'
          : 'On-device OCR বিশ্লেষণ সম্পন্ন। ${mismatches.length}টি ঘরে অমিল/পর্যালোচনার প্রয়োজন চিহ্নিত হয়েছে। হাতে দেওয়া তথ্য অপরিবর্তিত আছে।';
      _error = null;
    });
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
        gradient: const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [Color(0xFF102A43), Color(0xFF075B68), Color(0xFF087F8C)],
        ),
        borderRadius: BorderRadius.circular(24),
        boxShadow: [
          BoxShadow(color: const Color(0xFF087F8C).withValues(alpha: 0.20),
            blurRadius: 24, offset: const Offset(0, 10)),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(children: [
            Container(
              width: 44, height: 44,
              decoration: BoxDecoration(color: Colors.white.withValues(alpha: 0.13),
                borderRadius: BorderRadius.circular(14)),
              child: const Icon(Icons.document_scanner_rounded, color: Colors.white, size: 25),
            ),
            const SizedBox(width: 10),
            const Expanded(child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('AI INVOICE ANALYSIS CENTER',
                  style: TextStyle(color: Color(0xFF9DE7E6), fontSize: 9,
                    letterSpacing: 1.1, fontWeight: FontWeight.w800)),
                SizedBox(height: 4),
                Text('বিল বিশ্লেষণ কেন্দ্র',
                  style: TextStyle(fontSize: 17, fontWeight: FontWeight.w900, color: Colors.white)),
              ],
            )),
            const SizedBox(width: 4),
            OutlinedButton.icon(
              onPressed: !_busy && _sourceFiles.any((file) =>
                      ['pdf', 'jpg', 'jpeg', 'png', 'webp'].contains(file.extension?.toLowerCase()))
                  ? _analyzeInvoiceImages
                  : null,
              icon: const Icon(Icons.visibility_outlined, size: 14),
              label: const Text('AI PDF / Lens বিশ্লেষণ',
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
            style: TextStyle(fontSize: 12, height: 1.5, color: Color(0xFFE2F4F5)),
          ),
          const SizedBox(height: 13),
          Container(
            padding: const EdgeInsets.symmetric(vertical: 11, horizontal: 7),
            decoration: BoxDecoration(color: Colors.white.withValues(alpha: 0.075),
              borderRadius: BorderRadius.circular(15),
              border: Border.all(color: Colors.white.withValues(alpha: 0.13))),
            child: const Row(children: [
              Expanded(child: _UploadFeature(icon: Icons.text_snippet_rounded, label: 'লেখা শনাক্ত')),
              Expanded(child: _UploadFeature(icon: Icons.inventory_2_rounded, label: 'পণ্য ও পরিমাণ')),
              Expanded(child: _UploadFeature(icon: Icons.fact_check_rounded, label: 'তথ্য যাচাই')),
            ]),
          ),
          _aiProgressPanel(),
          const SizedBox(height: 14),
          Row(children: [
            Expanded(
              child: FilledButton.icon(
                onPressed: _busy ? null : _takeInvoicePhoto,
                icon: const Icon(Icons.camera_alt_rounded),
                label: const Text('ক্যামেরা'),
                style: FilledButton.styleFrom(
                  foregroundColor: const Color(0xFF073B4C),
                  backgroundColor: const Color(0xFFB8F3E3),
                  padding: const EdgeInsets.symmetric(vertical: 13),
                  textStyle: const TextStyle(fontWeight: FontWeight.w800),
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
                  foregroundColor: Colors.white,
                  side: BorderSide(color: Colors.white.withValues(alpha: 0.55)),
                  padding: const EdgeInsets.symmetric(vertical: 13),
                ),
              ),
            ),
          ]),
          if (_sourceFiles.isNotEmpty) ...[
            const SizedBox(height: 14),
            Text('নির্বাচিত ফাইল • ${_sourceFiles.length}টি',
                style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w800, color: Color(0xFF102A43))),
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
            style: TextStyle(fontSize: 10, color: Color(0xFFD0E7EA)),
          ),
        ],
      ),
    );
  }

  int? _piecesTotal(_InvoiceLine line) {
    final qty = int.tryParse(line.quantity.text.trim());
    final pack = int.tryParse(line.packSize.text.trim());
    if (qty == null || qty <= 0 || pack == null || pack <= 0) return null;
    return qty * pack;
  }

  int? _lineTotal(_InvoiceLine line) {
    final qty = int.tryParse(line.quantity.text.trim());
    final unit = _tryParsePaisa(line.unitTp.text);
    if (qty == null || qty <= 0 || unit == null || unit < 0) return null;
    return qty * unit;
  }

  int? _lineVat(_InvoiceLine line) {
    final total = _lineTotal(line);
    if (total == null) return null;
    // Allocate the invoice-level 5% VAT across rows cumulatively so that
    // displayed row VAT always adds up to the exact invoice VAT.
    final index = _lines.indexOf(line);
    final before = index <= 0
        ? 0
        : _lines.take(index).fold<int>(0, (sum, item) => sum + (_lineTotal(item) ?? 0));
    int roundedVat(int paisa) => (paisa * 5 + 50) ~/ 100;
    return roundedVat(before + total) - roundedVat(before);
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

  Future<void> _confirmAndAddStock() async {
    final totals = _totals;
    if (totals == null) {
      setState(() => _error = 'সকল পণ্যের নাম, বক্সের পরিমাণ, প্রতি বক্সের পিস, TP এবং Company Payable সঠিকভাবে দিন.');
      return;
    }
    if (_supplier.text.trim().isEmpty || _invoiceNumber.text.trim().isEmpty) {
      setState(() => _error = 'Supplier Name এবং Invoice Number পূরণ করুন.');
      return;
    }
    if (_lines.isEmpty || _lines.any((line) =>
        line.name.text.trim().isEmpty ||
        line.genericName.text.trim().isEmpty ||
        line.strength.text.trim().isEmpty ||
        line.dosageForm.text.trim().isEmpty ||
        _piecesTotal(line) == null || _lineTotal(line) == null)) {
      setState(() => _error = 'প্রতিটি পণ্যের Product Name, Generic Name, Strength, Dosage Form, Box Quantity, Pieces/Box ও TP পূরণ করুন.');
      return;
    }
    final totalPieces = _lines.fold<int>(0, (sum, line) => sum + _piecesTotal(line)!);
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('ইনভয়েস কনফার্ম করে স্টকে যোগ করবেন?'),
        content: Text('${_lines.length}টি আইটেম\nমোট স্টক: $totalPieces পিস\nTotal TP: ${_money(totals.totalTpPaisa)}\nPharmaceutical VAT (৫%): ${_money(totals.vatPaisa)}\nCompany Payable: ${_money(totals.companyPayablePaisa)}\nMediStock Payable: ${_money(totals.medistockPayablePaisa)}\n\nকনফার্ম করলে এই ইনভয়েসের স্টক, ক্রয়মূল্য ও হিসাব একসঙ্গে সংরক্ষিত হবে.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('আরও যাচাই করব')),
          FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('কনফার্ম ও স্টকে যোগ')),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    setState(() { _busy = true; _error = null; });
    try {
      final payload = _lines.map((line) => {
        'product_name': line.name.text.trim(),
        'generic_name': line.genericName.text.trim(),
        'strength': line.strength.text.trim(),
        'dosage_form': line.dosageForm.text.trim(),
        'box_quantity': int.parse(line.quantity.text.trim()),
        'pieces_per_box': int.parse(line.packSize.text.trim()),
        'unit_tp': SupplierInvoiceTotals.formatPaisa(_tryParsePaisa(line.unitTp.text)!),
      }).toList();
      final result = await Supabase.instance.client.rpc('confirm_supplier_invoice', params: {
        'p_supplier_name': _supplier.text.trim(),
        'p_invoice_number': _invoiceNumber.text.trim(),
        'p_company_payable': SupplierInvoiceTotals.formatPaisa(totals.companyPayablePaisa),
        'p_items': payload,
      });
      if (result is! Map || result['success'] != true) throw Exception('স্টক সংরক্ষণের নিশ্চিত ফল পাওয়া যায়নি.');
      if (!mounted) return;
      final added = result['items_added'] ?? _lines.length;
      setState(() {
        _supplier.clear(); _invoiceNumber.clear(); _companyPayable.clear(); _sourceFiles.clear();
        for (final line in _lines) { line.dispose(); }
        _lines..clear()..add(_InvoiceLine());
        _aiMismatchFields.clear();
        _busy = false;
      });
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('$addedটি আইটেম সফলভাবে স্টক ব্যবস্থাপনায় যোগ হয়েছে.')));
    } catch (e) {
      if (mounted) {
        final message = e.toString();
        setState(() {
          _busy = false;
          _error = message.contains('DUPLICATE_INVOICE') ? 'এই Supplier-এর এই Invoice Number আগেই স্টকে যোগ করা হয়েছে.' : 'স্টকে যোগ করা যায়নি: $message';
        });
      }
    }
  }
  Future<void> _exportPdf({bool share = false}) async {
    final totals = _totals;
    if (totals == null) {
      setState(() => _error = 'সকল পণ্যের নাম, পরিমাণ, TP এবং Company Payable সঠিকভাবে দিন।');
      return;
    }
    if (_lines.any((line) => _piecesTotal(line) == null)) {
      setState(() => _error = 'লাল চিহ্নিত ঘর পূরণ করুন। প্রতি বক্সে পিস সংখ্যা না থাকলে PDF তৈরি করা যাবে না।');
      return;
    }
    setState(() => _busy = true);
    try {
      final doc = pw.Document();
      doc.addPage(
        pw.Page(
          pageFormat: PdfPageFormat.a4.landscape,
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
                headers: ['Product Name', 'Generic Name', 'Strength', 'Dosage Form', 'Box Qty', 'Pieces / Box', 'Total Pieces', 'TP / Box', 'Total Price', 'Tax 5%'],
                data: _lines.map((line) => [
                  line.name.text.trim(),
                  line.genericName.text.trim(),
                  line.strength.text.trim(),
                  line.dosageForm.text.trim(),
                  line.quantity.text.trim(),
                  line.packSize.text.trim(),
                  (_piecesTotal(line) ?? 0).toString(),
                  line.unitTp.text.trim(),
                  SupplierInvoiceTotals.formatPaisa(_lineTotal(line)!),
                  SupplierInvoiceTotals.formatPaisa(_lineVat(line) ?? 0),
                ]).toList(),
                headerStyle: pw.TextStyle(fontWeight: pw.FontWeight.bold),
                cellStyle: const pw.TextStyle(fontSize: 8),
              ),
              pw.Spacer(),
              pw.Divider(),
              _pdfTotal('Total TP', _money(totals.totalTpPaisa)),
              _pdfTotal('Company Payable', _money(totals.companyPayablePaisa)),
              _pdfTotal('Tax (5%)', _money(totals.vatPaisa)),
              _pdfTotal('MediStock Payable', _money(totals.medistockPayablePaisa), bold: true),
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
    if (_lines.any((line) => _piecesTotal(line) == null)) {
      setState(() => _error = 'লাল চিহ্নিত ঘর পূরণ করুন। প্রতি বক্সে পিস সংখ্যা না থাকলে JPG তৈরি করা যাবে না।');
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
            Expanded(flex: 3, child: Text('Product / Generic', style: TextStyle(fontWeight: FontWeight.bold))),
            Expanded(child: Text('Strength / Form', textAlign: TextAlign.end)),
            Expanded(child: Text('Box × Pcs', textAlign: TextAlign.end)),
            Expanded(child: Text('Total Pcs', textAlign: TextAlign.end)),
            Expanded(child: Text('TP', textAlign: TextAlign.end)),
            Expanded(child: Text('Total + Tax', textAlign: TextAlign.end)),
          ]),
          const Divider(),
          for (final line in _lines)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 5),
              child: Row(children: [
                Expanded(flex: 3, child: Text('${line.name.text.trim()} / ${line.genericName.text.trim()}')),
                Expanded(child: Text('${line.strength.text.trim()} / ${line.dosageForm.text.trim()}', textAlign: TextAlign.end)),
                Expanded(child: Text('${line.quantity.text.trim()} × ${line.packSize.text.trim()}', textAlign: TextAlign.end)),
                Expanded(child: Text((_piecesTotal(line) ?? 0).toString(), textAlign: TextAlign.end)),
                Expanded(child: Text(line.unitTp.text.trim(), textAlign: TextAlign.end)),
                Expanded(child: Text('${SupplierInvoiceTotals.formatPaisa(_lineTotal(line)!)} + ${SupplierInvoiceTotals.formatPaisa(_lineVat(line) ?? 0)}', textAlign: TextAlign.end)),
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

  Widget _field(
    TextEditingController controller,
    String label, {
    bool decimal = false,
    bool highlightMissing = false,
    bool positiveInteger = false,
    bool validMoney = false,
    String? reviewKey,
  }) {
    final raw = controller.text.trim();
    final mismatch = reviewKey != null && _aiMismatchFields.contains(reviewKey);
    final parsedInteger = positiveInteger ? int.tryParse(raw) : null;
    final missing = highlightMissing && (raw.isEmpty ||
        (positiveInteger && (parsedInteger == null || parsedInteger <= 0)) ||
        (validMoney && _tryParsePaisa(raw) == null));
    final flagged = missing || mismatch;
    final normalBorder = OutlineInputBorder(
      borderSide: BorderSide(
        color: flagged ? Colors.red : const Color(0xFFCBD5E1),
        width: flagged ? 1.6 : 1,
      ),
    );
    return TextField(
      controller: controller,
      onChanged: (_) {
        if (reviewKey != null) _aiMismatchFields.remove(reviewKey);
        _refresh();
      },
      keyboardType: decimal ? const TextInputType.numberWithOptions(decimal: true) : TextInputType.text,
      decoration: InputDecoration(
        labelText: label,
        border: normalBorder,
        enabledBorder: normalBorder,
        focusedBorder: OutlineInputBorder(
          borderSide: BorderSide(color: flagged ? Colors.red : const Color(0xFF087F8C), width: 1.8),
        ),
        filled: flagged,
        fillColor: flagged ? const Color(0xFFFFF1F0) : null,
        isDense: true,
      ),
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
          _supplierSelector(),
          const SizedBox(height: 10),
          _field(_invoiceNumber, 'Invoice Number'),
          const SizedBox(height: 18),
          Text('পণ্যের বিবরণ', key: _productReviewKey, style: const TextStyle(fontSize: 17, fontWeight: FontWeight.bold)),
          const SizedBox(height: 10),
          LayoutBuilder(
            builder: (context, constraints) {
              if (constraints.maxWidth >= 900) {
                return SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  child: DataTable(
                    columnSpacing: 13,
                    headingRowColor: WidgetStateProperty.all(const Color(0xFFEAF2F5)),
                    columns: const [
                      DataColumn(label: Text('Product Name')),
                      DataColumn(label: Text('Generic Name')),
                      DataColumn(label: Text('Strength (MG/ML)')),
                      DataColumn(label: Text('Dosage Form')),
                      DataColumn(label: Text('Box Quantity')),
                      DataColumn(label: Text('Pieces / Box')),
                      DataColumn(label: Text('Total Pieces')),
                      DataColumn(label: Text('TP / Box (BDT)')),
                      DataColumn(label: Text('Total Price (BDT)')),
                      DataColumn(label: Text('Tax 5% (BDT)')),
                      DataColumn(label: Text('')),
                    ],
                    rows: [
                      for (var i = 0; i < _lines.length; i++)
                        DataRow(cells: [
                          DataCell(SizedBox(width: 170, child: _field(_lines[i].name, 'Product Name', highlightMissing: true, reviewKey: '$i-product_name'))),
                          DataCell(SizedBox(width: 170, child: _field(_lines[i].genericName, 'Generic Name', highlightMissing: true, reviewKey: '$i-generic_name'))),
                          DataCell(SizedBox(width: 115, child: _field(_lines[i].strength, 'Strength', highlightMissing: true, reviewKey: '$i-strength'))),
                          DataCell(SizedBox(width: 125, child: _field(_lines[i].dosageForm, 'Dosage Form', highlightMissing: true, reviewKey: '$i-dosage_form'))),
                          DataCell(SizedBox(width: 95, child: _field(_lines[i].quantity, 'Box Qty', highlightMissing: true, positiveInteger: true, reviewKey: '$i-box_quantity'))),
                          DataCell(SizedBox(width: 95, child: _field(_lines[i].packSize, 'Pcs / Box', highlightMissing: true, positiveInteger: true, reviewKey: '$i-pieces_per_box'))),
                          DataCell(SizedBox(width: 90, child: Text(_piecesTotal(_lines[i])?.toString() ?? 'তথ্য দিন', style: TextStyle(color: _piecesTotal(_lines[i]) == null ? Colors.red : null)))),
                          DataCell(SizedBox(width: 110, child: _field(_lines[i].unitTp, 'TP / Box', decimal: true, highlightMissing: true, validMoney: true, reviewKey: '$i-unit_tp'))),
                          DataCell(SizedBox(width: 115, child: Text(_lineTotal(_lines[i]) == null ? '—' : SupplierInvoiceTotals.formatPaisa(_lineTotal(_lines[i])!), style: TextStyle(color: _aiMismatchFields.contains('$i-line_total') ? Colors.red : null)))),
                          DataCell(SizedBox(width: 105, child: Text(_lineVat(_lines[i]) == null ? '—' : SupplierInvoiceTotals.formatPaisa(_lineVat(_lines[i])!)))),
                          DataCell(_lines.length > 1 ? IconButton(
                            tooltip: 'Item বাদ দিন',
                            onPressed: () => setState(() { _lines.removeAt(i).dispose(); _aiMismatchFields.clear(); }),
                            icon: const Icon(Icons.delete_outline, color: Colors.red),
                          ) : const SizedBox(width: 36)),
                        ]),
                    ],
                  ),
                );
              }
              return Column(children: [
                for (var i = 0; i < _lines.length; i++)
                  Card(
                    child: Padding(
                      padding: const EdgeInsets.all(12),
                      child: Column(children: [
                        _field(_lines[i].name, 'Product Name', highlightMissing: true, reviewKey: '$i-product_name'),
                        const SizedBox(height: 8),
                        _field(_lines[i].genericName, 'Generic Name', highlightMissing: true, reviewKey: '$i-generic_name'),
                        const SizedBox(height: 8),
                        Row(children: [
                          Expanded(child: _field(_lines[i].strength, 'Strength (MG/ML)', highlightMissing: true, reviewKey: '$i-strength')),
                          const SizedBox(width: 8),
                          Expanded(child: _field(_lines[i].dosageForm, 'Dosage Form', highlightMissing: true, reviewKey: '$i-dosage_form')),
                        ]),
                        const SizedBox(height: 8),
                        Row(children: [
                          Expanded(child: _field(_lines[i].quantity, 'Box Quantity', highlightMissing: true, positiveInteger: true, reviewKey: '$i-box_quantity')),
                          const SizedBox(width: 8),
                          Expanded(child: _field(_lines[i].packSize, 'Pieces / Box', highlightMissing: true, positiveInteger: true, reviewKey: '$i-pieces_per_box')),
                        ]),
                        const SizedBox(height: 8),
                        _field(_lines[i].unitTp, 'TP / Box (BDT)', decimal: true, highlightMissing: true, validMoney: true, reviewKey: '$i-unit_tp'),
                        const SizedBox(height: 8),
                        Row(children: [
                          Expanded(child: InputDecorator(
                            decoration: const InputDecoration(labelText: 'Total Pieces', border: OutlineInputBorder(), isDense: true),
                            child: Text(_piecesTotal(_lines[i])?.toString() ?? 'তথ্য দিন'),
                          )),
                          const SizedBox(width: 8),
                          Expanded(child: InputDecorator(
                            decoration: InputDecoration(labelText: 'Total Price (BDT)', border: OutlineInputBorder(borderSide: BorderSide(color: _aiMismatchFields.contains('$i-line_total') ? Colors.red : const Color(0xFFCBD5E1))), isDense: true),
                            child: Text(_lineTotal(_lines[i]) == null ? '—' : SupplierInvoiceTotals.formatPaisa(_lineTotal(_lines[i])!), style: TextStyle(color: _aiMismatchFields.contains('$i-line_total') ? Colors.red : null)),
                          )),
                          const SizedBox(width: 8),
                          Expanded(child: InputDecorator(
                            decoration: const InputDecoration(labelText: 'Tax 5% (BDT)', border: OutlineInputBorder(), isDense: true),
                            child: Text(_lineVat(_lines[i]) == null ? '—' : SupplierInvoiceTotals.formatPaisa(_lineVat(_lines[i])!)),
                          )),
                        ]),
                        if (_lines.length > 1)
                          Align(
                            alignment: Alignment.centerRight,
                            child: TextButton.icon(
                              onPressed: () => setState(() => _lines.removeAt(i).dispose()),
                              icon: const Icon(Icons.delete_outline),
                              label: const Text('Remove'),
                            ),
                          ),
                      ]),
                    ),
                  ),
              ]);
            },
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
          ],
          if (_error != null) Padding(
            padding: const EdgeInsets.only(top: 10),
            child: Text(_error!, style: const TextStyle(color: Colors.red)),
          ),
          const SizedBox(height: 16),
          Wrap(spacing: 10, runSpacing: 10, children: [
            FilledButton.icon(
              onPressed: _busy ? null : _confirmAndAddStock,
              icon: const Icon(Icons.inventory_2_rounded),
              label: const Text('কনফার্ম ও স্টকে যোগ করুন'),
              style: FilledButton.styleFrom(backgroundColor: const Color(0xFF087F8C), foregroundColor: Colors.white),
            ),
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
