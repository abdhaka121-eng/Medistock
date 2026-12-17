import 'package:flutter_test/flutter_test.dart';
import 'package:medistock/supplier_invoice_totals.dart';

void main() {
  group('SupplierInvoiceTotals', () {
    test('calculates Tax and MediStock payable from aggregate TP', () {
      final totals = SupplierInvoiceTotals.calculate(
        totalTpPaisa: SupplierInvoiceTotals.parsePaisa('12345.67'),
        companyPayablePaisa: SupplierInvoiceTotals.parsePaisa('15000.00'),
      );

      expect(totals.vatPaisa, 61728);
      expect(totals.medistockPayablePaisa, 1438272);
      expect(totals.reconciles, isTrue);
      expect(SupplierInvoiceTotals.formatPaisa(totals.vatPaisa), '617.28');
      expect(
        SupplierInvoiceTotals.formatPaisa(totals.medistockPayablePaisa),
        '14382.72',
      );
    });

    test('rounds Tax half-up only once at the final paisa boundary', () {
      final totals = SupplierInvoiceTotals.calculate(
        totalTpPaisa: SupplierInvoiceTotals.parsePaisa('0.10'),
        companyPayablePaisa: SupplierInvoiceTotals.parsePaisa('1.00'),
      );
      expect(totals.vatPaisa, 1);
      expect(totals.medistockPayablePaisa, 99);
    });

    test('rejects invalid decimal precision', () {
      expect(
        () => SupplierInvoiceTotals.parsePaisa('12.345'),
        throwsFormatException,
      );
    });

    test('rejects negative invoice totals', () {
      expect(
        () => SupplierInvoiceTotals.calculate(
          totalTpPaisa: -1,
          companyPayablePaisa: 100,
        ),
        throwsArgumentError,
      );
    });
  });
}
