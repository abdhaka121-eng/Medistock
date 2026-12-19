import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

class StockManagementPage extends StatefulWidget {
  const StockManagementPage({super.key});
  @override
  State<StockManagementPage> createState() => _StockManagementPageState();
}

class _StockManagementPageState extends State<StockManagementPage> {
  bool _loading = true;
  String? _error;
  List<Map<String, dynamic>> _rows = [];

  @override
  void initState() { super.initState(); _loadStock(); }

  Future<void> _loadStock() async {
    if (mounted) setState(() { _loading = true; _error = null; });
    try {
      final result = await Supabase.instance.client.rpc('admin_stock_overview');
      final rows = result is List
          ? result.map((e) => Map<String, dynamic>.from(e as Map)).toList()
          : <Map<String, dynamic>>[];
      if (mounted) setState(() { _rows = rows; _loading = false; });
    } catch (e) {
      if (mounted) setState(() { _error = 'স্টকের তথ্য লোড হয়নি: $e'; _loading = false; });
    }
  }

  num _number(dynamic value) => value is num ? value : num.tryParse(value?.toString() ?? '') ?? 0;
  String _money(dynamic value) => '৳ ${_number(value).toStringAsFixed(2)}';
  String _unitCost(dynamic value) => '৳ ${_number(value).toStringAsFixed(8)}';

  @override
  Widget build(BuildContext context) {
    final totalPieces = _rows.fold<num>(0, (sum, row) => sum + _number(row['stock_quantity']));
    final uniqueProducts = _rows.map((row) => row['medicine_id']).toSet().length;
    return Scaffold(
      backgroundColor: const Color(0xFFF3F6F8),
      appBar: AppBar(
        title: const Text('স্টক ব্যবস্থাপনা'),
        backgroundColor: const Color(0xFF102A43),
        foregroundColor: Colors.white,
        actions: [IconButton(tooltip: 'রিফ্রেশ', onPressed: _loading ? null : _loadStock, icon: const Icon(Icons.refresh_rounded))],
      ),
      body: RefreshIndicator(
        onRefresh: _loadStock,
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            Row(children: [
              Expanded(child: _summary('মোট পণ্য', uniqueProducts.toString(), Icons.medication_rounded)),
              const SizedBox(width: 10),
              Expanded(child: _summary('মোট স্টক', '${totalPieces.toStringAsFixed(0)} পিস', Icons.inventory_2_rounded)),
            ]),
            const SizedBox(height: 16),
            if (_loading) const Padding(padding: EdgeInsets.all(30), child: Center(child: CircularProgressIndicator())),
            if (_error != null) Card(child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(children: [
                Text(_error!, style: const TextStyle(color: Colors.red)),
                const SizedBox(height: 8),
                FilledButton.icon(onPressed: _loadStock, icon: const Icon(Icons.refresh), label: const Text('আবার চেষ্টা করুন')),
              ]),
            )),
            if (!_loading && _error == null && _rows.isEmpty)
              const Card(child: Padding(
                padding: EdgeInsets.all(24),
                child: Column(children: [
                  Icon(Icons.inventory_2_outlined, size: 42, color: Color(0xFF829AB1)),
                  SizedBox(height: 10),
                  Text('এখনো কোনো স্টক যোগ হয়নি', style: TextStyle(fontWeight: FontWeight.w700)),
                  SizedBox(height: 5),
                  Text('Supplier Invoice থেকে আইটেম যাচাই করে “কনফার্ম ও স্টকে যোগ করুন” চাপলে এখানে দেখা যাবে.',
                    textAlign: TextAlign.center, style: TextStyle(color: Color(0xFF627D98), fontSize: 12)),
                ]),
              )),
            for (final row in _rows) _stockCard(row),
          ],
        ),
      ),
    );
  }

  Widget _summary(String label, String value, IconData icon) => Container(
    padding: const EdgeInsets.all(15),
    decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(14),
      border: Border.all(color: const Color(0xFFE3EAF0))),
    child: Row(children: [
      Icon(icon, color: const Color(0xFF087F8C), size: 25),
      const SizedBox(width: 10),
      Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(value, style: const TextStyle(fontSize: 19, fontWeight: FontWeight.w800, color: Color(0xFF102A43))),
        Text(label, style: const TextStyle(fontSize: 11, color: Color(0xFF627D98))),
      ])),
    ]),
  );

  Widget _stockCard(Map<String, dynamic> row) {
    final product = row['product_name']?.toString() ?? 'নাম নেই';
    final supplier = row['supplier_name']?.toString() ?? 'Supplier তথ্য নেই';
    final invoice = row['invoice_number']?.toString() ?? '—';
    final pieces = _number(row['stock_quantity']);
    return Card(
      margin: const EdgeInsets.only(bottom: 11),
      elevation: 0,
      color: Colors.white,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14), side: const BorderSide(color: Color(0xFFE3EAF0))),
      child: Padding(
        padding: const EdgeInsets.all(15),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            Expanded(child: Text(product, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w800, color: Color(0xFF102A43)))),
            Text('${pieces.toStringAsFixed(0)} পিস', style: const TextStyle(fontWeight: FontWeight.w800, color: Color(0xFF087F8C))),
          ]),
          if ((row['generic_name'] ?? '').toString().isNotEmpty)
            Padding(padding: const EdgeInsets.only(top: 3), child: Text('Generic Name: ${row['generic_name']}', style: const TextStyle(fontSize: 11, color: Color(0xFF627D98)))),
          const Divider(height: 18),
          Wrap(spacing: 18, runSpacing: 8, children: [
            _detail('প্রতি পিস ক্রয়মূল্য', _unitCost(row['per_piece_purchase_cost'])),
            _detail('ইনভয়েসের মোট মূল্য', _money(row['line_total'])),
            _detail('বক্স', '${row['box_quantity'] ?? '—'} × ${row['pieces_per_box'] ?? '—'} পিস'),
            _detail('সরবরাহকারী', supplier),
            _detail('Invoice No.', invoice),
            _detail('Internal Lot', row['batch_number']?.toString() ?? '—'),
          ]),
        ]),
      ),
    );
  }

  Widget _detail(String label, String value) => SizedBox(
    width: 190,
    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Text(label, style: const TextStyle(fontSize: 10, color: Color(0xFF829AB1))),
      const SizedBox(height: 2),
      Text(value, style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: Color(0xFF334E68))),
    ]),
  );
}
