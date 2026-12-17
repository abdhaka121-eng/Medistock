/// Exact supplier-invoice money calculations.
///
/// All monetary values are stored as integer paisa. No binary floating-point
/// values are used. Tax is calculated on the invoice's aggregate TP and is
/// rounded once, half-up, at the final BDT currency boundary.
class SupplierInvoiceTotals {
  const SupplierInvoiceTotals._({
    required this.totalTpPaisa,
    required this.companyPayablePaisa,
    required this.vatPaisa,
    required this.medistockPayablePaisa,
  });

  final int totalTpPaisa;
  final int companyPayablePaisa;
  final int vatPaisa;
  final int medistockPayablePaisa;

  factory SupplierInvoiceTotals.calculate({
    required int totalTpPaisa,
    required int companyPayablePaisa,
  }) {
    if (totalTpPaisa < 0 || companyPayablePaisa < 0) {
      throw ArgumentError('Invoice amounts cannot be negative.');
    }

    // 5% Tax, rounded half-up once to the final 2-decimal currency value.
    final vat = (totalTpPaisa * 5 + 50) ~/ 100;
    return SupplierInvoiceTotals._(
      totalTpPaisa: totalTpPaisa,
      companyPayablePaisa: companyPayablePaisa,
      vatPaisa: vat,
      medistockPayablePaisa: companyPayablePaisa - vat,
    );
  }

  /// True when Tax + MediStock Payable exactly equals Company Payable.
  bool get reconciles =>
      vatPaisa + medistockPayablePaisa == companyPayablePaisa;

  /// Parse a BDT amount without using double.
  /// Accepts whole taka or up to two decimal digits.
  static int parsePaisa(String input) {
    final value = input.trim().replaceAll(',', '');
    if (!RegExp(r'^\d+(\.\d{1,2})?$').hasMatch(value)) {
      throw FormatException('Enter a valid BDT amount with up to 2 decimals.');
    }
    final parts = value.split('.');
    final taka = int.parse(parts[0]);
    final paisa = parts.length == 1 ? 0 : int.parse(parts[1].padRight(2, '0'));
    return taka * 100 + paisa;
  }

  static String formatPaisa(int paisa) {
    final sign = paisa < 0 ? '-' : '';
    final absolute = paisa.abs();
    return '$sign${absolute ~/ 100}.${(absolute % 100).toString().padLeft(2, '0')}';
  }
}
