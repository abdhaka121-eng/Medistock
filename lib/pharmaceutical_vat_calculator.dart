import 'package:flutter/material.dart';

/// Exact BDT arithmetic using integer paisa only.
/// No binary floating-point is used for any monetary calculation.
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
    final value = input.trim().replaceAll(',', '');
    if (value.isEmpty || !RegExp(r'^\d+(\.\d{1,2})?$').hasMatch(value)) {
      return null;
    }
    final parts = value.split('.');
    final taka = int.tryParse(parts[0]);
    if (taka == null) return null;
    final paisaText = parts.length == 1 ? '' : parts[1].padRight(2, '0');
    final paisa = paisaText.isEmpty ? 0 : int.parse(paisaText);
    return taka * 100 + paisa;
  }

  String _formatPaisa(int value) {
    final taka = value ~/ 100;
    final paisa = (value % 100).toString().padLeft(2, '0');
    return '৳ $taka.$paisa';
  }

  void _calculate() {
    final tp = _parsePaisa(_tpController.text);
    final company = _parsePaisa(_companyPayableController.text);

    setState(() {
      if (tp == null || company == null) {
        _error = 'সঠিক টাকা লিখুন (সর্বোচ্চ ২ ঘর দশমিক)।';
        _tpPaisa = null;
        _companyPayablePaisa = null;
        _vatPaisa = null;
        _medistockPayablePaisa = null;
        return;
      }

      // VAT = TP paisa × 5 / 100. Half-up rounding happens once,
      // at the final 2-decimal currency boundary.
      final vat = (tp * 5 + 50) ~/ 100;
      _tpPaisa = tp;
      _companyPayablePaisa = company;
      _vatPaisa = vat;
      _medistockPayablePaisa = company - vat;
      _error = null;
    });
  }

  Widget _resultRow(String label, int? value, {bool strong = false}) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Row(
        children: [
          Expanded(
            child: Text(label,
                style: TextStyle(
                  fontWeight: strong ? FontWeight.w800 : FontWeight.w500,
                )),
          ),
          Text(
            value == null ? '—' : _formatPaisa(value),
            style: TextStyle(
              fontWeight: strong ? FontWeight.w800 : FontWeight.w600,
              color: strong ? const Color(0xFF087F8C) : null,
            ),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Card(
      color: Colors.white,
      elevation: 1,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      child: Padding(
        padding: const EdgeInsets.all(18),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Row(
              children: [
                Icon(Icons.calculate_rounded, color: Color(0xFF087F8C)),
                SizedBox(width: 9),
                Expanded(
                  child: Text(
                    'Pharmaceutical VAT হিসাব',
                    style: TextStyle(
                      fontSize: 17,
                      fontWeight: FontWeight.w800,
                      color: Color(0xFF102A43),
                    ),
                  ),
                ),
                Chip(label: Text('৫% VAT')),
              ],
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _tpController,
              keyboardType: const TextInputType.numberWithOptions(decimal: true),
              decoration: const InputDecoration(
                labelText: 'Total TP (৳)',
                hintText: 'যেমন 12345.67',
                border: OutlineInputBorder(),
                isDense: true,
              ),
            ),
            const SizedBox(height: 10),
            TextField(
              controller: _companyPayableController,
              keyboardType: const TextInputType.numberWithOptions(decimal: true),
              decoration: const InputDecoration(
                labelText: 'Company Payable (৳)',
                hintText: 'যেমন 15000.00',
                border: OutlineInputBorder(),
                isDense: true,
              ),
            ),
            const SizedBox(height: 12),
            SizedBox(
              width: double.infinity,
              child: FilledButton.icon(
                onPressed: _calculate,
                icon: const Icon(Icons.calculate_outlined),
                label: const Text('হিসাব করুন'),
              ),
            ),
            if (_error != null) ...[
              const SizedBox(height: 8),
              Text(_error!, style: const TextStyle(color: Colors.red)),
            ],
            const Divider(height: 24),
            _resultRow('Total TP', _tpPaisa),
            _resultRow('Company Payable', _companyPayablePaisa),
            _resultRow('VAT (৫%)', _vatPaisa),
            _resultRow('MediStock Payable', _medistockPayablePaisa,
                strong: true),
            const SizedBox(height: 6),
            const Text(
              'সব হিসাব integer paisa-তে করা হয়; binary float/double ব্যবহার করা হয় না।',
              style: TextStyle(fontSize: 11, color: Color(0xFF627D98)),
            ),
          ],
        ),
      ),
    );
  }
}
