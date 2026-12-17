import 'dart:async';
import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

class PublicMedicineWebsite extends StatefulWidget {
  const PublicMedicineWebsite({super.key});
  @override
  State<PublicMedicineWebsite> createState() => _PublicMedicineWebsiteState();
}

class _PublicMedicineWebsiteState extends State<PublicMedicineWebsite> {
  final _search = TextEditingController();
  final _focus = FocusNode();
  final _pageScroll = ScrollController(initialScrollOffset: 0, keepScrollOffset: false);
  Timer? _timer;
  bool _loading = false;
  String? _error;
  List<Map<String, dynamic>> _results = [];
  Map<String, dynamic>? _selected;
  int _request = 0;
  final List<Map<String, dynamic>> _catalog = [];
  List<Map<String, dynamic>> _companies = [];
  bool _catalogLoading = false;
  bool _catalogHasMore = true;
  int _catalogOffset = 0;
  int _catalogRequest = 0;
  String? _companyFilter;
  bool _profileLoading = false;
  List<Map<String, dynamic>> _variants = [];
  bool _variantsLoading = false;
  int _variantRequest = 0;
  bool _englishDetails = false;

  @override
  void initState() {
    super.initState();
    _loadCompanies();
    _loadCatalog();
  }

  Future<void> _loadCompanies() async {
    try {
      final client = Supabase.instance.client;
      final all = <Map<String, dynamic>>[];
      for (var offset = 0; ; offset += 1000) {
        final rows = await client
            .from('pharma_companies')
            .select('id,name')
            .eq('is_active', true)
            .order('display_order')
            .order('name')
            .range(offset, offset + 999);
        all.addAll(List<Map<String, dynamic>>.from(rows));
        if (rows.length < 1000) break;
      }
      if (!mounted) return;
      setState(() => _companies = all);
    } catch (_) {
      // Keep the catalogue usable even if the company directory is temporarily unavailable.
    }
  }

