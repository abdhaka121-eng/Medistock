import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'supplier_invoice_totals.dart';

/// Exact BDT arithmetic using integer paisa only.
class PharmaceuticalVatCalculator extends StatefulWidget {
  const PharmaceuticalVatCalculator({super.key});

  @override
  State<PharmaceuticalVatCalculator> createState() =>
      _PharmaceuticalVatCalculatorState();
}

class _PharmaceuticalVatCalculatorState
    extends State<PharmaceuticalVatCalculator> {
  final _tpController = TextEditingController();
  final _companyPayableController = TextEditingController();

  int? _tpPaisa;
  int? _companyPayablePaisa;
  int? _vatPaisa;
  int? _medistockPayablePaisa;
  String? _error;

  @override
  void dispose() {
    _tpController.dispose();
    _companyPayableController.dispose();
    super.dispose();
  }

  int? _parsePaisa(String input) {
    // Parse a sequence of exact BDT amounts joined by + and -.
    // Every operand is converted to integer paisa; no double arithmetic.
    final expression = input.replaceAll(RegExp(r'\\s+'), '');
    if (expression.isEmpty) return null;

    final tokenPattern = RegExp(r'([+-]?)([0-9][0-9,]*(?:\\.[0-9]{1,2})?)');
    var position = 0;
    var total = 0;
    var first = true;

    for (final match in tokenPattern.allMatches(expression)) {
      if (match.start != position) return null;
      if (!first && match.group(1)!.isEmpty) return null;
      if (first && match.group(1) == '-') return null;

      try {
        final amount = SupplierInvoiceTotals.parsePaisa(match.group(2)!);
        total += match.group(1) == '-' ? -amount : amount;
      } on FormatException {
        return null;
      }
      position = match.end;
      first = false;
    }

    if (first || position != expression.length || total < 0) return null;
    return total;
  }

  String _formatPaisa(int value) =>
      '৳ ${SupplierInvoiceTotals.formatPaisa(value)}';

  void _calculate() {
    final tp = _parsePaisa(_tpController.text);
    final company = _parsePaisa(_companyPayableController.text);

    setState(() {
      if (tp == null || company == null) {
        _error = 'সঠিক হিসাব লিখুন; + ও - ব্যবহার করুন, প্রতিটি সংখ্যায় সর্বোচ্চ ২ ঘর দশমিক।';
        _tpPaisa = null;
        _companyPayablePaisa = null;
        _vatPaisa = null;
        _medistockPayablePaisa = null;
        return;
      }

      final totals = SupplierInvoiceTotals.calculate(
        totalTpPaisa: tp,
        companyPayablePaisa: company,
      );
      _tpPaisa = totals.totalTpPaisa;
      _companyPayablePaisa = totals.companyPayablePaisa;
      _vatPaisa = totals.vatPaisa;
      _medistockPayablePaisa = totals.medistockPayablePaisa;
      _error = null;
    });
  }

  Future<void> _copyText(String text, {String? label}) async {
    await Clipboard.setData(ClipboardData(text: text));
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text(label == null ? 'কপি হয়েছে' : '$label কপি হয়েছে'),
          duration: const Duration(seconds: 2),
          behavior: SnackBarBehavior.floating,
        ),
      );
  }

  String _resultText(String label, int? value) =>
      '$label: ${value == null ? '—' : _formatPaisa(value)}';

  Widget _resultRow(String label, int? value, {bool strong = false}) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 11),
      child: Row(
        children: [
          Expanded(
            child: Text(
              label,
              style: TextStyle(
                fontSize: 14,
                fontWeight: strong ? FontWeight.w800 : FontWeight.w600,
                color: const Color(0xFF486581),
              ),
            ),
          ),
          Text(
            value == null ? '—' : _formatPaisa(value),
            style: TextStyle(
              fontSize: strong ? 18 : 16,
              fontWeight: FontWeight.w800,
              color: strong
                  ? const Color(0xFF087F8C)
                  : const Color(0xFF102A43),
            ),
          ),
          const SizedBox(width: 6),
          IconButton(
            tooltip: '$label কপি করুন',
            onPressed: value == null
                ? null
                : () => _copyText(_resultText(label, value), label: label),
            icon: const Icon(Icons.copy_rounded, size: 18),
            color: const Color(0xFF087F8C),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Card(
      color: Colors.white,
      elevation: 2,
      shadowColor: const Color(0xFF102A43).withValues(alpha: .08),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(20),
        side: const BorderSide(color: Color(0xFFE1EAF0)),
      ),
      child: Padding(
        padding: EdgeInsets.all(MediaQuery.sizeOf(context).width >= 900 ? 24 : 16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Container(
                  width: 44,
                  height: 44,
                  decoration: BoxDecoration(
                    color: const Color(0xFFE5F4F2),
                    borderRadius: BorderRadius.circular(13),
                  ),
                  child: const Icon(
                    Icons.calculate_rounded,
                    color: Color(0xFF087F8C),
                    size: 24,
                  ),
                ),
                const SizedBox(width: 12),
                const Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Pharmaceutical Tax হিসাব',
                        style: TextStyle(
                          fontSize: 19,
                          fontWeight: FontWeight.w800,
                          color: Color(0xFF102A43),
                        ),
                      ),
                      SizedBox(height: 3),
                      Text(
                        'Total TP ও Company Payable থেকে ৫% Tax হিসাব',
                        style: TextStyle(fontSize: 12, color: Color(0xFF627D98)),
                      ),
                    ],
                  ),
                ),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 7),
                  decoration: BoxDecoration(
                    color: const Color(0xFFFFF4DB),
                    borderRadius: BorderRadius.circular(20),
                  ),
                  child: const Text(
                    '৫% TAX',
                    style: TextStyle(
                      color: Color(0xFF986515),
                      fontSize: 11,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 22),
            LayoutBuilder(
              builder: (context, constraints) {
                final desktop = constraints.maxWidth >= 760;
                final fieldWidth = desktop
                    ? (constraints.maxWidth - 14) / 2
                    : constraints.maxWidth;
                return Wrap(
                  spacing: 14,
                  runSpacing: 12,
                  children: [
                    SizedBox(
                      width: fieldWidth,
                      child: TextField(
                        controller: _tpController,
                        keyboardType: const TextInputType.numberWithOptions(decimal: true),
                        onSubmitted: (_) => _calculate(),
                        decoration: InputDecoration(
                          labelText: 'Total TP (৳)',
                          hintText: 'যেমন 1800.42+200-13.54',
                          prefixIcon: const Icon(Icons.receipt_long_outlined),
                          filled: true,
                          fillColor: const Color(0xFFF8FAFC),
                          border: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(12),
                          ),
                        ),
                      ),
                    ),
                    SizedBox(
                      width: fieldWidth,
                      child: TextField(
                        controller: _companyPayableController,
                        keyboardType: const TextInputType.numberWithOptions(decimal: true),
                        onSubmitted: (_) => _calculate(),
                        decoration: InputDecoration(
                          labelText: 'Company Payable (৳)',
                          hintText: 'যেমন 2200.88-200+11.32',
                          prefixIcon: const Icon(Icons.business_center_outlined),
                          filled: true,
                          fillColor: const Color(0xFFF8FAFC),
                          border: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(12),
                          ),
                        ),
                      ),
                    ),
                  ],
                );
              },
            ),
            const SizedBox(height: 14),
            SizedBox(
              width: double.infinity,
              child: FilledButton.icon(
                onPressed: _calculate,
                icon: const Icon(Icons.calculate_outlined),
                label: const Text('হিসাব করুন'),
                style: FilledButton.styleFrom(
                  backgroundColor: const Color(0xFF087F8C),
                  padding: const EdgeInsets.symmetric(vertical: 15),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                ),
              ),
            ),
            if (_error != null) ...[
              const SizedBox(height: 10),
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(11),
                decoration: BoxDecoration(
                  color: const Color(0xFFFFEEEE),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Text(_error!, style: const TextStyle(color: Colors.red)),
              ),
            ],
            const SizedBox(height: 22),
            Row(
              children: [
                const Expanded(
                  child: Text(
                    'হিসাবের ফলাফল',
                    style: TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.w800,
                      color: Color(0xFF102A43),
                    ),
                  ),
                ),
                OutlinedButton.icon(
                  onPressed: _tpPaisa == null ||
                          _companyPayablePaisa == null ||
                          _vatPaisa == null ||
                          _medistockPayablePaisa == null
                      ? null
                      : () => _copyText(
                            [
                              _resultText('Total TP', _tpPaisa),
                              _resultText('Company Payable', _companyPayablePaisa),
                              _resultText('Tax (৫%)', _vatPaisa),
                              _resultText('MediStock Payable', _medistockPayablePaisa),
                            ].join('\n'),
                            label: 'সব ফলাফল',
                          ),
                  icon: const Icon(Icons.copy_all_rounded, size: 17),
                  label: const Text('সব কপি করুন'),
                ),
              ],
            ),
            const SizedBox(height: 11),
            SelectionArea(
              child: Column(
                children: [
                  _resultRow('Total TP', _tpPaisa),
                  const Divider(height: 1, color: Color(0xFFE7EDF2)),
                  _resultRow('Company Payable', _companyPayablePaisa),
                  const Divider(height: 1, color: Color(0xFFE7EDF2)),
                  _resultRow('Tax (৫%)', _vatPaisa),
                  const Divider(height: 1, color: Color(0xFFE7EDF2)),
                  _resultRow('MediStock Payable', _medistockPayablePaisa, strong: true),
                ],
              ),
            ),
            const SizedBox(height: 12),
            const Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Icon(Icons.verified_outlined, size: 16, color: Color(0xFF087F8C)),
                SizedBox(width: 7),
                Expanded(
                  child: Text(
                    'সব আর্থিক হিসাব integer paisa-তে করা হয়; binary float/double ব্যবহার করা হয় না।',
                    style: TextStyle(fontSize: 11, color: Color(0xFF627D98), height: 1.4),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
