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

  Future<void> _search(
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
          'pharma_companies(name)',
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
    });

    if (_results.isEmpty) {
      setState(() => _error = 'কোনো মিল পাওয়া যায়নি।');
    }
  } catch (e) {
    if (!mounted) return;

    setState(() {
      _error =
          'Medicine Master Database পাওয়া যাচ্ছে না। SQL migration Run হয়েছে কি না যাচাই করুন।';
    });
  } finally {
    if (mounted) {
      setState(() => _loading = false);
    }
  }
}
) async {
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
          .select('id, brand_name, generic_name, strength, dosage_form, '
              'registration_number, pack_label, units_per_pack, unit_mrp, '
              'pack_mrp, description, therapeutic_system, use_for, barcode, '
              'pharma_companies(name)');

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
      });
      if (_results.isEmpty) {
        setState(() => _error = 'কোনো মিল পাওয়া যায়নি।');
      }
    } catch (e) {
      if (!mounted) return;
      setState(() => _error =
          'Medicine Master Database পাওয়া যাচ্ছে না। SQL migration Run হয়েছে কি না যাচাই করুন।');
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  String _money(dynamic value) {
    if (value == null) return 'তথ্য নেই';
    final number = num.tryParse(value.toString());
    if (number == null) return 'তথ্য নেই';
    return '৳${number.toStringAsFixed(2)}';
  }

  String _company(Map<String, dynamic> row) {
    final company = row['pharma_companies'];
    if (company is Map && company['name'] != null) {
      return company['name'].toString();
    }
    return 'কোম্পানির তথ্য নেই';
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final wide = MediaQuery.sizeOf(context).width >= 760;
    return SingleChildScrollView(
      padding: EdgeInsets.all(wide ? 28 : 16),
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 1100),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                'Medicine Master & Price Directory',
                style: TextStyle(
                  fontSize: 24,
                  fontWeight: FontWeight.w800,
                  color: Color(0xFF102A43),
                ),
              ),
              const SizedBox(height: 6),
              const Text(
                'স্টক থাকুক বা না থাকুক—বাংলাদেশের ওষুধ, জেনেরিক, কোম্পানি ও প্রকাশিত MRP খুঁজুন।',
                style: TextStyle(color: Color(0xFF627D98), height: 1.5),
              ),
              const SizedBox(height: 20),
              Card(
                elevation: 0,
                color: Colors.white,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(16),
                  side: const BorderSide(color: Color(0xFFE3EAF0)),
                ),
                child: Padding(
                  padding: const EdgeInsets.all(18),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Wrap(
                        spacing: 8,
                        runSpacing: 8,
                        children: [
                          _modeChip('ওষুধের নাম', 'brand'),
                          _modeChip('জেনেরিক নাম', 'generic'),
                          _modeChip('কোম্পানির নাম', 'company'),
                        ],
                      ),
                      const SizedBox(height: 14),
                      TextField(
                        controller: _searchController,
                        textInputAction: TextInputAction.search,
                        onSubmitted: (_) => _search(),
                        decoration: InputDecoration(
                          hintText: _mode == 'brand'
                              ? 'যেমন: Napa 500 mg'
                              : _mode == 'generic'
                                  ? 'যেমন: Paracetamol'
                                  : 'যেমন: Beximco Pharmaceuticals',
                          prefixIcon: const Icon(Icons.search_rounded),
                          border: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(12),
                          ),
                        ),
                      ),
                      const SizedBox(height: 12),
                      FilledButton.icon(
                        onPressed: _loading ? null : _search,
                        icon: _loading
                            ? const SizedBox(
                                width: 18,
                                height: 18,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                  color: Colors.white,
                                ),
                              )
                            : const Icon(Icons.search_rounded),
                        label: Text(_loading ? 'খোঁজা হচ্ছে...' : 'ওষুধ খুঁজুন'),
                        style: FilledButton.styleFrom(
                          backgroundColor: const Color(0xFF087F8C),
                          padding: const EdgeInsets.symmetric(vertical: 14),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 16),
              if (_error != null)
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(
                    color: const Color(0xFFFFF7E6),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Text(_error!,
                      style: const TextStyle(color: Color(0xFF805B18))),
                ),
              if (_results.isNotEmpty) ...[
                Text(
                  'পাওয়া গেছে: ${_results.length}টি',
                  style: const TextStyle(
                    fontWeight: FontWeight.w700,
                    color: Color(0xFF102A43),
                  ),
                ),
                const SizedBox(height: 10),
                for (final row in _results) _medicineCard(row),
              ],
              const SizedBox(height: 18),
              const Text(
                'দ্রষ্টব্য: এই তালিকা Master Database; এখানে কোনো পণ্য খুঁজলে Stock-এ যোগ হয় না। মূল্য কেবল উৎসে পাওয়া ও যাচাইকৃত হলে দেখানো হবে।',
                style: TextStyle(fontSize: 12, color: Color(0xFF627D98)),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _modeChip(String label, String value) {
    final selected = _mode == value;
    return ChoiceChip(
      label: Text(label),
      selected: selected,
      onSelected: (_) => setState(() {
        _mode = value;
        _results = [];
        _error = null;
      }),
      selectedColor: const Color(0xFFD9F1EE),
      labelStyle: TextStyle(
        color: selected ? const Color(0xFF075E66) : const Color(0xFF486581),
        fontWeight: FontWeight.w600,
      ),
    );
  }

  Widget _medicineCard(Map<String, dynamic> row) {
    final strength = row['strength']?.toString() ?? '';
    final form = row['dosage_form']?.toString() ?? '';
    final pack = row['pack_label']?.toString() ?? '';
    final units = row['units_per_pack']?.toString() ?? '';

    return Card(
      elevation: 0,
      margin: const EdgeInsets.only(bottom: 10),
      color: Colors.white,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(14),
        side: const BorderSide(color: Color(0xFFE3EAF0)),
      ),
      child: Padding(
        padding: const EdgeInsets.all(15),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              row['brand_name']?.toString() ?? 'নাম নেই',
              style: const TextStyle(
                fontSize: 17,
                fontWeight: FontWeight.w800,
                color: Color(0xFF102A43),
              ),
            ),
            const SizedBox(height: 4),
            Text(_company(row),
                style: const TextStyle(
                    color: Color(0xFF087F8C), fontWeight: FontWeight.w600)),
            if ((row['generic_name'] ?? '').toString().isNotEmpty)
              Text('জেনেরিক: ${row['generic_name']}'),
            Text(
              [strength, form].where((v) => v.isNotEmpty).join(' • '),
              style: const TextStyle(color: Color(0xFF627D98)),
            ),
            const Divider(height: 20),
            Wrap(
              spacing: 22,
              runSpacing: 10,
              children: [
                _price('প্রতি পিসের MRP', _money(row['unit_mrp'])),
                _price(
                  pack.isNotEmpty ? 'প্রতি $pack' : 'প্যাকেটের MRP',
                  _money(row['pack_mrp']),
                ),
                if (units.isNotEmpty)
                  _price('প্যাকেটে পিস', units),
              ],
            ),
            if ((row['registration_number'] ?? '').toString().isNotEmpty)
              Padding(
                padding: const EdgeInsets.only(top: 9),
                child: Text('DGDA/DAR: ${row['registration_number']}',
                    style: const TextStyle(
                        fontSize: 11, color: Color(0xFF627D98))),
              ),
            if ((row['use_for'] ?? '').toString().trim().isNotEmpty) ...[
              const SizedBox(height: 8),
              _detail('ব্যবহার / প্রয়োগ', row['use_for'].toString()),
            ],
            if ((row['description'] ?? '').toString().trim().isNotEmpty) ...[
              const SizedBox(height: 8),
              _detail('বিবরণ', row['description'].toString()),
            ],
            if ((row['therapeutic_system'] ?? '').toString().trim().isNotEmpty) ...[
              const SizedBox(height: 8),
              _detail('ওষুধের ধরন', row['therapeutic_system'].toString()),
            ],
            if ((row['barcode'] ?? '').toString().trim().isNotEmpty) ...[
              const SizedBox(height: 8),
              _detail('বারকোড', row['barcode'].toString()),
            ],
            const SizedBox(height: 9),
            const Align(
              alignment: Alignment.centerRight,
              child: Text(
                'Master তথ্য • Stock থেকে আলাদা',
                style: TextStyle(fontSize: 11, color: Color(0xFF627D98)),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _detail(String label, String value) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(label,
            style: const TextStyle(
                fontSize: 11, color: Color(0xFF627D98))),
        const SizedBox(height: 2),
        Text(value,
            style: const TextStyle(
                fontSize: 13, color: Color(0xFF334E68), height: 1.4)),
      ],
    );
  }

  Widget _price(String label, String value) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(label,
            style: const TextStyle(
                fontSize: 11, color: Color(0xFF627D98))),
        const SizedBox(height: 3),
        Text(value,
            style: const TextStyle(
                fontWeight: FontWeight.w800,
                color: Color(0xFF102A43))),
      ],
    );
  }
}
