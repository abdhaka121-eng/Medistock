import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

class MedicineMasterPage extends StatefulWidget {
  const MedicineMasterPage({super.key});

  @override
  State<MedicineMasterPage> createState() => _MedicineMasterPageState();
}

class _MedicineMasterPageState extends State<MedicineMasterPage> {
  final _searchController = TextEditingController();
  String _mode = 'brand';
  bool _loading = false;
  String? _error;
  List<Map<String, dynamic>> _results = [];

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  Future<void> _search() async {
    final term = _searchController.text.trim();

    if (term.isEmpty) {
      setState(() {
        _results = [];
        _error = 'ওষুধ, জেনেরিক অথবা কোম্পানির নাম লিখুন।';
      });
      return;
    }

    setState(() {
      _loading = true;
      _error = null;
      _results = [];
    });

    try {
      dynamic request = Supabase.instance.client
          .from('medicine_master')
          .select(
            'id, brand_name, generic_name, strength, dosage_form, '
            'registration_number, barcode, pack_label, units_per_pack, '
            'unit_mrp, pack_mrp, description, therapeutic_system, use_for, '
            'data_status, pharma_companies(name)',
          );

      if (_mode == 'brand') {
        request = request.ilike('brand_name', '%$term%');
      } else if (_mode == 'generic') {
        request = request.ilike('generic_name', '%$term%');
      } else {
        request = request.ilike('pharma_companies.name', '%$term%');
      }

      final response = await request
          .eq('is_active', true)
          .order('brand_name')
          .limit(100);

      if (!mounted) return;
      setState(() {
        _results = List<Map<String, dynamic>>.from(response);
        if (_results.isEmpty) _error = 'কোনো মিল পাওয়া যায়নি।';
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error =
            'Medicine Master Database পাওয়া যাচ্ছে না। SQL migration Run হয়েছে কি না যাচাই করুন।';
      });
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  String _money(dynamic value) {
    if (value == null) return 'তথ্য নেই';
    return '৳ ${value.toString()}';
  }

  Widget _detail(String label, dynamic value) {
    if (value == null || value.toString().trim().isEmpty) {
      return const SizedBox.shrink();
    }
    return Padding(
      padding: const EdgeInsets.only(top: 5),
      child: Text(
        '$label: $value',
        style: const TextStyle(fontSize: 13, color: Color(0xFF486581)),
      ),
    );
  }

  Widget _medicineCard(Map<String, dynamic> item) {
    final company = item['pharma_companies'];
    final companyName = company is Map ? company['name'] : null;

    return Card(
      margin: const EdgeInsets.only(bottom: 12),
      elevation: 1,
      color: Colors.white,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
      child: Padding(
        padding: const EdgeInsets.all(15),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              (item['brand_name'] ?? 'নাম নেই').toString(),
              style: const TextStyle(
                fontSize: 17,
                fontWeight: FontWeight.w800,
                color: Color(0xFF102A43),
              ),
            ),
            if (companyName != null) _detail('কোম্পানি', companyName),
            _detail('জেনেরিক', item['generic_name']),
            _detail('Strength', item['strength']),
            _detail('Dosage form', item['dosage_form']),
            _detail('ব্যবহার', item['use_for']),
            _detail('বিবরণ', item['description']),
            _detail('Therapeutic system', item['therapeutic_system']),
            _detail('Barcode', item['barcode']),
            _detail('DGDA / DAR', item['registration_number']),
            const Divider(height: 22),
            Wrap(
              spacing: 18,
              runSpacing: 8,
              children: [
                Text(
                  'প্রতি পিস: ${_money(item['unit_mrp'])}',
                  style: const TextStyle(fontWeight: FontWeight.w700),
                ),
                Text(
                  'প্যাক/বক্স: ${_money(item['pack_mrp'])}',
                  style: const TextStyle(fontWeight: FontWeight.w700),
                ),
              ],
            ),
            _detail('প্যাকের পরিমাণ', item['units_per_pack']),
            _detail('প্যাকের নাম', item['pack_label']),
            if (item['data_status'] != null)
              Align(
                alignment: Alignment.centerRight,
                child: Chip(
                  label: Text(item['data_status'].toString()),
                  visualDensity: VisualDensity.compact,
                ),
              ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFF3F6F8),
      appBar: AppBar(
        title: const Text('ওষুধের Master তালিকা'),
        backgroundColor: const Color(0xFF102A43),
        foregroundColor: Colors.white,
      ),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          SegmentedButton<String>(
            segments: const [
              ButtonSegment(value: 'brand', label: Text('ব্র্যান্ড')),
              ButtonSegment(value: 'generic', label: Text('জেনেরিক')),
              ButtonSegment(value: 'company', label: Text('কোম্পানি')),
            ],
            selected: {_mode},
            onSelectionChanged: (value) {
              setState(() => _mode = value.first);
            },
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _searchController,
            textInputAction: TextInputAction.search,
            onSubmitted: (_) => _search(),
            decoration: InputDecoration(
              hintText: _mode == 'brand'
                  ? 'ওষুধের ব্র্যান্ড লিখুন'
                  : _mode == 'generic'
                      ? 'জেনেরিক নাম লিখুন'
                      : 'কোম্পানির নাম লিখুন',
              prefixIcon: const Icon(Icons.search_rounded),
              suffixIcon: IconButton(
                onPressed: () {
                  _searchController.clear();
                  setState(() {
                    _results = [];
                    _error = null;
                  });
                },
                icon: const Icon(Icons.clear_rounded),
              ),
              filled: true,
              fillColor: Colors.white,
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(12),
                borderSide: BorderSide.none,
              ),
            ),
          ),
          const SizedBox(height: 10),
          SizedBox(
            height: 48,
            child: FilledButton.icon(
              onPressed: _loading ? null : _search,
              icon: const Icon(Icons.search),
              label: const Text('ওষুধ খুঁজুন'),
            ),
          ),
          const SizedBox(height: 16),
          if (_loading)
            const Center(
              child: Padding(
                padding: EdgeInsets.all(24),
                child: CircularProgressIndicator(),
              ),
            ),
          if (_error != null)
            Padding(
              padding: const EdgeInsets.all(12),
              child: Text(
                _error!,
                textAlign: TextAlign.center,
                style: const TextStyle(color: Colors.red),
              ),
            ),
          if (_results.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: Text(
                'মোট ${_results.length}টি ফলাফল',
                style: const TextStyle(fontWeight: FontWeight.w700),
              ),
            ),
          ..._results.map(_medicineCard),
        ],
      ),
    );
  }
}