  Future<void> _loadCatalog({bool reset = false}) async {
    if ((!reset && _catalogLoading) || (!reset && !_catalogHasMore)) return;

    final request = ++_catalogRequest;
    final filter = _companyFilter;
    if (reset) {
      _catalogOffset = 0;
      _catalogHasMore = true;
      _catalog.clear();
    }
    final offset = _catalogOffset;
    setState(() => _catalogLoading = true);

    try {
      var query = Supabase.instance.client
          .from('medicine_master')
          .select('id,company_id,brand_name,generic_name,strength,dosage_form,description,use_for,registration_number,therapeutic_system,unit_mrp,pack_mrp,pack_label,units_per_pack,source_name,source_url,pharma_companies(name,source_url)')
          .eq('is_active', true)
          .eq('data_status', 'verified')
          .not('verified_at', 'is', null);
      if (filter != null) query = query.eq('company_id', filter);
      final rows = await query
          .order('brand_name')
          .range(offset, offset + 39);
      if (!mounted || request != _catalogRequest) return;
      final page = List<Map<String, dynamic>>.from(rows);
      _sortMedicineRows(page);
      setState(() {
        _catalog.addAll(page);
        _sortMedicineRows(_catalog);
        _catalogOffset = offset + page.length;
        _catalogHasMore = page.length == 40;
      });
    } catch (_) {
      if (mounted && request == _catalogRequest) {
        setState(() => _catalogHasMore = false);
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('ওষুধের ক্যাটালগ লোড করা যায়নি। পরে আবার চেষ্টা করুন।')),
        );
      }
    } finally {
      if (mounted && request == _catalogRequest) {
        setState(() => _catalogLoading = false);
      }
    }
  }

  void _showAllProducts() {
    setState(() {
      _companyFilter = null;
      _selected = null;
      _search.clear();
      _results = [];
      _error = null;
    });
    _loadCatalog(reset: true);
  }

  void _showCompany(Map<String, dynamic> company) {
    setState(() {
      _companyFilter = company['id'].toString();
      _selected = null;
      _search.clear();
      _results = [];
      _error = null;
    });
    _loadCatalog(reset: true);
  }


  Future<void> _showCompanyProfile(Map<String, dynamic> company) async {
    if (_profileLoading) return;
    setState(() => _profileLoading = true);
    Map<String, dynamic>? profile;
    try {
      profile = await Supabase.instance.client
          .from('pharma_company_profiles')
          .select('overview,founded_year,headquarters,website,contact_info,product_categories,product_counts,catalog_url,source_name,source_url')
          .eq('company_id', company['id'])
          .eq('is_published', true)
          .maybeSingle();
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('কোম্পানির তথ্য এখন পাওয়া যাচ্ছে না। পরে আবার চেষ্টা করুন।')),
        );
      }
      return;
    } finally {
      if (mounted) setState(() => _profileLoading = false);
    }
    if (!mounted) return;
    final categories = profile?['product_categories'] is List
        ? List<String>.from(profile!['product_categories'])
        : <String>[];
    final name = _v(company['name']);
    Widget info(String label, dynamic value) {
      final valueText = _v(value);
      if (valueText.isEmpty) return const SizedBox.shrink();
      return Padding(
        padding: const EdgeInsets.only(bottom: 12),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(label, style: const TextStyle(color: muted, fontSize: 11, fontWeight: FontWeight.w700)),
          const SizedBox(height: 3),
          SelectableText(valueText, style: const TextStyle(color: navy, fontSize: 13, height: 1.5)),
        ]),
      );
    }
    await showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(name, style: const TextStyle(color: navy, fontWeight: FontWeight.w900)),
        content: SizedBox(
          width: 560,
          child: SingleChildScrollView(
            child: profile == null
              ? const Text('এই কোম্পানির বিস্তারিত তথ্য এখনো প্রকাশ করা হয়নি। তথ্য যুক্ত হলে এখানে দেখা যাবে।')
              : Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
                  info('কোম্পানির পরিচিতি', profile['overview']),
                  info('প্রতিষ্ঠার বছর', profile['founded_year']),
                  info('প্রধান কার্যালয়', profile['headquarters']),
                  info('ওয়েবসাইট', profile['website']),
                  info('যোগাযোগ', profile['contact_info']),
                  if (categories.isNotEmpty) ...[
                    const Text('পণ্যের বিভাগ', style: TextStyle(color: navy, fontWeight: FontWeight.w800)),
                    const SizedBox(height: 8),
                    Wrap(spacing: 7, runSpacing: 7, children: categories.map((item) =>
                      Chip(label: Text(item), visualDensity: VisualDensity.compact)).toList()),
                    const SizedBox(height: 12),
                  ],
                  info('বিভাগভিত্তিক পণ্যের সংখ্যা', profile['product_counts']),
                  info('পণ্য ক্যাটালগ', profile['catalog_url']),
                  info('তথ্যের উৎস', profile['source_name']),
                  info('উৎসের লিংক', profile['source_url']),
                ]),
          ),
        ),
        actions: [TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('বন্ধ করুন'))],
      ),
    );
  }

  Widget _companyCard(Map<String, dynamic> company, int index) {
    final colors = const [Color(0xFFE9F4FF), Color(0xFFE9F8F3), Color(0xFFF3EDFF), Color(0xFFFFF3E8)];
    return SizedBox(
      width: 178,
      child: InkWell(
        borderRadius: BorderRadius.circular(17),
        onTap: () => _showCompany(company),
        child: Container(
          padding: const EdgeInsets.all(15),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(17),
            border: Border.all(color: const Color(0xFFE2EAF0)),
            boxShadow: const [BoxShadow(color: Color(0x0712344A), blurRadius: 16, offset: Offset(0, 5))],
          ),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Container(width: 42, height: 42,
              decoration: BoxDecoration(color: colors[index % colors.length], borderRadius: BorderRadius.circular(13)),
              child: const Icon(Icons.factory_outlined, color: navy, size: 23)),
            const SizedBox(height: 12),
            Text(_v(company['name']), maxLines: 2, overflow: TextOverflow.ellipsis,
              style: const TextStyle(color: navy, fontWeight: FontWeight.w800, fontSize: 13, height: 1.3)),
            const SizedBox(height: 5),
            const Text('এই প্রতিষ্ঠানের ওষুধ দেখুন', style: TextStyle(color: muted, fontSize: 10)),
          ]),
        ),
      ),
    );
  }

  Widget _productCard(Map<String, dynamic> item, int index) {
    final company = item['pharma_companies'];
    final companyName = company is Map ? _v(company['name']) : '';
    final colors = const [Color(0xFFEAF5F4), Color(0xFFEEF2FF), Color(0xFFFFF3E8), Color(0xFFF2EDFF)];
    return InkWell(
      borderRadius: BorderRadius.circular(18),
      onTap: () => _openMedicine(item),
      child: Container(
        padding: const EdgeInsets.all(15),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(18),
          border: Border.all(color: const Color(0xFFE2EAF0)),
          boxShadow: const [BoxShadow(color: Color(0x0712344A), blurRadius: 18, offset: Offset(0, 6))],
        ),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            Container(width: 42, height: 42,
              decoration: BoxDecoration(color: colors[index % colors.length], borderRadius: BorderRadius.circular(13)),
              child: const Icon(Icons.medication_rounded, color: teal, size: 24)),
            const Spacer(),
            const Icon(Icons.verified_rounded, color: Color(0xFF219A79), size: 17),
          ]),
          const SizedBox(height: 13),
          Text(_v(item['brand_name']), maxLines: 2, overflow: TextOverflow.ellipsis,
            style: const TextStyle(color: navy, fontSize: 15, fontWeight: FontWeight.w900, height: 1.2)),
          if (_v(item['generic_name']).isNotEmpty) ...[
            const SizedBox(height: 5),
            Text(_v(item['generic_name']), maxLines: 2, overflow: TextOverflow.ellipsis,
              style: const TextStyle(color: muted, fontSize: 11, height: 1.3)),
          ],
          const Spacer(),
          if (_v(item['strength']).isNotEmpty || _v(item['dosage_form']).isNotEmpty)
            Text([_v(item['strength']), _v(item['dosage_form'])].where((x) => x.isNotEmpty).join(' • '),
              maxLines: 1, overflow: TextOverflow.ellipsis,
              style: const TextStyle(color: Color(0xFF8295A0), fontSize: 10)),
          const SizedBox(height: 9),
          Row(children: [
            const Text('খুচরা মূল্য', style: TextStyle(color: muted, fontSize: 10, fontWeight: FontWeight.w700)),
            const Spacer(),
            Text(item['pack_mrp'] == null ? 'তথ্য নেই' : '৳ ${_v(item['pack_mrp'])}',
              style: const TextStyle(color: navy, fontSize: 12, fontWeight: FontWeight.w900)),
          ]),
        ]),
      ),
    );
  }

  static const navy = Color(0xFF12344A);
  static const teal = Color(0xFF087F8C);
  static const muted = Color(0xFF647B8B);

  @override
  void dispose() {
    _timer?.cancel();
    _search.dispose();
    _focus.dispose();
    _pageScroll.dispose();
    super.dispose();
  }

  void _openMedicine(Map<String, dynamic> item) {
    FocusScope.of(context).unfocus();
    setState(() {
      _selected = item;
      _results = [];
      _error = null;
      _variants = [];
      _variantsLoading = true;
    });
    _loadMedicineVariants(item);
  }

  void _closeMedicine() {
    if (_selected == null) return;
    setState(() {
      _selected = null;
      _variants = [];
      _variantsLoading = false;
    });
  }

  void _changed(String value) {
    _timer?.cancel();
    _request++;
    if (value.trim().isEmpty) {
      setState(() { _results = []; _selected = null; _error = null; _loading = false; });
      return;
    }
    setState(() { _loading = true; _error = null; _selected = null; });
    _timer = Timer(const Duration(milliseconds: 280), () => _find(value));
  }

  Future<void> _find(String raw) async {
    final term = raw.replaceAll(RegExp(r'[^a-zA-Z0-9\u0980-\u09FF\s-]'), ' ').replaceAll(RegExp(r'\s+'), ' ').trim();
    if (term.isEmpty) return;
    final request = ++_request;
    setState(() { _loading = true; _error = null; _selected = null; });
    try {
      // Match company names as well as medicine fields in the same smart search.
      List<String> companyIds = [];
      try {
        final companies = await Supabase.instance.client
            .from('pharma_companies')
            .select('id')
            .eq('is_active', true)
            .not('verified_at', 'is', null)
            .ilike('name', '%$term%')
            .limit(100);
        companyIds = List<Map<String, dynamic>>.from(companies)
            .map((row) => row['id'].toString())
            .where((id) => id.isNotEmpty)
            .toList();
      } catch (_) {
        // Medicine-name search remains available if company lookup is unavailable.
      }
      if (!mounted || request != _request) return;
      // If a pack volume is typed (for example 60 ml), search the same
      // product name without that volume too, so all pack-size variants
      // such as 60 ml and 100 ml appear together in the results.
      final brandTerm = term
          .replaceAll(RegExp(r'\b\d+(?:\.\d+)?\s*ml\b', caseSensitive: false), ' ')
          .replaceAll(RegExp(r'\s+'), ' ')
          .trim();
      final filters = <String>[
        'brand_name.ilike.%${brandTerm.isEmpty ? term : brandTerm}%',
        'generic_name.ilike.%$term%',
        'strength.ilike.%$term%',
        'dosage_form.ilike.%$term%',
        'use_for.ilike.%$term%',
        'description.ilike.%$term%',
        'registration_number.ilike.%$term%',
        'therapeutic_system.ilike.%$term%',
        if (companyIds.isNotEmpty) 'company_id.in.(' + companyIds.join(',') + ')',
      ].join(',');
      final rows = await Supabase.instance.client.from('medicine_master').select(
        'id,company_id,brand_name,generic_name,strength,dosage_form,description,use_for,registration_number,therapeutic_system,unit_mrp,pack_mrp,pack_label,units_per_pack,source_name,source_url,verified_at,pharma_companies(name,source_name,source_url)')
        .eq('is_active', true)
        .eq('data_status', 'verified')
        .not('verified_at', 'is', null)
        .or(filters)
        .order('brand_name')
        .limit(15);
      if (!mounted || request != _request) return;
      setState(() {
        _results = List<Map<String, dynamic>>.from(rows);
        _sortMedicineRows(_results);
        _error = _results.isEmpty ? 'কোনো মিল পাওয়া যায়নি। বানান যাচাই করে আবার চেষ্টা করুন।' : null;
      });
    } catch (_) {
      if (!mounted || request != _request) return;
      setState(() { _results = []; _error = 'এই মুহূর্তে ওষুধের তথ্য পাওয়া যাচ্ছে না। কিছুক্ষণ পর আবার চেষ্টা করুন।'; });
    } finally {
      if (mounted && request == _request) setState(() => _loading = false);
    }
  }

  String _medicineFamilyKey(Map<String, dynamic> item) {
    final brand = _v(item['brand_name']).trim().toLowerCase();
    if (brand.isEmpty) return '';
    return brand.split(RegExp(r'\s+')).first.replaceAll(RegExp(r'[^a-z0-9]'), '');
  }

  String _brandFamilyKey(String value) {
    var brand = value.trim().toLowerCase().replaceAll(RegExp(r'\s+'), ' ');
    // Strength and dosage-form suffixes are options of the same brand.
    brand = brand.replaceFirst(
      RegExp(r'\s+\d+(?:[.,]\d+)?\s*(?:mg|mcg|µg|g|ml|iu)?\s*$', caseSensitive: false),
      '',
    );
    brand = brand.replaceFirst(
      RegExp(r'\s+(?:inj(?:ection)?|tab(?:let)?|cap(?:sule)?|syr(?:up)?|susp(?:ension)?)\s*$',
          caseSensitive: false),
      '',
    );
    return brand.trim();
  }

  Future<void> _loadMedicineVariants(Map<String, dynamic> item) async {
    final request = ++_variantRequest;
    final companyId = _v(item['company_id']);
    final familyKey = _brandFamilyKey(_v(item['brand_name']));
    final currentId = _v(item['id']);
    if (companyId.isEmpty || familyKey.isEmpty) {
      if (mounted && request == _variantRequest) {
        setState(() { _variants = []; _variantsLoading = false; });
      }
      return;
    }
    try {
      final rows = await Supabase.instance.client
          .from('medicine_master')
          .select('id,company_id,brand_name,generic_name,strength,dosage_form,description,use_for,registration_number,therapeutic_system,unit_mrp,pack_mrp,pack_label,units_per_pack,source_name,source_url,verified_at,pharma_companies(name,source_name,source_url)')
          .eq('company_id', companyId)
          .eq('is_active', true)
          .eq('data_status', 'verified')
          .not('verified_at', 'is', null)
          .ilike('brand_name', '$familyKey%')
          .order('brand_name')
          .limit(100);
      if (!mounted || request != _variantRequest) return;
      final variants = List<Map<String, dynamic>>.from(rows)
          .where((row) =>
              _v(row['id']) != currentId &&
              _brandFamilyKey(_v(row['brand_name'])) == familyKey)
          .toList();
      _sortMedicineRows(variants);
      setState(() { _variants = variants; _variantsLoading = false; });
    } catch (_) {
      if (mounted && request == _variantRequest) {
        setState(() { _variants = []; _variantsLoading = false; });
      }
    }
  }

  Widget _medicineVariants() {
    if (_variantsLoading) {
      return const Padding(
        padding: EdgeInsets.symmetric(vertical: 10),
        child: Center(child: CircularProgressIndicator(strokeWidth: 2, color: teal)),
      );
    }
    if (_variants.isEmpty) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.only(top: 12, bottom: 8),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        const Text('Also available as',
          style: TextStyle(color: navy, fontSize: 12, fontWeight: FontWeight.w900)),
        const SizedBox(height: 8),
        LayoutBuilder(builder: (context, constraints) {
          final columns = _variants.length > 4 ? 3 : 2;
          final tileWidth = (constraints.maxWidth - 8 * (columns - 1)) / columns;
          const colors = [Color(0xFFE7F4FF), Color(0xFFFFF0E4), Color(0xFFE9F7EF), Color(0xFFF1EBFF)];
          return Wrap(spacing: 8, runSpacing: 8, children: [
            for (var i = 0; i < _variants.length; i++)
              SizedBox(
                width: tileWidth,
                child: Material(
                  color: colors[i % colors.length],
                  borderRadius: BorderRadius.circular(10),
                  child: InkWell(
                    borderRadius: BorderRadius.circular(10),
                    onTap: () => _openMedicine(_variants[i]),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 9),
                      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        Text(_v(_variants[i]['brand_name']),
                          maxLines: 1, overflow: TextOverflow.ellipsis,
                          style: const TextStyle(color: navy, fontSize: 11, fontWeight: FontWeight.w900)),
                        const SizedBox(height: 4),
                        Row(children: [
                          Expanded(child: Text(
                            [_v(_variants[i]['strength']), _v(_variants[i]['dosage_form'])]
                              .where((part) => part.isNotEmpty).join(' • '),
                            maxLines: 1, overflow: TextOverflow.ellipsis,
                            style: const TextStyle(color: teal, fontSize: 10, fontWeight: FontWeight.w800))),
                          const Icon(Icons.chevron_right_rounded, color: teal, size: 16),
                        ]),
                      ]),
                    ),
                  ),
                ),
              ),
          ]);
        }),
      ]),
    );
  }

  String _sortForm(dynamic value) {
    final form = _v(value).trim().toLowerCase();
    // Sort by the full English dosage-form name, regardless of stored casing.
    if (form.contains('capsule')) return 'capsule';
    if (form.contains('cream')) return 'cream';
    if (form.contains('drop')) return 'drop';
    if (form.contains('injection')) return 'injection';
    if (form.contains('ointment')) return 'ointment';
    if (form.contains('powder')) return 'powder';
    if (form.contains('solution')) return 'solution';
    if (form.contains('suspension')) return 'suspension';
    if (form.contains('syrup')) return 'syrup';
    if (form.contains('tablet')) return 'tablet';
    return form;
  }

  double _strengthNumber(dynamic value) {
    final normalized = _v(value).replaceAll(',', '.');
    final match = RegExp(r'([0-9]+(?:\\.[0-9]+)?)').firstMatch(normalized);
    return match == null
        ? double.infinity
        : (double.tryParse(match.group(1)!) ?? double.infinity);
  }

  String _brandSortKey(Map<String, dynamic> item) {
    final brand = _v(item['brand_name']).toLowerCase().trim();
    final strength = _v(item['strength']).replaceAll(',', '.');
    final number = RegExp(r'([0-9]+(?:\\.[0-9]+)?)')
        .firstMatch(strength)?.group(1);
    if (number == null) return brand;
    // Remove a trailing strength from names such as "Nexum 20" so
    // all strength variants are grouped under the same brand.
    return brand
        .replaceFirst(RegExp(r'\\s+' + RegExp.escape(number) + r'\\s*$'), '')
        .trim();
  }

  List<int> _packSortKey(dynamic value) {
    final label = _v(value).toLowerCase().replaceAll(',', '.');
    final match = RegExp(r'(\\d+)\\s*[x×]\\s*(\\d+)')
        .firstMatch(label);
    if (match != null) {
      return [
        int.tryParse(match.group(1)!) ?? 0,
        int.tryParse(match.group(2)!) ?? 0,
      ];
    }
    final numbers = RegExp(r'\\d+').allMatches(label)
        .map((m) => int.tryParse(m.group(0)!) ?? 0)
        .toList();
    return numbers.isEmpty ? [1 << 30, 1 << 30] : numbers;
  }

  void _sortMedicineRows(List<Map<String, dynamic>> rows) {
    rows.sort((a, b) {
      final brand = _brandSortKey(a).compareTo(_brandSortKey(b));
      if (brand != 0) return brand;
      final form = _sortForm(a['dosage_form']).compareTo(_sortForm(b['dosage_form']));
      if (form != 0) return form;
      final strength = _strengthNumber(a['strength']).compareTo(_strengthNumber(b['strength']));
      if (strength != 0) return strength;
      return _v(a['pack_label']).compareTo(_v(b['pack_label']));
    });
  }

  String _v(dynamic value) => value == null || value.toString().trim().isEmpty ? '' : value.toString();
  String _money(dynamic value) => _v(value).isEmpty ? 'তথ্য দেওয়া হয়নি' : '৳ ' + _v(value);

  void _clear() {
    _timer?.cancel();
    _request++;
    _search.clear();
    setState(() { _results = []; _selected = null; _error = null; _loading = false; });
    _focus.requestFocus();
  }

  Widget _searchBox() => Container(
    decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(17),
      border: Border.all(color: const Color(0xFFDCE7EC)),
      boxShadow: const [BoxShadow(color: Color(0x0B163B4D), blurRadius: 24, offset: Offset(0, 8))]),
    child: TextField(
      controller: _search, focusNode: _focus, onChanged: _changed,
      textInputAction: TextInputAction.search,
      onSubmitted: (v) { _timer?.cancel(); _find(v); },
      decoration: InputDecoration(
        hintText: 'ওষুধের নাম বা প্রস্তুতকারক প্রতিষ্ঠানের নাম লিখুন',
        hintStyle: const TextStyle(color: Color(0xFF91A3AE), fontSize: 14),
        prefixIcon: const Icon(Icons.search_rounded, color: teal, size: 25),
        suffixIcon: _search.text.isEmpty ? null : IconButton(onPressed: _clear, icon: const Icon(Icons.close_rounded)),
        border: InputBorder.none, contentPadding: const EdgeInsets.symmetric(vertical: 21, horizontal: 14)),
    ),
  );

  Widget _suggestion(Map<String, dynamic> item) {
    final company = item['pharma_companies'];
    final companyName = company is Map ? _v(company['name']) : '';
    final meta = [ _v(item['strength']), _v(item['dosage_form']) ].where((e) => e.isNotEmpty).join(' • ');
    return Material(
      color: Colors.white,
      child: InkWell(
        onTap: () => _openMedicine(item),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 17, vertical: 15),
          child: Row(children: [
            Container(width: 42, height: 42, decoration: BoxDecoration(color: const Color(0xFFEAF5F5), borderRadius: BorderRadius.circular(12)),
              child: const Icon(Icons.medication_outlined, color: teal)),
            const SizedBox(width: 13),
            Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(_v(item['brand_name']), style: const TextStyle(fontWeight: FontWeight.w800, color: navy, fontSize: 15)),
              if (_v(item['generic_name']).isNotEmpty) Padding(padding: const EdgeInsets.only(top: 3),
                child: Text(_v(item['generic_name']), style: const TextStyle(color: muted, fontSize: 12))),
              if (meta.isNotEmpty) Padding(padding: const EdgeInsets.only(top: 3),
                child: Text(meta, style: const TextStyle(color: Color(0xFF8295A0), fontSize: 11))),
            ])),
            const Icon(Icons.chevron_right_rounded, color: Color(0xFF91A3AE)),
          ]),
        ),
      ),
    );
  }

  Widget _suggestions() {
    if (_results.isEmpty && _error == null && !_loading) return const SizedBox.shrink();
    return Container(
      margin: const EdgeInsets.only(top: 10),
      decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(16), border: Border.all(color: const Color(0xFFDCE7EC))),
      child: Column(children: [
        if (_loading) const Padding(padding: EdgeInsets.all(18), child: CircularProgressIndicator(strokeWidth: 2, color: teal)),
        if (_error != null) Padding(padding: const EdgeInsets.all(18), child: Text(_error!, textAlign: TextAlign.center, style: const TextStyle(color: muted, fontSize: 13))),
        if (_results.isNotEmpty) ...[
          Padding(padding: const EdgeInsets.fromLTRB(17, 13, 17, 8), child: Row(children: [
            const Text('খোঁজার ফলাফল', style: TextStyle(color: navy, fontWeight: FontWeight.w800, fontSize: 13)),
            const Spacer(), Text(_results.length.toString() + 'টি', style: const TextStyle(color: muted, fontSize: 12)),
          ])),
          const Divider(height: 1, color: Color(0xFFEDF1F3)),
          for (var i = 0; i < _results.length; i++) ...[
            _suggestion(_results[i]),
            if (i != _results.length - 1) const Divider(height: 1, indent: 72, color: Color(0xFFEDF1F3)),
          ],
        ],
      ]),
    );
  }

  Widget _detailRow(String label, dynamic value, {Color background = const Color(0xFFF4F7FA)}) {
    final text = _v(value);
    if (text.isEmpty) return const SizedBox.shrink();
    return Container(width: double.infinity, margin: const EdgeInsets.only(bottom: 9),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 11),
      decoration: BoxDecoration(color: background, borderRadius: BorderRadius.circular(11)),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(label, style: const TextStyle(color: muted, fontSize: 10, fontWeight: FontWeight.w700)),
        const SizedBox(height: 4),
        Text(text, style: const TextStyle(color: navy, fontSize: 12, fontWeight: FontWeight.w600, height: 1.4)),
      ]),
    );
  }

  String _systemLabel(dynamic value) {
    switch (_v(value)) {
      case 'allopathic': return 'এলোপ্যাথিক';
      case 'ayurvedic': return 'আয়ুর্বেদিক';
      case 'herbal': return 'হারবাল';
      case 'homeopathic_biochemic': return 'হোমিওপ্যাথিক / বায়োকেমিক';
      case 'unani': return 'ইউনানি';
      default: return _v(value);
    }
  }

  String _dosageFormEnglish(dynamic value) {
    final form = _v(value).toLowerCase();
    if (form.contains('capsule') || form.contains('ক্যাপসুল')) return 'Capsule';
    if (form.contains('tablet') || form.contains('ট্যাবলেট')) return 'Tablet';
    if (form.contains('injection') || form.contains('ইনজেকশন')) return 'Injection';
    if (form.contains('syrup') || form.contains('সিরাপ')) return 'Syrup';
    if (form.contains('suspension') || form.contains('সাসপেনশন')) return 'Suspension';
    if (form.contains('cream') || form.contains('ক্রিম')) return 'Cream';
    if (form.contains('drop') || form.contains('ড্রপ')) return 'Drop';
    return _v(value);
  }

  String _packSizeDisplay(dynamic label, dynamic units) {
    final match = RegExp(r'(\\d+)\\s*[x×]\\s*(\\d+)', caseSensitive: false)
        .firstMatch(_v(label));
    if (match != null) {
      final packs = int.tryParse(match.group(1)!) ?? 0;
      final perPack = int.tryParse(match.group(2)!) ?? 0;
      if (packs > 0 && perPack > 0) return '$packs × $perPack = ${packs * perPack}';
    }
    final count = int.tryParse(_v(units));
    return count == null ? _v(units) : '$count';
  }

  int? _moneyPaisa(dynamic value) {
    final raw = _v(value).replaceAll(',', '').replaceAll('৳', '').trim();
    final match = RegExp(r'^(\\d+)(?:\\.(\\d{1,2}))?$').firstMatch(raw);
    if (match == null) return null;
    final whole = int.tryParse(match.group(1)!) ?? 0;
    final fraction = (match.group(2) ?? '').padRight(2, '0');
    return whole * 100 + (int.tryParse(fraction) ?? 0);
  }

  String _formatPaisa(int paisa) =>
      '৳ ${paisa ~/ 100}.${(paisa % 100).toString().padLeft(2, '0')}';

  Widget _details(Map<String, dynamic> item) {
    final company = item['pharma_companies'];
    final companyName = company is Map ? _v(company['name']) : '';
    final packMatch = RegExp(r'(\d+)\s*[x×]\s*(\d+)', caseSensitive: false).firstMatch(_v(item['pack_label']));
    final unitsPerStrip = packMatch == null ? null : int.tryParse(packMatch.group(2)!);
    final unitPaisa = _moneyPaisa(item['unit_mrp']);
    final stripPrice = unitPaisa != null && unitsPerStrip != null ? _formatPaisa(unitPaisa * unitsPerStrip) : null;
    final packSize = _packSizeDisplay(item['pack_label'], item['units_per_pack']);
    final english = _englishDetails;
    final detailLabel = (String bn, String en) => english ? en : bn;

    Widget infoBox(String label, String value, Color color, IconData icon) {
      if (value.trim().isEmpty) return const SizedBox.shrink();
      return Container(
        width: double.infinity,
        margin: const EdgeInsets.only(bottom: 8),
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 11),
        decoration: BoxDecoration(color: color, borderRadius: BorderRadius.circular(11)),
        child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Icon(icon, size: 18, color: navy), const SizedBox(width: 8),
          Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(label, style: const TextStyle(color: muted, fontSize: 10, fontWeight: FontWeight.w700)),
            const SizedBox(height: 4),
            Text(value, style: const TextStyle(color: navy, fontSize: 12, fontWeight: FontWeight.w800)),
          ])),
        ]),
      );
    }
    Widget priceTile(String label, String calculation, String amount, Color color) => Container(
      width: double.infinity,
      constraints: const BoxConstraints(minHeight: 88),
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 11),
      decoration: BoxDecoration(
        color: color,
        borderRadius: BorderRadius.circular(11),
        border: Border.all(color: navy.withValues(alpha: .06)),
      ),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Text(label, textAlign: TextAlign.center,
            maxLines: 1, overflow: TextOverflow.ellipsis,
            style: const TextStyle(color: muted, fontSize: 11, fontWeight: FontWeight.w800)),
          const SizedBox(height: 5),
          if (calculation.isNotEmpty) Text(calculation, textAlign: TextAlign.center,
            style: const TextStyle(color: muted, fontSize: 10, fontWeight: FontWeight.w600)),
          const SizedBox(height: 4),
          Text(amount, textAlign: TextAlign.center,
            maxLines: 1, overflow: TextOverflow.ellipsis,
            style: const TextStyle(color: navy, fontSize: 16, fontWeight: FontWeight.w900)),
        ],
      ),
    );

    return Padding(
      padding: const EdgeInsets.only(top: 10, bottom: 8),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          IconButton(onPressed: _closeMedicine, tooltip: 'বন্ধ করুন', visualDensity: VisualDensity.compact,
            icon: const Icon(Icons.arrow_back_rounded, color: teal, size: 22)),
          const Spacer(),
          TextButton.icon(onPressed: () => setState(() => _englishDetails = !_englishDetails),
            icon: const Icon(Icons.translate_rounded, size: 16),
            label: Text(_englishDetails ? 'বাংলা' : 'For English'),
            style: TextButton.styleFrom(foregroundColor: teal)),
        ]),
        Padding(padding: const EdgeInsets.symmetric(vertical: 5), child: Column(
          crossAxisAlignment: CrossAxisAlignment.start, children: [
            Row(children: [
              const Icon(Icons.verified_rounded, color: Color(0xFF219A79), size: 19), const SizedBox(width: 7),
              Expanded(child: Text(_v(item['brand_name']),
                style: const TextStyle(fontSize: 22, height: 1.2, color: navy, fontWeight: FontWeight.w900))),
            ]),
            if (_v(item['dosage_form']).isNotEmpty)
              Padding(padding: const EdgeInsets.only(top: 5), child: Text(_dosageFormEnglish(item['dosage_form']),
                style: const TextStyle(fontSize: 13, color: navy, fontWeight: FontWeight.w700))),
            if (_v(item['generic_name']).isNotEmpty)
              Padding(padding: const EdgeInsets.only(top: 12), child: Text(_v(item['generic_name']),
                style: const TextStyle(fontSize: 17, color: teal, fontWeight: FontWeight.w700))),
            if (_v(item['strength']).isNotEmpty)
              Padding(padding: const EdgeInsets.only(top: 4), child: Text(_v(item['strength']),
                style: const TextStyle(fontSize: 16, color: muted, fontWeight: FontWeight.w500))),
            if (companyName.isNotEmpty)
              Padding(padding: const EdgeInsets.only(top: 4), child: Text(companyName,
                style: const TextStyle(fontSize: 15, color: muted, fontWeight: FontWeight.w500))),
          ],
        )),
        const SizedBox(height: 12),
        LayoutBuilder(builder: (context, constraints) {
          final tileWidth = (constraints.maxWidth - 20) / 3;
          final unitsInBox = packMatch == null ? null :
              (int.tryParse(packMatch.group(1)!) ?? 0) * (int.tryParse(packMatch.group(2)!) ?? 0);
          final unitAmount = unitPaisa == null ? 'তথ্য নেই' : _formatPaisa(unitPaisa);
          final stripAmount = stripPrice ?? 'তথ্য নেই';
          final boxAmount = _v(item['pack_mrp']).isEmpty ? 'তথ্য নেই' : '৳ ' + _v(item['pack_mrp']);
          final stripCalculation = unitsPerStrip == null ? '' : '১ × $unitsPerStrip = $unitsPerStrip টি';
          final boxCalculation = packMatch == null ? packSize : '${packMatch.group(1)} × ${packMatch.group(2)} = ${unitsInBox ?? 0} টি';
          return Wrap(spacing: 10, runSpacing: 10, children: [
            SizedBox(width: tileWidth, child: priceTile('একক মূল্য', '১টি', unitAmount, const Color(0xFFEAF5FF))),
            if (stripPrice != null) SizedBox(width: tileWidth, child: priceTile('পাতার মূল্য', stripCalculation, stripAmount, const Color(0xFFFFF1E5))),
            SizedBox(width: tileWidth, child: priceTile('বক্স মূল্য', boxCalculation, boxAmount, const Color(0xFFEAF8EF))),
          ]);
        }),
        _medicineVariants(),
        if (companyName.isNotEmpty)
          infoBox(detailLabel('প্রস্তুতকারক প্রতিষ্ঠান', 'Manufacturer'), companyName,
            const Color(0xFFE5F6ED), Icons.factory_outlined),
        if (_systemLabel(item['therapeutic_system']).isNotEmpty)
          infoBox(detailLabel('ওষুধের শ্রেণি', 'Medicine Class'), _systemLabel(item['therapeutic_system']),
            const Color(0xFFE8F1FF), Icons.category_outlined),
        if (companyName.isNotEmpty || _systemLabel(item['therapeutic_system']).isNotEmpty)
          const SizedBox(height: 8),
        const SizedBox(height: 8),
        _detailRow(detailLabel('নিবন্ধন নম্বর (DAR)', 'Registration Number (DAR)'), item['registration_number'],
          background: const Color(0xFFFFF4E5)),
        _detailRow(detailLabel('ব্যবহার', 'Uses'), item['use_for'], background: const Color(0xFFEAF5FF)),
        _detailRow(detailLabel('বিবরণ', 'Description'), item['description'], background: const Color(0xFFF2EDFF)),
        const SizedBox(height: 12),
        Container(padding: const EdgeInsets.all(13),
          decoration: BoxDecoration(color: const Color(0xFFFFF8E8), borderRadius: BorderRadius.circular(12)),
          child: Text(english
            ? 'This information is for general awareness only and is not a substitute for diagnosis or treatment. Consult a qualified healthcare professional before using any medicine.'
            : 'এই তথ্য সাধারণ জ্ঞাতার্থে। রোগ নির্ণয়, ওষুধ নির্বাচন বা চিকিৎসার বিকল্প নয়। ওষুধ ব্যবহারের আগে চিকিৎসক বা নিবন্ধিত ফার্মাসিস্টের পরামর্শ নিন.',
            style: const TextStyle(color: Color(0xFF795B20), fontSize: 11, height: 1.5))),
      ]),
    );
  }

  Widget _priceLine(String label, dynamic value) {
    final amount = _v(value).isEmpty ? 'তথ্য নেই' : '৳ ${_v(value)}';
    return Column(crossAxisAlignment: CrossAxisAlignment.end, children: [
      Text(amount, style: const TextStyle(color: navy, fontSize: 16, fontWeight: FontWeight.w900)),
      Text(label, style: const TextStyle(color: muted, fontSize: 10)),
    ]);
  }

  Widget _pill(IconData icon, String label) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
    decoration: BoxDecoration(color: const Color(0xFFEAF4F5), borderRadius: BorderRadius.circular(30)),
    child: Row(mainAxisSize: MainAxisSize.min, children: [
      Icon(icon, color: teal, size: 16), const SizedBox(width: 7),
      Text(label, style: const TextStyle(color: navy, fontSize: 11, fontWeight: FontWeight.w700)),
    ]),
  );

  @override
  Widget build(BuildContext context) {
    final width = MediaQuery.sizeOf(context).width;
    final horizontal = width < 600 ? 18.0 : width < 1000 ? 36.0 : 72.0;
    final columns = width >= 1100 ? 4 : width >= 760 ? 3 : 2;
    final showCatalog = _search.text.trim().isEmpty;
    final selectedCatalogIndex = _selected == null ? -1 : _catalog.indexWhere((item) => _v(item['id']) == _v(_selected!['id']));
    final heading = _companyFilter == null ? 'বাংলাদেশের ওষুধের ক্যাটালগ' : 'নির্বাচিত প্রতিষ্ঠানের ওষুধ';
    return Scaffold(
      backgroundColor: const Color(0xFFF4F7FA),
      body: SafeArea(child: CustomScrollView(controller: _pageScroll, slivers: [
        SliverToBoxAdapter(child: Container(
          color: Colors.white,
          padding: EdgeInsets.symmetric(horizontal: horizontal, vertical: 15),
          child: Center(child: ConstrainedBox(constraints: const BoxConstraints(maxWidth: 1240),
            child: Row(children: [
              Container(width: 46, height: 46,
                decoration: BoxDecoration(gradient: const LinearGradient(colors: [Color(0xFF087F8C), Color(0xFF174A72)]), borderRadius: BorderRadius.circular(15)),
                child: const Icon(Icons.local_pharmacy_rounded, color: Colors.white, size: 27)),
              const SizedBox(width: 12),
              const Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text('MediStock', style: TextStyle(color: navy, fontWeight: FontWeight.w900, fontSize: 22, letterSpacing: -0.5)),
                Text('বাংলাদেশের ওষুধের তথ্যভান্ডার', style: TextStyle(color: muted, fontSize: 8, letterSpacing: 1.1, fontWeight: FontWeight.w800)),
              ]),
              const Spacer(),
              if (width >= 650) const Text('ওষুধ ও প্রস্তুতকারকের তথ্যভান্ডার', style: TextStyle(color: muted, fontSize: 12, fontWeight: FontWeight.w600)),
              const SizedBox(width: 12),
              IconButton(onPressed: _showAllProducts, tooltip: 'সব ওষুধ', icon: const Icon(Icons.grid_view_rounded, color: teal)),
            ]))))),
        SliverToBoxAdapter(child: Container(
          decoration: const BoxDecoration(
            gradient: LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight,
              colors: [Color(0xFFE8F5F4), Color(0xFFF4F7FA), Color(0xFFEAF0FA)]),
          ),
          padding: EdgeInsets.fromLTRB(horizontal, width < 600 ? 34 : 52, horizontal, 38),
          child: Center(child: ConstrainedBox(constraints: const BoxConstraints(maxWidth: 900),
            child: Column(children: [
              Container(padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 7),
                decoration: BoxDecoration(color: Colors.white.withValues(alpha: .85), borderRadius: BorderRadius.circular(30),
                  border: Border.all(color: const Color(0xFFD6E7E7))),
                child: const Text('বাংলাদেশের ওষুধের তথ্যভান্ডার',
                  style: TextStyle(color: teal, fontSize: 9, letterSpacing: 1.2, fontWeight: FontWeight.w900))),
              const SizedBox(height: 17),
              Text('বাংলাদেশের ওষুধের\nসম্পূর্ণ তথ্য এক জায়গায়',
                textAlign: TextAlign.center,
                style: TextStyle(color: navy, fontSize: width < 600 ? 30 : 42, height: 1.15, fontWeight: FontWeight.w900, letterSpacing: -1)),
              const SizedBox(height: 12),
              const Text('ওষুধের নাম, মাত্রা ও প্রস্তুতকারক প্রতিষ্ঠানের তথ্য সহজে খুঁজুন',
                textAlign: TextAlign.center, style: TextStyle(color: muted, fontSize: 13, height: 1.5)),
              const SizedBox(height: 23),
              _searchBox(),
              _suggestions(),
              if (_selected != null && (!showCatalog || selectedCatalogIndex < 0))
                TapRegion(groupId: _selected, onTapOutside: (_) => _closeMedicine(), child: _details(_selected!)),
            ]))))),
        if (showCatalog) ...[
          SliverToBoxAdapter(child: Padding(
            padding: EdgeInsets.fromLTRB(horizontal, 27, horizontal, 13),
            child: Center(child: ConstrainedBox(constraints: const BoxConstraints(maxWidth: 1240),
              child: Row(children: [
                const Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text('ফার্মাসিউটিক্যাল কোম্পানি', style: TextStyle(color: navy, fontSize: 19, fontWeight: FontWeight.w900)),
                  SizedBox(height: 4),
                  Text('প্রস্তুতকারক প্রতিষ্ঠান নির্বাচন করে তাদের ওষুধ দেখুন', style: TextStyle(color: muted, fontSize: 11)),
                ])),
                TextButton(onPressed: _showAllProducts, child: const Text('সব প্রতিষ্ঠান')),
              ]))))),
          SliverToBoxAdapter(child: SizedBox(
            height: 143,
            child: _companies.isEmpty
              ? const Center(child: Text('কোম্পানির তথ্য যুক্ত হলে এখানে দেখা যাবে।', style: TextStyle(color: muted, fontSize: 12)))
              : ListView.separated(
                  padding: EdgeInsets.symmetric(horizontal: horizontal),
                  scrollDirection: Axis.horizontal,
                  itemCount: _companies.length,
                  separatorBuilder: (_, __) => const SizedBox(width: 12),
                  itemBuilder: (_, i) => _companyCard(_companies[i], i),
                ),
          )),
          SliverToBoxAdapter(child: Padding(
            padding: EdgeInsets.fromLTRB(horizontal, 30, horizontal, 15),
            child: Center(child: ConstrainedBox(constraints: const BoxConstraints(maxWidth: 1240),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(heading, style: const TextStyle(color: navy, fontSize: 19, fontWeight: FontWeight.w900)),
                  const SizedBox(height: 4),
                  Text(_companyFilter == null ? 'সব যাচাইকৃত ও সক্রিয় ওষুধ' : 'প্রতিষ্ঠানের যাচাইকৃত ও সক্রিয় ওষুধ',
                    style: const TextStyle(color: muted, fontSize: 11)),
                ]),
                if (_companyFilter != null) Padding(
                  padding: const EdgeInsets.only(top: 10),
                  child: Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
                    OutlinedButton.icon(
                      onPressed: _profileLoading ? null : () {
                        final company = _companies.firstWhere(
                          (item) => item['id'].toString() == _companyFilter,
                          orElse: () => <String, dynamic>{'id': _companyFilter, 'name': 'কোম্পানি'},
                        );
                        _showCompanyProfile(company);
                      },
                      icon: const Icon(Icons.info_outline_rounded, size: 17),
                      label: const Text('কোম্পানি সম্পর্কে জানুন'),
                    ),
                    TextButton(onPressed: _showAllProducts, child: const Text('সব ওষুধ দেখুন')),
                  ]),
                ),
              ]))))),
          if (_catalog.isEmpty && _catalogLoading)
            const SliverToBoxAdapter(child: Padding(padding: EdgeInsets.all(30), child: Center(child: CircularProgressIndicator(color: teal))))
          else if (_catalog.isEmpty)
            const SliverToBoxAdapter(child: Padding(padding: EdgeInsets.all(28), child: Center(
              child: Text('এখনো কোনো যাচাইকৃত ওষুধের তথ্য প্রকাশ করা হয়নি। Admin Panel থেকে যাচাইকৃত পণ্য প্রকাশ করলে এখানে দেখা যাবে।',
                textAlign: TextAlign.center, style: TextStyle(color: muted, fontSize: 12, height: 1.6)))))
          else
            SliverPadding(
              padding: EdgeInsets.symmetric(horizontal: horizontal),
              sliver: SliverList(
                delegate: SliverChildBuilderDelegate(
                  (context, rowIndex) {
                    final rowCount = (_catalog.length / columns).ceil();
                    if (rowIndex >= rowCount) return const SizedBox.shrink();
                    final start = rowIndex * columns;
                    final end = (start + columns).clamp(0, _catalog.length);
                    final rowHasSelection = selectedCatalogIndex >= start && selectedCatalogIndex < end;
                    if (rowHasSelection) {
                      return Padding(
                        padding: const EdgeInsets.only(bottom: 13),
                        child: TapRegion(
                          groupId: _selected,
                          onTapOutside: (_) => _closeMedicine(),
                          child: _details(_selected!),
                        ),
                      );
                    }
                    return Padding(
                      padding: const EdgeInsets.only(bottom: 13),
                      child: LayoutBuilder(
                        builder: (context, constraints) {
                          final tileWidth = (constraints.maxWidth - 13 * (columns - 1)) / columns;
                          return Wrap(
                            spacing: 13,
                            runSpacing: 13,
                            children: [
                              for (var itemIndex = start; itemIndex < end; itemIndex++)
                                SizedBox(
                                  width: tileWidth,
                                  height: 224,
                                  child: _productCard(_catalog[itemIndex], itemIndex),
                                ),
                            ],
                          );
                        },
                      ),
                    );
                  },
                  childCount: (_catalog.length / columns).ceil(),
                ),
              ),
            ),
          SliverToBoxAdapter(child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 25),
            child: Center(child: _catalogLoading
              ? const CircularProgressIndicator(strokeWidth: 2, color: teal)
              : _catalogHasMore
                ? OutlinedButton.icon(onPressed: _loadCatalog, icon: const Icon(Icons.expand_more_rounded), label: const Text('আরও ওষুধ দেখুন'))
                : const Text('সব প্রকাশিত ওষুধ দেখানো হয়েছে', style: TextStyle(color: muted, fontSize: 11))),
          )),
        ],
        SliverToBoxAdapter(child: Padding(
          padding: EdgeInsets.fromLTRB(horizontal, 22, horizontal, 25),
          child: Center(child: ConstrainedBox(constraints: const BoxConstraints(maxWidth: 1240),
            child: Column(children: [
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(20),
                decoration: BoxDecoration(
                  gradient: const LinearGradient(colors: [Color(0xFF12344A), Color(0xFF087F8C)]),
                  borderRadius: BorderRadius.circular(20),
                ),
                child: Row(children: [
                  const Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text('সঠিক তথ্য, সচেতন সিদ্ধান্ত', style: TextStyle(color: Colors.white, fontSize: 16, fontWeight: FontWeight.w900)),
                    SizedBox(height: 5),
                    Text('প্রকাশিত প্রতিটি পণ্যের তথ্য যাচাই সাপেক্ষে দেখানো হয়।',
                      style: TextStyle(color: Color(0xFFD9EEEE), fontSize: 11, height: 1.5)),
                  ])),
                  const SizedBox(width: 12),
                  const Icon(Icons.verified_user_rounded, color: Colors.white, size: 35),
                ]),
              ),
              const SizedBox(height: 20),
              const Text('© MediStock • ওষুধের তথ্য প্রকাশের আগে নির্ভরযোগ্য উৎস যাচাই করা হয়',
                textAlign: TextAlign.center, style: TextStyle(color: muted, fontSize: 10)),
              TextButton(onPressed: () => Navigator.of(context).pushNamed('/admin'),
                child: const Text('প্রশাসকের প্রবেশ', style: TextStyle(fontSize: 11, color: muted))),
            ]))))),
      ])),
    );
  }
}
,
          caseSensitive: false),
      '',
    );
    brand = brand.replaceFirst(
      RegExp(r'\\s+(?:inj(?:ection)?|tab(?:let)?|cap(?:sule)?|syr(?:up)?|susp(?:ension)?)\\s*

  Widget _medicineVariants() {
    if (_variantsLoading) {
      return const Padding(
        padding: EdgeInsets.symmetric(vertical: 10),
        child: Center(child: CircularProgressIndicator(strokeWidth: 2, color: teal)),
      );
    }
    if (_variants.isEmpty) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.only(top: 12, bottom: 8),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        const Text('একই নামের অন্যান্য মাত্রা',
          style: TextStyle(color: navy, fontSize: 12, fontWeight: FontWeight.w900)),
        const SizedBox(height: 8),
        LayoutBuilder(builder: (context, constraints) {
          final tileWidth = (constraints.maxWidth - 8) / 2;
          const colors = [Color(0xFFE7F4FF), Color(0xFFFFF0E4), Color(0xFFE9F7EF), Color(0xFFF1EBFF)];
          return Wrap(spacing: 8, runSpacing: 8, children: [
            for (var i = 0; i < _variants.length; i++)
              SizedBox(
                width: tileWidth,
                child: Material(
                  color: colors[i % colors.length],
                  borderRadius: BorderRadius.circular(10),
                  child: InkWell(
                    borderRadius: BorderRadius.circular(10),
                    onTap: () => _openMedicine(_variants[i]),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 9),
                      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        Text(_v(_variants[i]['brand_name']),
                          maxLines: 1, overflow: TextOverflow.ellipsis,
                          style: const TextStyle(color: navy, fontSize: 11, fontWeight: FontWeight.w900)),
                        const SizedBox(height: 4),
                        Row(children: [
                          Expanded(child: Text(
                            [_v(_variants[i]['strength']), _v(_variants[i]['dosage_form'])]
                              .where((part) => part.isNotEmpty).join(' • '),
                            maxLines: 1, overflow: TextOverflow.ellipsis,
                            style: const TextStyle(color: teal, fontSize: 10, fontWeight: FontWeight.w800))),
                          const Icon(Icons.chevron_right_rounded, color: teal, size: 16),
                        ]),
                      ]),
                    ),
                  ),
                ),
              ),
          ]);
        }),
      ]),
    );
  }

  String _sortForm(dynamic value) {
    final form = _v(value).trim().toLowerCase();
    // Sort by the full English dosage-form name, regardless of stored casing.
    if (form.contains('capsule')) return 'capsule';
    if (form.contains('cream')) return 'cream';
    if (form.contains('drop')) return 'drop';
    if (form.contains('injection')) return 'injection';
    if (form.contains('ointment')) return 'ointment';
    if (form.contains('powder')) return 'powder';
    if (form.contains('solution')) return 'solution';
    if (form.contains('suspension')) return 'suspension';
    if (form.contains('syrup')) return 'syrup';
    if (form.contains('tablet')) return 'tablet';
    return form;
  }

  double _strengthNumber(dynamic value) {
    final normalized = _v(value).replaceAll(',', '.');
    final match = RegExp(r'([0-9]+(?:\\.[0-9]+)?)').firstMatch(normalized);
    return match == null
        ? double.infinity
        : (double.tryParse(match.group(1)!) ?? double.infinity);
  }

  String _brandSortKey(Map<String, dynamic> item) {
    final brand = _v(item['brand_name']).toLowerCase().trim();
    final strength = _v(item['strength']).replaceAll(',', '.');
    final number = RegExp(r'([0-9]+(?:\\.[0-9]+)?)')
        .firstMatch(strength)?.group(1);
    if (number == null) return brand;
    // Remove a trailing strength from names such as "Nexum 20" so
    // all strength variants are grouped under the same brand.
    return brand
        .replaceFirst(RegExp(r'\\s+' + RegExp.escape(number) + r'\\s*$'), '')
        .trim();
  }

  List<int> _packSortKey(dynamic value) {
    final label = _v(value).toLowerCase().replaceAll(',', '.');
    final match = RegExp(r'(\\d+)\\s*[x×]\\s*(\\d+)')
        .firstMatch(label);
    if (match != null) {
      return [
        int.tryParse(match.group(1)!) ?? 0,
        int.tryParse(match.group(2)!) ?? 0,
      ];
    }
    final numbers = RegExp(r'\\d+').allMatches(label)
        .map((m) => int.tryParse(m.group(0)!) ?? 0)
        .toList();
    return numbers.isEmpty ? [1 << 30, 1 << 30] : numbers;
  }

  void _sortMedicineRows(List<Map<String, dynamic>> rows) {
    rows.sort((a, b) {
      final brand = _brandSortKey(a).compareTo(_brandSortKey(b));
      if (brand != 0) return brand;
      final form = _sortForm(a['dosage_form']).compareTo(_sortForm(b['dosage_form']));
      if (form != 0) return form;
      final strength = _strengthNumber(a['strength']).compareTo(_strengthNumber(b['strength']));
      if (strength != 0) return strength;
      return _v(a['pack_label']).compareTo(_v(b['pack_label']));
    });
  }

  String _v(dynamic value) => value == null || value.toString().trim().isEmpty ? '' : value.toString();
  String _money(dynamic value) => _v(value).isEmpty ? 'তথ্য দেওয়া হয়নি' : '৳ ' + _v(value);

  void _clear() {
    _timer?.cancel();
    _request++;
    _search.clear();
    setState(() { _results = []; _selected = null; _error = null; _loading = false; });
    _focus.requestFocus();
  }

  Widget _searchBox() => Container(
    decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(17),
      border: Border.all(color: const Color(0xFFDCE7EC)),
      boxShadow: const [BoxShadow(color: Color(0x0B163B4D), blurRadius: 24, offset: Offset(0, 8))]),
    child: TextField(
      controller: _search, focusNode: _focus, onChanged: _changed,
      textInputAction: TextInputAction.search,
      onSubmitted: (v) { _timer?.cancel(); _find(v); },
      decoration: InputDecoration(
        hintText: 'ওষুধের নাম বা প্রস্তুতকারক প্রতিষ্ঠানের নাম লিখুন',
        hintStyle: const TextStyle(color: Color(0xFF91A3AE), fontSize: 14),
        prefixIcon: const Icon(Icons.search_rounded, color: teal, size: 25),
        suffixIcon: _search.text.isEmpty ? null : IconButton(onPressed: _clear, icon: const Icon(Icons.close_rounded)),
        border: InputBorder.none, contentPadding: const EdgeInsets.symmetric(vertical: 21, horizontal: 14)),
    ),
  );

  Widget _suggestion(Map<String, dynamic> item) {
    final company = item['pharma_companies'];
    final companyName = company is Map ? _v(company['name']) : '';
    final meta = [ _v(item['strength']), _v(item['dosage_form']) ].where((e) => e.isNotEmpty).join(' • ');
    return Material(
      color: Colors.white,
      child: InkWell(
        onTap: () => _openMedicine(item),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 17, vertical: 15),
          child: Row(children: [
            Container(width: 42, height: 42, decoration: BoxDecoration(color: const Color(0xFFEAF5F5), borderRadius: BorderRadius.circular(12)),
              child: const Icon(Icons.medication_outlined, color: teal)),
            const SizedBox(width: 13),
            Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(_v(item['brand_name']), style: const TextStyle(fontWeight: FontWeight.w800, color: navy, fontSize: 15)),
              if (_v(item['generic_name']).isNotEmpty) Padding(padding: const EdgeInsets.only(top: 3),
                child: Text(_v(item['generic_name']), style: const TextStyle(color: muted, fontSize: 12))),
              if (meta.isNotEmpty) Padding(padding: const EdgeInsets.only(top: 3),
                child: Text(meta, style: const TextStyle(color: Color(0xFF8295A0), fontSize: 11))),
            ])),
            const Icon(Icons.chevron_right_rounded, color: Color(0xFF91A3AE)),
          ]),
        ),
      ),
    );
  }

  Widget _suggestions() {
    if (_results.isEmpty && _error == null && !_loading) return const SizedBox.shrink();
    return Container(
      margin: const EdgeInsets.only(top: 10),
      decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(16), border: Border.all(color: const Color(0xFFDCE7EC))),
      child: Column(children: [
        if (_loading) const Padding(padding: EdgeInsets.all(18), child: CircularProgressIndicator(strokeWidth: 2, color: teal)),
        if (_error != null) Padding(padding: const EdgeInsets.all(18), child: Text(_error!, textAlign: TextAlign.center, style: const TextStyle(color: muted, fontSize: 13))),
        if (_results.isNotEmpty) ...[
          Padding(padding: const EdgeInsets.fromLTRB(17, 13, 17, 8), child: Row(children: [
            const Text('খোঁজার ফলাফল', style: TextStyle(color: navy, fontWeight: FontWeight.w800, fontSize: 13)),
            const Spacer(), Text(_results.length.toString() + 'টি', style: const TextStyle(color: muted, fontSize: 12)),
          ])),
          const Divider(height: 1, color: Color(0xFFEDF1F3)),
          for (var i = 0; i < _results.length; i++) ...[
            _suggestion(_results[i]),
            if (i != _results.length - 1) const Divider(height: 1, indent: 72, color: Color(0xFFEDF1F3)),
          ],
        ],
      ]),
    );
  }

  Widget _detailRow(String label, dynamic value, {Color background = const Color(0xFFF4F7FA)}) {
    final text = _v(value);
    if (text.isEmpty) return const SizedBox.shrink();
    return Container(width: double.infinity, margin: const EdgeInsets.only(bottom: 9),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 11),
      decoration: BoxDecoration(color: background, borderRadius: BorderRadius.circular(11)),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(label, style: const TextStyle(color: muted, fontSize: 10, fontWeight: FontWeight.w700)),
        const SizedBox(height: 4),
        Text(text, style: const TextStyle(color: navy, fontSize: 12, fontWeight: FontWeight.w600, height: 1.4)),
      ]),
    );
  }

  String _systemLabel(dynamic value) {
    switch (_v(value)) {
      case 'allopathic': return 'এলোপ্যাথিক';
      case 'ayurvedic': return 'আয়ুর্বেদিক';
      case 'herbal': return 'হারবাল';
      case 'homeopathic_biochemic': return 'হোমিওপ্যাথিক / বায়োকেমিক';
      case 'unani': return 'ইউনানি';
      default: return _v(value);
    }
  }

  String _dosageFormEnglish(dynamic value) {
    final form = _v(value).toLowerCase();
    if (form.contains('capsule') || form.contains('ক্যাপসুল')) return 'Capsule';
    if (form.contains('tablet') || form.contains('ট্যাবলেট')) return 'Tablet';
    if (form.contains('injection') || form.contains('ইনজেকশন')) return 'Injection';
    if (form.contains('syrup') || form.contains('সিরাপ')) return 'Syrup';
    if (form.contains('suspension') || form.contains('সাসপেনশন')) return 'Suspension';
    if (form.contains('cream') || form.contains('ক্রিম')) return 'Cream';
    if (form.contains('drop') || form.contains('ড্রপ')) return 'Drop';
    return _v(value);
  }

  String _packSizeDisplay(dynamic label, dynamic units) {
    final match = RegExp(r'(\\d+)\\s*[x×]\\s*(\\d+)', caseSensitive: false)
        .firstMatch(_v(label));
    if (match != null) {
      final packs = int.tryParse(match.group(1)!) ?? 0;
      final perPack = int.tryParse(match.group(2)!) ?? 0;
      if (packs > 0 && perPack > 0) return '$packs × $perPack = ${packs * perPack}';
    }
    final count = int.tryParse(_v(units));
    return count == null ? _v(units) : '$count';
  }

  int? _moneyPaisa(dynamic value) {
    final raw = _v(value).replaceAll(',', '').replaceAll('৳', '').trim();
    final match = RegExp(r'^(\\d+)(?:\\.(\\d{1,2}))?$').firstMatch(raw);
    if (match == null) return null;
    final whole = int.tryParse(match.group(1)!) ?? 0;
    final fraction = (match.group(2) ?? '').padRight(2, '0');
    return whole * 100 + (int.tryParse(fraction) ?? 0);
  }

  String _formatPaisa(int paisa) =>
      '৳ ${paisa ~/ 100}.${(paisa % 100).toString().padLeft(2, '0')}';

  Widget _details(Map<String, dynamic> item) {
    final company = item['pharma_companies'];
    final companyName = company is Map ? _v(company['name']) : '';
    final packMatch = RegExp(r'(\d+)\s*[x×]\s*(\d+)', caseSensitive: false).firstMatch(_v(item['pack_label']));
    final unitsPerStrip = packMatch == null ? null : int.tryParse(packMatch.group(2)!);
    final unitPaisa = _moneyPaisa(item['unit_mrp']);
    final stripPrice = unitPaisa != null && unitsPerStrip != null ? _formatPaisa(unitPaisa * unitsPerStrip) : null;
    final packSize = _packSizeDisplay(item['pack_label'], item['units_per_pack']);
    final english = _englishDetails;
    final detailLabel = (String bn, String en) => english ? en : bn;

    Widget infoBox(String label, String value, Color color, IconData icon) {
      if (value.trim().isEmpty) return const SizedBox.shrink();
      return Container(
        width: double.infinity,
        margin: const EdgeInsets.only(bottom: 8),
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 11),
        decoration: BoxDecoration(color: color, borderRadius: BorderRadius.circular(11)),
        child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Icon(icon, size: 18, color: navy), const SizedBox(width: 8),
          Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(label, style: const TextStyle(color: muted, fontSize: 10, fontWeight: FontWeight.w700)),
            const SizedBox(height: 4),
            Text(value, style: const TextStyle(color: navy, fontSize: 12, fontWeight: FontWeight.w800)),
          ])),
        ]),
      );
    }
    Widget metricTile(String label, String value, Color color) => Container(
      width: double.infinity,
      constraints: const BoxConstraints(minHeight: 72),
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 10),
      decoration: BoxDecoration(
        color: color,
        borderRadius: BorderRadius.circular(11),
        border: Border.all(color: navy.withValues(alpha: .06)),
      ),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Text(label, textAlign: TextAlign.center,
            maxLines: 1, overflow: TextOverflow.ellipsis,
            style: const TextStyle(color: muted, fontSize: 10, fontWeight: FontWeight.w700)),
          const SizedBox(height: 6),
          Text(value, textAlign: TextAlign.center,
            maxLines: 2, overflow: TextOverflow.ellipsis,
            style: const TextStyle(color: navy, fontSize: 15, fontWeight: FontWeight.w900)),
        ],
      ),
    );

    return Padding(
      padding: const EdgeInsets.only(top: 10, bottom: 8),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          IconButton(onPressed: _closeMedicine, tooltip: 'বন্ধ করুন', visualDensity: VisualDensity.compact,
            icon: const Icon(Icons.arrow_back_rounded, color: teal, size: 22)),
          const Spacer(),
          TextButton.icon(onPressed: () => setState(() => _englishDetails = !_englishDetails),
            icon: const Icon(Icons.translate_rounded, size: 16),
            label: Text(_englishDetails ? 'বাংলা' : 'For English'),
            style: TextButton.styleFrom(foregroundColor: teal)),
        ]),
        Padding(padding: const EdgeInsets.symmetric(vertical: 5), child: Column(
          crossAxisAlignment: CrossAxisAlignment.start, children: [
            Row(children: [
              const Icon(Icons.verified_rounded, color: Color(0xFF219A79), size: 19), const SizedBox(width: 7),
              Expanded(child: Text(_v(item['brand_name']),
                style: const TextStyle(fontSize: 22, height: 1.2, color: navy, fontWeight: FontWeight.w900))),
            ]),
            if (_v(item['dosage_form']).isNotEmpty)
              Padding(padding: const EdgeInsets.only(top: 5), child: Text(_dosageFormEnglish(item['dosage_form']),
                style: const TextStyle(fontSize: 13, color: navy, fontWeight: FontWeight.w700))),
            if (_v(item['generic_name']).isNotEmpty || _v(item['strength']).isNotEmpty)
              Padding(padding: const EdgeInsets.only(top: 5), child: Text([
                _v(item['generic_name']), _v(item['strength']),
              ].where((e) => e.isNotEmpty).join(' · '),
                style: const TextStyle(fontSize: 12, color: muted, fontWeight: FontWeight.w600))),
          ],
        )),
        const SizedBox(height: 12),
        LayoutBuilder(builder: (context, constraints) {
          final tileWidth = (constraints.maxWidth - 10) / 2;
          final unitAmount = _v(item['unit_mrp']).isEmpty ? 'তথ্য নেই' : '৳ ' + _v(item['unit_mrp']);
          final stripAmount = stripPrice == null ? '' : '৳ ' + stripPrice.replaceFirst('৳ ', '');
          final boxAmount = _v(item['pack_mrp']).isEmpty ? 'তথ্য নেই' : '৳ ' + _v(item['pack_mrp']);
          return Wrap(spacing: 10, runSpacing: 10, children: [
            SizedBox(width: tileWidth, child: metricTile('একক মূল্য', unitAmount, const Color(0xFFEAF5FF))),
            if (stripPrice != null) SizedBox(width: tileWidth, child: metricTile('স্ট্রিপ', stripAmount, const Color(0xFFFFF1E5))),
            SizedBox(width: tileWidth, child: metricTile('বক্স মূল্য', boxAmount, const Color(0xFFEAF8EF))),
            SizedBox(width: tileWidth, child: metricTile(detailLabel('(বক্স সাইজ)', '(Box Size)'),
              packSize.isEmpty ? 'তথ্য নেই' : packSize, const Color(0xFFF2ECFF))),
          ]);
        }),
        _medicineVariants(),
        if (companyName.isNotEmpty)
          infoBox(detailLabel('প্রস্তুতকারক প্রতিষ্ঠান', 'Manufacturer'), companyName,
            const Color(0xFFE5F6ED), Icons.factory_outlined),
        if (_systemLabel(item['therapeutic_system']).isNotEmpty)
          infoBox(detailLabel('ওষুধের শ্রেণি', 'Medicine Class'), _systemLabel(item['therapeutic_system']),
            const Color(0xFFE8F1FF), Icons.category_outlined),
        if (companyName.isNotEmpty || _systemLabel(item['therapeutic_system']).isNotEmpty)
          const SizedBox(height: 8),
        const SizedBox(height: 8),
        _detailRow(detailLabel('নিবন্ধন নম্বর (DAR)', 'Registration Number (DAR)'), item['registration_number'],
          background: const Color(0xFFFFF4E5)),
        _detailRow(detailLabel('ব্যবহার', 'Uses'), item['use_for'], background: const Color(0xFFEAF5FF)),
        _detailRow(detailLabel('বিবরণ', 'Description'), item['description'], background: const Color(0xFFF2EDFF)),
        const SizedBox(height: 12),
        Container(padding: const EdgeInsets.all(13),
          decoration: BoxDecoration(color: const Color(0xFFFFF8E8), borderRadius: BorderRadius.circular(12)),
          child: Text(english
            ? 'This information is for general awareness only and is not a substitute for diagnosis or treatment. Consult a qualified healthcare professional before using any medicine.'
            : 'এই তথ্য সাধারণ জ্ঞাতার্থে। রোগ নির্ণয়, ওষুধ নির্বাচন বা চিকিৎসার বিকল্প নয়। ওষুধ ব্যবহারের আগে চিকিৎসক বা নিবন্ধিত ফার্মাসিস্টের পরামর্শ নিন.',
            style: const TextStyle(color: Color(0xFF795B20), fontSize: 11, height: 1.5))),
      ]),
    );
  }

  Widget _priceLine(String label, dynamic value) {
    final amount = _v(value).isEmpty ? 'তথ্য নেই' : '৳ ${_v(value)}';
    return Column(crossAxisAlignment: CrossAxisAlignment.end, children: [
      Text(amount, style: const TextStyle(color: navy, fontSize: 16, fontWeight: FontWeight.w900)),
      Text(label, style: const TextStyle(color: muted, fontSize: 10)),
    ]);
  }

  Widget _pill(IconData icon, String label) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
    decoration: BoxDecoration(color: const Color(0xFFEAF4F5), borderRadius: BorderRadius.circular(30)),
    child: Row(mainAxisSize: MainAxisSize.min, children: [
      Icon(icon, color: teal, size: 16), const SizedBox(width: 7),
      Text(label, style: const TextStyle(color: navy, fontSize: 11, fontWeight: FontWeight.w700)),
    ]),
  );

  @override
  Widget build(BuildContext context) {
    final width = MediaQuery.sizeOf(context).width;
    final horizontal = width < 600 ? 18.0 : width < 1000 ? 36.0 : 72.0;
    final columns = width >= 1100 ? 4 : width >= 760 ? 3 : 2;
    final showCatalog = _search.text.trim().isEmpty;
    final selectedCatalogIndex = _selected == null ? -1 : _catalog.indexWhere((item) => _v(item['id']) == _v(_selected!['id']));
    final heading = _companyFilter == null ? 'বাংলাদেশের ওষুধের ক্যাটালগ' : 'নির্বাচিত প্রতিষ্ঠানের ওষুধ';
    return Scaffold(
      backgroundColor: const Color(0xFFF4F7FA),
      body: SafeArea(child: CustomScrollView(controller: _pageScroll, slivers: [
        SliverToBoxAdapter(child: Container(
          color: Colors.white,
          padding: EdgeInsets.symmetric(horizontal: horizontal, vertical: 15),
          child: Center(child: ConstrainedBox(constraints: const BoxConstraints(maxWidth: 1240),
            child: Row(children: [
              Container(width: 46, height: 46,
                decoration: BoxDecoration(gradient: const LinearGradient(colors: [Color(0xFF087F8C), Color(0xFF174A72)]), borderRadius: BorderRadius.circular(15)),
                child: const Icon(Icons.local_pharmacy_rounded, color: Colors.white, size: 27)),
              const SizedBox(width: 12),
              const Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text('MediStock', style: TextStyle(color: navy, fontWeight: FontWeight.w900, fontSize: 22, letterSpacing: -0.5)),
                Text('বাংলাদেশের ওষুধের তথ্যভান্ডার', style: TextStyle(color: muted, fontSize: 8, letterSpacing: 1.1, fontWeight: FontWeight.w800)),
              ]),
              const Spacer(),
              if (width >= 650) const Text('ওষুধ ও প্রস্তুতকারকের তথ্যভান্ডার', style: TextStyle(color: muted, fontSize: 12, fontWeight: FontWeight.w600)),
              const SizedBox(width: 12),
              IconButton(onPressed: _showAllProducts, tooltip: 'সব ওষুধ', icon: const Icon(Icons.grid_view_rounded, color: teal)),
            ]))))),
        SliverToBoxAdapter(child: Container(
          decoration: const BoxDecoration(
            gradient: LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight,
              colors: [Color(0xFFE8F5F4), Color(0xFFF4F7FA), Color(0xFFEAF0FA)]),
          ),
          padding: EdgeInsets.fromLTRB(horizontal, width < 600 ? 34 : 52, horizontal, 38),
          child: Center(child: ConstrainedBox(constraints: const BoxConstraints(maxWidth: 900),
            child: Column(children: [
              Container(padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 7),
                decoration: BoxDecoration(color: Colors.white.withValues(alpha: .85), borderRadius: BorderRadius.circular(30),
                  border: Border.all(color: const Color(0xFFD6E7E7))),
                child: const Text('বাংলাদেশের ওষুধের তথ্যভান্ডার',
                  style: TextStyle(color: teal, fontSize: 9, letterSpacing: 1.2, fontWeight: FontWeight.w900))),
              const SizedBox(height: 17),
              Text('বাংলাদেশের ওষুধের\nসম্পূর্ণ তথ্য এক জায়গায়',
                textAlign: TextAlign.center,
                style: TextStyle(color: navy, fontSize: width < 600 ? 30 : 42, height: 1.15, fontWeight: FontWeight.w900, letterSpacing: -1)),
              const SizedBox(height: 12),
              const Text('ওষুধের নাম, মাত্রা ও প্রস্তুতকারক প্রতিষ্ঠানের তথ্য সহজে খুঁজুন',
                textAlign: TextAlign.center, style: TextStyle(color: muted, fontSize: 13, height: 1.5)),
              const SizedBox(height: 23),
              _searchBox(),
              _suggestions(),
              if (_selected != null && (!showCatalog || selectedCatalogIndex < 0))
                TapRegion(groupId: _selected, onTapOutside: (_) => _closeMedicine(), child: _details(_selected!)),
            ]))))),
        if (showCatalog) ...[
          SliverToBoxAdapter(child: Padding(
            padding: EdgeInsets.fromLTRB(horizontal, 27, horizontal, 13),
            child: Center(child: ConstrainedBox(constraints: const BoxConstraints(maxWidth: 1240),
              child: Row(children: [
                const Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text('ফার্মাসিউটিক্যাল কোম্পানি', style: TextStyle(color: navy, fontSize: 19, fontWeight: FontWeight.w900)),
                  SizedBox(height: 4),
                  Text('প্রস্তুতকারক প্রতিষ্ঠান নির্বাচন করে তাদের ওষুধ দেখুন', style: TextStyle(color: muted, fontSize: 11)),
                ])),
                TextButton(onPressed: _showAllProducts, child: const Text('সব প্রতিষ্ঠান')),
              ]))))),
          SliverToBoxAdapter(child: SizedBox(
            height: 143,
            child: _companies.isEmpty
              ? const Center(child: Text('কোম্পানির তথ্য যুক্ত হলে এখানে দেখা যাবে।', style: TextStyle(color: muted, fontSize: 12)))
              : ListView.separated(
                  padding: EdgeInsets.symmetric(horizontal: horizontal),
                  scrollDirection: Axis.horizontal,
                  itemCount: _companies.length,
                  separatorBuilder: (_, __) => const SizedBox(width: 12),
                  itemBuilder: (_, i) => _companyCard(_companies[i], i),
                ),
          )),
          SliverToBoxAdapter(child: Padding(
            padding: EdgeInsets.fromLTRB(horizontal, 30, horizontal, 15),
            child: Center(child: ConstrainedBox(constraints: const BoxConstraints(maxWidth: 1240),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(heading, style: const TextStyle(color: navy, fontSize: 19, fontWeight: FontWeight.w900)),
                  const SizedBox(height: 4),
                  Text(_companyFilter == null ? 'সব যাচাইকৃত ও সক্রিয় ওষুধ' : 'প্রতিষ্ঠানের যাচাইকৃত ও সক্রিয় ওষুধ',
                    style: const TextStyle(color: muted, fontSize: 11)),
                ]),
                if (_companyFilter != null) Padding(
                  padding: const EdgeInsets.only(top: 10),
                  child: Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
                    OutlinedButton.icon(
                      onPressed: _profileLoading ? null : () {
                        final company = _companies.firstWhere(
                          (item) => item['id'].toString() == _companyFilter,
                          orElse: () => <String, dynamic>{'id': _companyFilter, 'name': 'কোম্পানি'},
                        );
                        _showCompanyProfile(company);
                      },
                      icon: const Icon(Icons.info_outline_rounded, size: 17),
                      label: const Text('কোম্পানি সম্পর্কে জানুন'),
                    ),
                    TextButton(onPressed: _showAllProducts, child: const Text('সব ওষুধ দেখুন')),
                  ]),
                ),
              ]))))),
          if (_catalog.isEmpty && _catalogLoading)
            const SliverToBoxAdapter(child: Padding(padding: EdgeInsets.all(30), child: Center(child: CircularProgressIndicator(color: teal))))
          else if (_catalog.isEmpty)
            const SliverToBoxAdapter(child: Padding(padding: EdgeInsets.all(28), child: Center(
              child: Text('এখনো কোনো যাচাইকৃত ওষুধের তথ্য প্রকাশ করা হয়নি। Admin Panel থেকে যাচাইকৃত পণ্য প্রকাশ করলে এখানে দেখা যাবে।',
                textAlign: TextAlign.center, style: TextStyle(color: muted, fontSize: 12, height: 1.6)))))
          else
            SliverPadding(
              padding: EdgeInsets.symmetric(horizontal: horizontal),
              sliver: SliverList(
                delegate: SliverChildBuilderDelegate(
                  (context, rowIndex) {
                    final rowCount = (_catalog.length / columns).ceil();
                    if (rowIndex >= rowCount) return const SizedBox.shrink();
                    final start = rowIndex * columns;
                    final end = (start + columns).clamp(0, _catalog.length);
                    final rowHasSelection = selectedCatalogIndex >= start && selectedCatalogIndex < end;
                    if (rowHasSelection) {
                      return Padding(
                        padding: const EdgeInsets.only(bottom: 13),
                        child: TapRegion(
                          groupId: _selected,
                          onTapOutside: (_) => _closeMedicine(),
                          child: _details(_selected!),
                        ),
                      );
                    }
                    return Padding(
                      padding: const EdgeInsets.only(bottom: 13),
                      child: LayoutBuilder(
                        builder: (context, constraints) {
                          final tileWidth = (constraints.maxWidth - 13 * (columns - 1)) / columns;
                          return Wrap(
                            spacing: 13,
                            runSpacing: 13,
                            children: [
                              for (var itemIndex = start; itemIndex < end; itemIndex++)
                                SizedBox(
                                  width: tileWidth,
                                  height: 224,
                                  child: _productCard(_catalog[itemIndex], itemIndex),
                                ),
                            ],
                          );
                        },
                      ),
                    );
                  },
                  childCount: (_catalog.length / columns).ceil(),
                ),
              ),
            ),
          SliverToBoxAdapter(child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 25),
            child: Center(child: _catalogLoading
              ? const CircularProgressIndicator(strokeWidth: 2, color: teal)
              : _catalogHasMore
                ? OutlinedButton.icon(onPressed: _loadCatalog, icon: const Icon(Icons.expand_more_rounded), label: const Text('আরও ওষুধ দেখুন'))
                : const Text('সব প্রকাশিত ওষুধ দেখানো হয়েছে', style: TextStyle(color: muted, fontSize: 11))),
          )),
        ],
        SliverToBoxAdapter(child: Padding(
          padding: EdgeInsets.fromLTRB(horizontal, 22, horizontal, 25),
          child: Center(child: ConstrainedBox(constraints: const BoxConstraints(maxWidth: 1240),
            child: Column(children: [
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(20),
                decoration: BoxDecoration(
                  gradient: const LinearGradient(colors: [Color(0xFF12344A), Color(0xFF087F8C)]),
                  borderRadius: BorderRadius.circular(20),
                ),
                child: Row(children: [
                  const Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text('সঠিক তথ্য, সচেতন সিদ্ধান্ত', style: TextStyle(color: Colors.white, fontSize: 16, fontWeight: FontWeight.w900)),
                    SizedBox(height: 5),
                    Text('প্রকাশিত প্রতিটি পণ্যের তথ্য যাচাই সাপেক্ষে দেখানো হয়।',
                      style: TextStyle(color: Color(0xFFD9EEEE), fontSize: 11, height: 1.5)),
                  ])),
                  const SizedBox(width: 12),
                  const Icon(Icons.verified_user_rounded, color: Colors.white, size: 35),
                ]),
              ),
              const SizedBox(height: 20),
              const Text('© MediStock • ওষুধের তথ্য প্রকাশের আগে নির্ভরযোগ্য উৎস যাচাই করা হয়',
                textAlign: TextAlign.center, style: TextStyle(color: muted, fontSize: 10)),
              TextButton(onPressed: () => Navigator.of(context).pushNamed('/admin'),
                child: const Text('প্রশাসকের প্রবেশ', style: TextStyle(fontSize: 11, color: muted))),
            ]))))),
      ])),
    );
  }
}
,
          caseSensitive: false),
      '',
    );
    return brand.trim();
  }

  Future<void> _loadMedicineVariants(Map<String, dynamic> item) async {
    final request = ++_variantRequest;
    final companyId = _v(item['company_id']);
    final brandName = _v(item['brand_name']).trim();
    final familyKey = _brandFamilyKey(brandName);
    final currentId = _v(item['id']);
    if (companyId.isEmpty || familyKey.isEmpty) {
      if (mounted && request == _variantRequest) {
        setState(() { _variants = []; _variantsLoading = false; });
      }
      return;
    }
    try {
      final rows = await Supabase.instance.client
          .from('medicine_master')
          .select('id,company_id,brand_name,generic_name,strength,dosage_form,description,use_for,registration_number,therapeutic_system,unit_mrp,pack_mrp,pack_label,units_per_pack,source_name,source_url,verified_at,pharma_companies(name,source_name,source_url)')
          .eq('company_id', companyId)
          .eq('is_active', true)
          .eq('data_status', 'verified')
          .not('verified_at', 'is', null)
          .ilike('brand_name', '${familyKey}%')
          .order('brand_name')
          .limit(100);
      if (!mounted || request != _variantRequest) return;
      final variants = List<Map<String, dynamic>>.from(rows)
          .where((row) =>
              _v(row['id']) != currentId &&
              _brandFamilyKey(_v(row['brand_name'])) == familyKey)
          .toList();
      _sortMedicineRows(variants);
      setState(() { _variants = variants; _variantsLoading = false; });
    } catch (_) {
      if (mounted && request == _variantRequest) {
        setState(() { _variants = []; _variantsLoading = false; });
      }
    }
  }

  Widget _medicineVariants() {
    if (_variantsLoading) {
      return const Padding(
        padding: EdgeInsets.symmetric(vertical: 10),
        child: Center(child: CircularProgressIndicator(strokeWidth: 2, color: teal)),
      );
    }
    if (_variants.isEmpty) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.only(top: 12, bottom: 8),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        const Text('একই নামের অন্যান্য মাত্রা',
          style: TextStyle(color: navy, fontSize: 12, fontWeight: FontWeight.w900)),
        const SizedBox(height: 8),
        LayoutBuilder(builder: (context, constraints) {
          final tileWidth = (constraints.maxWidth - 8) / 2;
          const colors = [Color(0xFFE7F4FF), Color(0xFFFFF0E4), Color(0xFFE9F7EF), Color(0xFFF1EBFF)];
          return Wrap(spacing: 8, runSpacing: 8, children: [
            for (var i = 0; i < _variants.length; i++)
              SizedBox(
                width: tileWidth,
                child: Material(
                  color: colors[i % colors.length],
                  borderRadius: BorderRadius.circular(10),
                  child: InkWell(
                    borderRadius: BorderRadius.circular(10),
                    onTap: () => _openMedicine(_variants[i]),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 9),
                      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        Text(_v(_variants[i]['brand_name']),
                          maxLines: 1, overflow: TextOverflow.ellipsis,
                          style: const TextStyle(color: navy, fontSize: 11, fontWeight: FontWeight.w900)),
                        const SizedBox(height: 4),
                        Row(children: [
                          Expanded(child: Text(
                            [_v(_variants[i]['strength']), _v(_variants[i]['dosage_form'])]
                              .where((part) => part.isNotEmpty).join(' • '),
                            maxLines: 1, overflow: TextOverflow.ellipsis,
                            style: const TextStyle(color: teal, fontSize: 10, fontWeight: FontWeight.w800))),
                          const Icon(Icons.chevron_right_rounded, color: teal, size: 16),
                        ]),
                      ]),
                    ),
                  ),
                ),
              ),
          ]);
        }),
      ]),
    );
  }

  String _sortForm(dynamic value) {
    final form = _v(value).trim().toLowerCase();
    // Sort by the full English dosage-form name, regardless of stored casing.
    if (form.contains('capsule')) return 'capsule';
    if (form.contains('cream')) return 'cream';
    if (form.contains('drop')) return 'drop';
    if (form.contains('injection')) return 'injection';
    if (form.contains('ointment')) return 'ointment';
    if (form.contains('powder')) return 'powder';
    if (form.contains('solution')) return 'solution';
    if (form.contains('suspension')) return 'suspension';
    if (form.contains('syrup')) return 'syrup';
    if (form.contains('tablet')) return 'tablet';
    return form;
  }

  double _strengthNumber(dynamic value) {
    final normalized = _v(value).replaceAll(',', '.');
    final match = RegExp(r'([0-9]+(?:\\.[0-9]+)?)').firstMatch(normalized);
    return match == null
        ? double.infinity
        : (double.tryParse(match.group(1)!) ?? double.infinity);
  }

  String _brandSortKey(Map<String, dynamic> item) {
    final brand = _v(item['brand_name']).toLowerCase().trim();
    final strength = _v(item['strength']).replaceAll(',', '.');
    final number = RegExp(r'([0-9]+(?:\\.[0-9]+)?)')
        .firstMatch(strength)?.group(1);
    if (number == null) return brand;
    // Remove a trailing strength from names such as "Nexum 20" so
    // all strength variants are grouped under the same brand.
    return brand
        .replaceFirst(RegExp(r'\\s+' + RegExp.escape(number) + r'\\s*$'), '')
        .trim();
  }

  List<int> _packSortKey(dynamic value) {
    final label = _v(value).toLowerCase().replaceAll(',', '.');
    final match = RegExp(r'(\\d+)\\s*[x×]\\s*(\\d+)')
        .firstMatch(label);
    if (match != null) {
      return [
        int.tryParse(match.group(1)!) ?? 0,
        int.tryParse(match.group(2)!) ?? 0,
      ];
    }
    final numbers = RegExp(r'\\d+').allMatches(label)
        .map((m) => int.tryParse(m.group(0)!) ?? 0)
        .toList();
    return numbers.isEmpty ? [1 << 30, 1 << 30] : numbers;
  }

  void _sortMedicineRows(List<Map<String, dynamic>> rows) {
    rows.sort((a, b) {
      final brand = _brandSortKey(a).compareTo(_brandSortKey(b));
      if (brand != 0) return brand;
      final form = _sortForm(a['dosage_form']).compareTo(_sortForm(b['dosage_form']));
      if (form != 0) return form;
      final strength = _strengthNumber(a['strength']).compareTo(_strengthNumber(b['strength']));
      if (strength != 0) return strength;
      return _v(a['pack_label']).compareTo(_v(b['pack_label']));
    });
  }

  String _v(dynamic value) => value == null || value.toString().trim().isEmpty ? '' : value.toString();
  String _money(dynamic value) => _v(value).isEmpty ? 'তথ্য দেওয়া হয়নি' : '৳ ' + _v(value);

  void _clear() {
    _timer?.cancel();
    _request++;
    _search.clear();
    setState(() { _results = []; _selected = null; _error = null; _loading = false; });
    _focus.requestFocus();
  }

  Widget _searchBox() => Container(
    decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(17),
      border: Border.all(color: const Color(0xFFDCE7EC)),
      boxShadow: const [BoxShadow(color: Color(0x0B163B4D), blurRadius: 24, offset: Offset(0, 8))]),
    child: TextField(
      controller: _search, focusNode: _focus, onChanged: _changed,
      textInputAction: TextInputAction.search,
      onSubmitted: (v) { _timer?.cancel(); _find(v); },
      decoration: InputDecoration(
        hintText: 'ওষুধের নাম বা প্রস্তুতকারক প্রতিষ্ঠানের নাম লিখুন',
        hintStyle: const TextStyle(color: Color(0xFF91A3AE), fontSize: 14),
        prefixIcon: const Icon(Icons.search_rounded, color: teal, size: 25),
        suffixIcon: _search.text.isEmpty ? null : IconButton(onPressed: _clear, icon: const Icon(Icons.close_rounded)),
        border: InputBorder.none, contentPadding: const EdgeInsets.symmetric(vertical: 21, horizontal: 14)),
    ),
  );

  Widget _suggestion(Map<String, dynamic> item) {
    final company = item['pharma_companies'];
    final companyName = company is Map ? _v(company['name']) : '';
    final meta = [ _v(item['strength']), _v(item['dosage_form']) ].where((e) => e.isNotEmpty).join(' • ');
    return Material(
      color: Colors.white,
      child: InkWell(
        onTap: () => _openMedicine(item),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 17, vertical: 15),
          child: Row(children: [
            Container(width: 42, height: 42, decoration: BoxDecoration(color: const Color(0xFFEAF5F5), borderRadius: BorderRadius.circular(12)),
              child: const Icon(Icons.medication_outlined, color: teal)),
            const SizedBox(width: 13),
            Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(_v(item['brand_name']), style: const TextStyle(fontWeight: FontWeight.w800, color: navy, fontSize: 15)),
              if (_v(item['generic_name']).isNotEmpty) Padding(padding: const EdgeInsets.only(top: 3),
                child: Text(_v(item['generic_name']), style: const TextStyle(color: muted, fontSize: 12))),
              if (meta.isNotEmpty) Padding(padding: const EdgeInsets.only(top: 3),
                child: Text(meta, style: const TextStyle(color: Color(0xFF8295A0), fontSize: 11))),
            ])),
            const Icon(Icons.chevron_right_rounded, color: Color(0xFF91A3AE)),
          ]),
        ),
      ),
    );
  }

  Widget _suggestions() {
    if (_results.isEmpty && _error == null && !_loading) return const SizedBox.shrink();
    return Container(
      margin: const EdgeInsets.only(top: 10),
      decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(16), border: Border.all(color: const Color(0xFFDCE7EC))),
      child: Column(children: [
        if (_loading) const Padding(padding: EdgeInsets.all(18), child: CircularProgressIndicator(strokeWidth: 2, color: teal)),
        if (_error != null) Padding(padding: const EdgeInsets.all(18), child: Text(_error!, textAlign: TextAlign.center, style: const TextStyle(color: muted, fontSize: 13))),
        if (_results.isNotEmpty) ...[
          Padding(padding: const EdgeInsets.fromLTRB(17, 13, 17, 8), child: Row(children: [
            const Text('খোঁজার ফলাফল', style: TextStyle(color: navy, fontWeight: FontWeight.w800, fontSize: 13)),
            const Spacer(), Text(_results.length.toString() + 'টি', style: const TextStyle(color: muted, fontSize: 12)),
          ])),
          const Divider(height: 1, color: Color(0xFFEDF1F3)),
          for (var i = 0; i < _results.length; i++) ...[
            _suggestion(_results[i]),
            if (i != _results.length - 1) const Divider(height: 1, indent: 72, color: Color(0xFFEDF1F3)),
          ],
        ],
      ]),
    );
  }

  Widget _detailRow(String label, dynamic value, {Color background = const Color(0xFFF4F7FA)}) {
    final text = _v(value);
    if (text.isEmpty) return const SizedBox.shrink();
    return Container(width: double.infinity, margin: const EdgeInsets.only(bottom: 9),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 11),
      decoration: BoxDecoration(color: background, borderRadius: BorderRadius.circular(11)),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(label, style: const TextStyle(color: muted, fontSize: 10, fontWeight: FontWeight.w700)),
        const SizedBox(height: 4),
        Text(text, style: const TextStyle(color: navy, fontSize: 12, fontWeight: FontWeight.w600, height: 1.4)),
      ]),
    );
  }

  String _systemLabel(dynamic value) {
    switch (_v(value)) {
      case 'allopathic': return 'এলোপ্যাথিক';
      case 'ayurvedic': return 'আয়ুর্বেদিক';
      case 'herbal': return 'হারবাল';
      case 'homeopathic_biochemic': return 'হোমিওপ্যাথিক / বায়োকেমিক';
      case 'unani': return 'ইউনানি';
      default: return _v(value);
    }
  }

  String _dosageFormEnglish(dynamic value) {
    final form = _v(value).toLowerCase();
    if (form.contains('capsule') || form.contains('ক্যাপসুল')) return 'Capsule';
    if (form.contains('tablet') || form.contains('ট্যাবলেট')) return 'Tablet';
    if (form.contains('injection') || form.contains('ইনজেকশন')) return 'Injection';
    if (form.contains('syrup') || form.contains('সিরাপ')) return 'Syrup';
    if (form.contains('suspension') || form.contains('সাসপেনশন')) return 'Suspension';
    if (form.contains('cream') || form.contains('ক্রিম')) return 'Cream';
    if (form.contains('drop') || form.contains('ড্রপ')) return 'Drop';
    return _v(value);
  }

  String _packSizeDisplay(dynamic label, dynamic units) {
    final match = RegExp(r'(\\d+)\\s*[x×]\\s*(\\d+)', caseSensitive: false)
        .firstMatch(_v(label));
    if (match != null) {
      final packs = int.tryParse(match.group(1)!) ?? 0;
      final perPack = int.tryParse(match.group(2)!) ?? 0;
      if (packs > 0 && perPack > 0) return '$packs × $perPack = ${packs * perPack}';
    }
    final count = int.tryParse(_v(units));
    return count == null ? _v(units) : '$count';
  }

  int? _moneyPaisa(dynamic value) {
    final raw = _v(value).replaceAll(',', '').replaceAll('৳', '').trim();
    final match = RegExp(r'^(\\d+)(?:\\.(\\d{1,2}))?$').firstMatch(raw);
    if (match == null) return null;
    final whole = int.tryParse(match.group(1)!) ?? 0;
    final fraction = (match.group(2) ?? '').padRight(2, '0');
    return whole * 100 + (int.tryParse(fraction) ?? 0);
  }

  String _formatPaisa(int paisa) =>
      '৳ ${paisa ~/ 100}.${(paisa % 100).toString().padLeft(2, '0')}';

  Widget _details(Map<String, dynamic> item) {
    final company = item['pharma_companies'];
    final companyName = company is Map ? _v(company['name']) : '';
    final packMatch = RegExp(r'(\d+)\s*[x×]\s*(\d+)', caseSensitive: false).firstMatch(_v(item['pack_label']));
    final unitsPerStrip = packMatch == null ? null : int.tryParse(packMatch.group(2)!);
    final unitPaisa = _moneyPaisa(item['unit_mrp']);
    final stripPrice = unitPaisa != null && unitsPerStrip != null ? _formatPaisa(unitPaisa * unitsPerStrip) : null;
    final packSize = _packSizeDisplay(item['pack_label'], item['units_per_pack']);
    final english = _englishDetails;
    final detailLabel = (String bn, String en) => english ? en : bn;

    Widget infoBox(String label, String value, Color color, IconData icon) {
      if (value.trim().isEmpty) return const SizedBox.shrink();
      return Container(
        width: double.infinity,
        margin: const EdgeInsets.only(bottom: 8),
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 11),
        decoration: BoxDecoration(color: color, borderRadius: BorderRadius.circular(11)),
        child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Icon(icon, size: 18, color: navy), const SizedBox(width: 8),
          Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(label, style: const TextStyle(color: muted, fontSize: 10, fontWeight: FontWeight.w700)),
            const SizedBox(height: 4),
            Text(value, style: const TextStyle(color: navy, fontSize: 12, fontWeight: FontWeight.w800)),
          ])),
        ]),
      );
    }
    Widget metricTile(String label, String value, Color color) => Container(
      width: double.infinity,
      constraints: const BoxConstraints(minHeight: 72),
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 10),
      decoration: BoxDecoration(
        color: color,
        borderRadius: BorderRadius.circular(11),
        border: Border.all(color: navy.withValues(alpha: .06)),
      ),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Text(label, textAlign: TextAlign.center,
            maxLines: 1, overflow: TextOverflow.ellipsis,
            style: const TextStyle(color: muted, fontSize: 10, fontWeight: FontWeight.w700)),
          const SizedBox(height: 6),
          Text(value, textAlign: TextAlign.center,
            maxLines: 2, overflow: TextOverflow.ellipsis,
            style: const TextStyle(color: navy, fontSize: 15, fontWeight: FontWeight.w900)),
        ],
      ),
    );

    return Padding(
      padding: const EdgeInsets.only(top: 10, bottom: 8),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          IconButton(onPressed: _closeMedicine, tooltip: 'বন্ধ করুন', visualDensity: VisualDensity.compact,
            icon: const Icon(Icons.arrow_back_rounded, color: teal, size: 22)),
          const Spacer(),
          TextButton.icon(onPressed: () => setState(() => _englishDetails = !_englishDetails),
            icon: const Icon(Icons.translate_rounded, size: 16),
            label: Text(_englishDetails ? 'বাংলা' : 'For English'),
            style: TextButton.styleFrom(foregroundColor: teal)),
        ]),
        Padding(padding: const EdgeInsets.symmetric(vertical: 5), child: Column(
          crossAxisAlignment: CrossAxisAlignment.start, children: [
            Row(children: [
              const Icon(Icons.verified_rounded, color: Color(0xFF219A79), size: 19), const SizedBox(width: 7),
              Expanded(child: Text(_v(item['brand_name']),
                style: const TextStyle(fontSize: 22, height: 1.2, color: navy, fontWeight: FontWeight.w900))),
            ]),
            if (_v(item['dosage_form']).isNotEmpty)
              Padding(padding: const EdgeInsets.only(top: 5), child: Text(_dosageFormEnglish(item['dosage_form']),
                style: const TextStyle(fontSize: 13, color: navy, fontWeight: FontWeight.w700))),
            if (_v(item['generic_name']).isNotEmpty || _v(item['strength']).isNotEmpty)
              Padding(padding: const EdgeInsets.only(top: 5), child: Text([
                _v(item['generic_name']), _v(item['strength']),
              ].where((e) => e.isNotEmpty).join(' · '),
                style: const TextStyle(fontSize: 12, color: muted, fontWeight: FontWeight.w600))),
          ],
        )),
        const SizedBox(height: 12),
        LayoutBuilder(builder: (context, constraints) {
          final tileWidth = (constraints.maxWidth - 10) / 2;
          final unitAmount = _v(item['unit_mrp']).isEmpty ? 'তথ্য নেই' : '৳ ' + _v(item['unit_mrp']);
          final stripAmount = stripPrice == null ? '' : '৳ ' + stripPrice.replaceFirst('৳ ', '');
          final boxAmount = _v(item['pack_mrp']).isEmpty ? 'তথ্য নেই' : '৳ ' + _v(item['pack_mrp']);
          return Wrap(spacing: 10, runSpacing: 10, children: [
            SizedBox(width: tileWidth, child: metricTile('একক মূল্য', unitAmount, const Color(0xFFEAF5FF))),
            if (stripPrice != null) SizedBox(width: tileWidth, child: metricTile('স্ট্রিপ', stripAmount, const Color(0xFFFFF1E5))),
            SizedBox(width: tileWidth, child: metricTile('বক্স মূল্য', boxAmount, const Color(0xFFEAF8EF))),
            SizedBox(width: tileWidth, child: metricTile(detailLabel('(বক্স সাইজ)', '(Box Size)'),
              packSize.isEmpty ? 'তথ্য নেই' : packSize, const Color(0xFFF2ECFF))),
          ]);
        }),
        _medicineVariants(),
        if (companyName.isNotEmpty)
          infoBox(detailLabel('প্রস্তুতকারক প্রতিষ্ঠান', 'Manufacturer'), companyName,
            const Color(0xFFE5F6ED), Icons.factory_outlined),
        if (_systemLabel(item['therapeutic_system']).isNotEmpty)
          infoBox(detailLabel('ওষুধের শ্রেণি', 'Medicine Class'), _systemLabel(item['therapeutic_system']),
            const Color(0xFFE8F1FF), Icons.category_outlined),
        if (companyName.isNotEmpty || _systemLabel(item['therapeutic_system']).isNotEmpty)
          const SizedBox(height: 8),
        const SizedBox(height: 8),
        _detailRow(detailLabel('নিবন্ধন নম্বর (DAR)', 'Registration Number (DAR)'), item['registration_number'],
          background: const Color(0xFFFFF4E5)),
        _detailRow(detailLabel('ব্যবহার', 'Uses'), item['use_for'], background: const Color(0xFFEAF5FF)),
        _detailRow(detailLabel('বিবরণ', 'Description'), item['description'], background: const Color(0xFFF2EDFF)),
        const SizedBox(height: 12),
        Container(padding: const EdgeInsets.all(13),
          decoration: BoxDecoration(color: const Color(0xFFFFF8E8), borderRadius: BorderRadius.circular(12)),
          child: Text(english
            ? 'This information is for general awareness only and is not a substitute for diagnosis or treatment. Consult a qualified healthcare professional before using any medicine.'
            : 'এই তথ্য সাধারণ জ্ঞাতার্থে। রোগ নির্ণয়, ওষুধ নির্বাচন বা চিকিৎসার বিকল্প নয়। ওষুধ ব্যবহারের আগে চিকিৎসক বা নিবন্ধিত ফার্মাসিস্টের পরামর্শ নিন.',
            style: const TextStyle(color: Color(0xFF795B20), fontSize: 11, height: 1.5))),
      ]),
    );
  }

  Widget _priceLine(String label, dynamic value) {
    final amount = _v(value).isEmpty ? 'তথ্য নেই' : '৳ ${_v(value)}';
    return Column(crossAxisAlignment: CrossAxisAlignment.end, children: [
      Text(amount, style: const TextStyle(color: navy, fontSize: 16, fontWeight: FontWeight.w900)),
      Text(label, style: const TextStyle(color: muted, fontSize: 10)),
    ]);
  }

  Widget _pill(IconData icon, String label) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
    decoration: BoxDecoration(color: const Color(0xFFEAF4F5), borderRadius: BorderRadius.circular(30)),
    child: Row(mainAxisSize: MainAxisSize.min, children: [
      Icon(icon, color: teal, size: 16), const SizedBox(width: 7),
      Text(label, style: const TextStyle(color: navy, fontSize: 11, fontWeight: FontWeight.w700)),
    ]),
  );

  @override
  Widget build(BuildContext context) {
    final width = MediaQuery.sizeOf(context).width;
    final horizontal = width < 600 ? 18.0 : width < 1000 ? 36.0 : 72.0;
    final columns = width >= 1100 ? 4 : width >= 760 ? 3 : 2;
    final showCatalog = _search.text.trim().isEmpty;
    final selectedCatalogIndex = _selected == null ? -1 : _catalog.indexWhere((item) => _v(item['id']) == _v(_selected!['id']));
    final heading = _companyFilter == null ? 'বাংলাদেশের ওষুধের ক্যাটালগ' : 'নির্বাচিত প্রতিষ্ঠানের ওষুধ';
    return Scaffold(
      backgroundColor: const Color(0xFFF4F7FA),
      body: SafeArea(child: CustomScrollView(controller: _pageScroll, slivers: [
        SliverToBoxAdapter(child: Container(
          color: Colors.white,
          padding: EdgeInsets.symmetric(horizontal: horizontal, vertical: 15),
          child: Center(child: ConstrainedBox(constraints: const BoxConstraints(maxWidth: 1240),
            child: Row(children: [
              Container(width: 46, height: 46,
                decoration: BoxDecoration(gradient: const LinearGradient(colors: [Color(0xFF087F8C), Color(0xFF174A72)]), borderRadius: BorderRadius.circular(15)),
                child: const Icon(Icons.local_pharmacy_rounded, color: Colors.white, size: 27)),
              const SizedBox(width: 12),
              const Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text('MediStock', style: TextStyle(color: navy, fontWeight: FontWeight.w900, fontSize: 22, letterSpacing: -0.5)),
                Text('বাংলাদেশের ওষুধের তথ্যভান্ডার', style: TextStyle(color: muted, fontSize: 8, letterSpacing: 1.1, fontWeight: FontWeight.w800)),
              ]),
              const Spacer(),
              if (width >= 650) const Text('ওষুধ ও প্রস্তুতকারকের তথ্যভান্ডার', style: TextStyle(color: muted, fontSize: 12, fontWeight: FontWeight.w600)),
              const SizedBox(width: 12),
              IconButton(onPressed: _showAllProducts, tooltip: 'সব ওষুধ', icon: const Icon(Icons.grid_view_rounded, color: teal)),
            ]))))),
        SliverToBoxAdapter(child: Container(
          decoration: const BoxDecoration(
            gradient: LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight,
              colors: [Color(0xFFE8F5F4), Color(0xFFF4F7FA), Color(0xFFEAF0FA)]),
          ),
          padding: EdgeInsets.fromLTRB(horizontal, width < 600 ? 34 : 52, horizontal, 38),
          child: Center(child: ConstrainedBox(constraints: const BoxConstraints(maxWidth: 900),
            child: Column(children: [
              Container(padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 7),
                decoration: BoxDecoration(color: Colors.white.withValues(alpha: .85), borderRadius: BorderRadius.circular(30),
                  border: Border.all(color: const Color(0xFFD6E7E7))),
                child: const Text('বাংলাদেশের ওষুধের তথ্যভান্ডার',
                  style: TextStyle(color: teal, fontSize: 9, letterSpacing: 1.2, fontWeight: FontWeight.w900))),
              const SizedBox(height: 17),
              Text('বাংলাদেশের ওষুধের\nসম্পূর্ণ তথ্য এক জায়গায়',
                textAlign: TextAlign.center,
                style: TextStyle(color: navy, fontSize: width < 600 ? 30 : 42, height: 1.15, fontWeight: FontWeight.w900, letterSpacing: -1)),
              const SizedBox(height: 12),
              const Text('ওষুধের নাম, মাত্রা ও প্রস্তুতকারক প্রতিষ্ঠানের তথ্য সহজে খুঁজুন',
                textAlign: TextAlign.center, style: TextStyle(color: muted, fontSize: 13, height: 1.5)),
              const SizedBox(height: 23),
              _searchBox(),
              _suggestions(),
              if (_selected != null && (!showCatalog || selectedCatalogIndex < 0))
                TapRegion(groupId: _selected, onTapOutside: (_) => _closeMedicine(), child: _details(_selected!)),
            ]))))),
        if (showCatalog) ...[
          SliverToBoxAdapter(child: Padding(
            padding: EdgeInsets.fromLTRB(horizontal, 27, horizontal, 13),
            child: Center(child: ConstrainedBox(constraints: const BoxConstraints(maxWidth: 1240),
              child: Row(children: [
                const Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text('ফার্মাসিউটিক্যাল কোম্পানি', style: TextStyle(color: navy, fontSize: 19, fontWeight: FontWeight.w900)),
                  SizedBox(height: 4),
                  Text('প্রস্তুতকারক প্রতিষ্ঠান নির্বাচন করে তাদের ওষুধ দেখুন', style: TextStyle(color: muted, fontSize: 11)),
                ])),
                TextButton(onPressed: _showAllProducts, child: const Text('সব প্রতিষ্ঠান')),
              ]))))),
          SliverToBoxAdapter(child: SizedBox(
            height: 143,
            child: _companies.isEmpty
              ? const Center(child: Text('কোম্পানির তথ্য যুক্ত হলে এখানে দেখা যাবে।', style: TextStyle(color: muted, fontSize: 12)))
              : ListView.separated(
                  padding: EdgeInsets.symmetric(horizontal: horizontal),
                  scrollDirection: Axis.horizontal,
                  itemCount: _companies.length,
                  separatorBuilder: (_, __) => const SizedBox(width: 12),
                  itemBuilder: (_, i) => _companyCard(_companies[i], i),
                ),
          )),
          SliverToBoxAdapter(child: Padding(
            padding: EdgeInsets.fromLTRB(horizontal, 30, horizontal, 15),
            child: Center(child: ConstrainedBox(constraints: const BoxConstraints(maxWidth: 1240),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(heading, style: const TextStyle(color: navy, fontSize: 19, fontWeight: FontWeight.w900)),
                  const SizedBox(height: 4),
                  Text(_companyFilter == null ? 'সব যাচাইকৃত ও সক্রিয় ওষুধ' : 'প্রতিষ্ঠানের যাচাইকৃত ও সক্রিয় ওষুধ',
                    style: const TextStyle(color: muted, fontSize: 11)),
                ]),
                if (_companyFilter != null) Padding(
                  padding: const EdgeInsets.only(top: 10),
                  child: Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
                    OutlinedButton.icon(
                      onPressed: _profileLoading ? null : () {
                        final company = _companies.firstWhere(
                          (item) => item['id'].toString() == _companyFilter,
                          orElse: () => <String, dynamic>{'id': _companyFilter, 'name': 'কোম্পানি'},
                        );
                        _showCompanyProfile(company);
                      },
                      icon: const Icon(Icons.info_outline_rounded, size: 17),
                      label: const Text('কোম্পানি সম্পর্কে জানুন'),
                    ),
                    TextButton(onPressed: _showAllProducts, child: const Text('সব ওষুধ দেখুন')),
                  ]),
                ),
              ]))))),
          if (_catalog.isEmpty && _catalogLoading)
            const SliverToBoxAdapter(child: Padding(padding: EdgeInsets.all(30), child: Center(child: CircularProgressIndicator(color: teal))))
          else if (_catalog.isEmpty)
            const SliverToBoxAdapter(child: Padding(padding: EdgeInsets.all(28), child: Center(
              child: Text('এখনো কোনো যাচাইকৃত ওষুধের তথ্য প্রকাশ করা হয়নি। Admin Panel থেকে যাচাইকৃত পণ্য প্রকাশ করলে এখানে দেখা যাবে।',
                textAlign: TextAlign.center, style: TextStyle(color: muted, fontSize: 12, height: 1.6)))))
          else
            SliverPadding(
              padding: EdgeInsets.symmetric(horizontal: horizontal),
              sliver: SliverList(
                delegate: SliverChildBuilderDelegate(
                  (context, rowIndex) {
                    final rowCount = (_catalog.length / columns).ceil();
                    if (rowIndex >= rowCount) return const SizedBox.shrink();
                    final start = rowIndex * columns;
                    final end = (start + columns).clamp(0, _catalog.length);
                    final rowHasSelection = selectedCatalogIndex >= start && selectedCatalogIndex < end;
                    if (rowHasSelection) {
                      return Padding(
                        padding: const EdgeInsets.only(bottom: 13),
                        child: TapRegion(
                          groupId: _selected,
                          onTapOutside: (_) => _closeMedicine(),
                          child: _details(_selected!),
                        ),
                      );
                    }
                    return Padding(
                      padding: const EdgeInsets.only(bottom: 13),
                      child: LayoutBuilder(
                        builder: (context, constraints) {
                          final tileWidth = (constraints.maxWidth - 13 * (columns - 1)) / columns;
                          return Wrap(
                            spacing: 13,
                            runSpacing: 13,
                            children: [
                              for (var itemIndex = start; itemIndex < end; itemIndex++)
                                SizedBox(
                                  width: tileWidth,
                                  height: 224,
                                  child: _productCard(_catalog[itemIndex], itemIndex),
                                ),
                            ],
                          );
                        },
                      ),
                    );
                  },
                  childCount: (_catalog.length / columns).ceil(),
                ),
              ),
            ),
          SliverToBoxAdapter(child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 25),
            child: Center(child: _catalogLoading
              ? const CircularProgressIndicator(strokeWidth: 2, color: teal)
              : _catalogHasMore
                ? OutlinedButton.icon(onPressed: _loadCatalog, icon: const Icon(Icons.expand_more_rounded), label: const Text('আরও ওষুধ দেখুন'))
                : const Text('সব প্রকাশিত ওষুধ দেখানো হয়েছে', style: TextStyle(color: muted, fontSize: 11))),
          )),
        ],
        SliverToBoxAdapter(child: Padding(
          padding: EdgeInsets.fromLTRB(horizontal, 22, horizontal, 25),
          child: Center(child: ConstrainedBox(constraints: const BoxConstraints(maxWidth: 1240),
            child: Column(children: [
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(20),
                decoration: BoxDecoration(
                  gradient: const LinearGradient(colors: [Color(0xFF12344A), Color(0xFF087F8C)]),
                  borderRadius: BorderRadius.circular(20),
                ),
                child: Row(children: [
                  const Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text('সঠিক তথ্য, সচেতন সিদ্ধান্ত', style: TextStyle(color: Colors.white, fontSize: 16, fontWeight: FontWeight.w900)),
                    SizedBox(height: 5),
                    Text('প্রকাশিত প্রতিটি পণ্যের তথ্য যাচাই সাপেক্ষে দেখানো হয়।',
                      style: TextStyle(color: Color(0xFFD9EEEE), fontSize: 11, height: 1.5)),
                  ])),
                  const SizedBox(width: 12),
                  const Icon(Icons.verified_user_rounded, color: Colors.white, size: 35),
                ]),
              ),
              const SizedBox(height: 20),
              const Text('© MediStock • ওষুধের তথ্য প্রকাশের আগে নির্ভরযোগ্য উৎস যাচাই করা হয়',
                textAlign: TextAlign.center, style: TextStyle(color: muted, fontSize: 10)),
              TextButton(onPressed: () => Navigator.of(context).pushNamed('/admin'),
                child: const Text('প্রশাসকের প্রবেশ', style: TextStyle(fontSize: 11, color: muted))),
            ]))))),
      ])),
    );
  }
}
