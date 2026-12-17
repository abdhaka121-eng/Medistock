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
  Timer? _timer;
  bool _loading = false;
  String? _error;
  List<Map<String, dynamic>> _results = [];
  Map<String, dynamic>? _selected;
  int _request = 0;

  static const navy = Color(0xFF12344A);
  static const teal = Color(0xFF087F8C);
  static const muted = Color(0xFF647B8B);

  @override
  void dispose() {
    _timer?.cancel();
    _search.dispose();
    _focus.dispose();
    super.dispose();
  }

  void _changed(String value) {
    _timer?.cancel();
    if (value.trim().isEmpty) {
      setState(() { _results = []; _selected = null; _error = null; _loading = false; });
      return;
    }
    _timer = Timer(const Duration(milliseconds: 280), () => _find(value));
  }

  Future<void> _find(String raw) async {
    final term = raw.replaceAll(RegExp(r'[,()%_*]'), ' ').replaceAll(RegExp(r'\s+'), ' ').trim();
    if (term.isEmpty) return;
    final request = ++_request;
    setState(() { _loading = true; _error = null; _selected = null; });
    try {
      final rows = await Supabase.instance.client.from('medicine_master').select(
        'id,brand_name,generic_name,strength,dosage_form,description,use_for,unit_mrp,pack_mrp,pack_label,units_per_pack,source_name,source_url,verified_at,pharma_companies(name,source_name,source_url)')
        .eq('is_active', true)
        .eq('data_status', 'verified')
        .not('verified_at', 'is', null)
        .or('brand_name.ilike.%$term%,generic_name.ilike.%$term%,strength.ilike.%$term%,dosage_form.ilike.%$term%,use_for.ilike.%$term%')
        .order('brand_name')
        .limit(15);
      if (!mounted || request != _request) return;
      setState(() {
        _results = List<Map<String, dynamic>>.from(rows);
        _error = _results.isEmpty ? 'কোনো মিল পাওয়া যায়নি। বানান যাচাই করে আবার চেষ্টা করুন।' : null;
      });
    } catch (_) {
      if (!mounted || request != _request) return;
      setState(() { _results = []; _error = 'এই মুহূর্তে ওষুধের তথ্য পাওয়া যাচ্ছে না। কিছুক্ষণ পর আবার চেষ্টা করুন।'; });
    } finally {
      if (mounted && request == _request) setState(() => _loading = false);
    }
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
        hintText: 'ওষুধের Brand বা Generic নাম লিখুন',
        hintStyle: const TextStyle(color: Color(0xFF91A3AE), fontSize: 14),
        prefixIcon: const Icon(Icons.search_rounded, color: teal, size: 25),
        suffixIcon: _search.text.isEmpty ? null : IconButton(onPressed: _clear, icon: const Icon(Icons.close_rounded)),
        border: InputBorder.none, contentPadding: const EdgeInsets.symmetric(vertical: 21, horizontal: 14)),
    ),
  );

  Widget _suggestion(Map<String, dynamic> item) {
    final company = item['pharma_companies'];
    final companyName = company is Map ? _v(company['name']) : '';
    final meta = [ _v(item['strength']), _v(item['dosage_form']), companyName ].where((e) => e.isNotEmpty).join(' • ');
    return Material(
      color: Colors.white,
      child: InkWell(
        onTap: () { setState(() { _selected = item; _results = []; _error = null; }); FocusScope.of(context).unfocus(); },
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
            const Text('সার্চের ফলাফল', style: TextStyle(color: navy, fontWeight: FontWeight.w800, fontSize: 13)),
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

  Widget _detailRow(String label, dynamic value) {
    final text = _v(value);
    if (text.isEmpty) return const SizedBox.shrink();
    return Padding(padding: const EdgeInsets.symmetric(vertical: 10), child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
      SizedBox(width: 125, child: Text(label, style: const TextStyle(color: muted, fontSize: 13))),
      const SizedBox(width: 12),
      Expanded(child: Text(text, style: const TextStyle(color: navy, fontSize: 13, fontWeight: FontWeight.w600))),
    ]));
  }

  Widget _details(Map<String, dynamic> item) {
    final company = item['pharma_companies'];
    final companyName = company is Map ? company['name'] : null;
    final source = _v(item['source_url']).isNotEmpty ? item['source_url'] : (company is Map ? company['source_url'] : null);
    return Container(
      margin: const EdgeInsets.only(top: 22), padding: const EdgeInsets.all(22),
      decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(20),
        border: Border.all(color: const Color(0xFFDCE7EC)), boxShadow: const [BoxShadow(color: Color(0x08163B4D), blurRadius: 20, offset: Offset(0, 7))]),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          IconButton(onPressed: () => setState(() => _selected = null), icon: const Icon(Icons.arrow_back_rounded, color: teal), tooltip: 'ফিরে যান'),
          const Spacer(),
          Container(padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
            decoration: BoxDecoration(color: const Color(0xFFE7F5F1), borderRadius: BorderRadius.circular(20)),
            child: const Text('যাচাইকৃত তথ্য', style: TextStyle(color: Color(0xFF16735F), fontSize: 11, fontWeight: FontWeight.w700))),
        ]),
        const SizedBox(height: 8),
        Text(_v(item['brand_name']), style: const TextStyle(fontSize: 25, height: 1.2, color: navy, fontWeight: FontWeight.w900)),
        if (_v(item['generic_name']).isNotEmpty) Padding(padding: const EdgeInsets.only(top: 7),
          child: Text(_v(item['generic_name']), style: const TextStyle(fontSize: 15, color: muted, fontWeight: FontWeight.w600))),
        const SizedBox(height: 18), const Divider(color: Color(0xFFEDF1F3)),
        _detailRow('Strength', item['strength']),
        _detailRow('Dosage form', item['dosage_form']),
        _detailRow('প্রস্তুতকারক', companyName),
        _detailRow('ব্যবহার', item['use_for']),
        _detailRow('বিবরণ', item['description']),
        _detailRow('প্যাকের নাম', item['pack_label']),
        _detailRow('প্যাকের পরিমাণ', item['units_per_pack']),
        _detailRow('প্রতি ইউনিটের MRP', _money(item['unit_mrp'])),
        _detailRow('প্যাকের MRP', _money(item['pack_mrp'])),
        if (source != null && source.toString().startsWith('https://')) Padding(
          padding: const EdgeInsets.only(top: 12), child: SelectableText('তথ্যসূত্র: ' + source.toString(), style: const TextStyle(color: teal, fontSize: 11))),
        const SizedBox(height: 16),
        Container(padding: const EdgeInsets.all(13), decoration: BoxDecoration(color: const Color(0xFFFFF8E8), borderRadius: BorderRadius.circular(12)),
          child: const Text('এই তথ্য সাধারণ জ্ঞাতার্থে। রোগ নির্ণয়, ওষুধ নির্বাচন বা চিকিৎসার বিকল্প নয়। ওষুধ ব্যবহারের আগে চিকিৎসক বা নিবন্ধিত ফার্মাসিস্টের পরামর্শ নিন.',
            style: TextStyle(color: Color(0xFF795B20), fontSize: 11, height: 1.5))),
      ]),
    );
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
    return Scaffold(
      backgroundColor: const Color(0xFFF5F8FA),
      body: SafeArea(child: CustomScrollView(slivers: [
        SliverToBoxAdapter(child: Container(color: Colors.white, padding: EdgeInsets.symmetric(horizontal: horizontal, vertical: 16),
          child: Center(child: ConstrainedBox(constraints: const BoxConstraints(maxWidth: 1160), child: Row(children: [
            Container(width: 44, height: 44, decoration: BoxDecoration(color: const Color(0xFFE2F3F1), borderRadius: BorderRadius.circular(14)),
              child: const Icon(Icons.local_pharmacy_rounded, color: teal, size: 27)),
            const SizedBox(width: 12),
            const Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text('MediStock', style: TextStyle(color: navy, fontWeight: FontWeight.w900, fontSize: 21, letterSpacing: -0.5)),
              Text('MEDICINE INFORMATION', style: TextStyle(color: muted, fontSize: 9, letterSpacing: 1.4, fontWeight: FontWeight.w700)),
            ]),
            const Spacer(),
            if (width >= 600) const Text('ওষুধ সম্পর্কে নির্ভরযোগ্য তথ্য', style: TextStyle(color: muted, fontSize: 12, fontWeight: FontWeight.w600)),
          ]))))),
        SliverToBoxAdapter(child: Container(
          decoration: const BoxDecoration(gradient: LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight,
            colors: [Color(0xFFEAF5F4), Color(0xFFF5F8FA), Color(0xFFEAF0F5)])),
          padding: EdgeInsets.fromLTRB(horizontal, width < 600 ? 42 : 70, horizontal, 46),
          child: Center(child: ConstrainedBox(constraints: const BoxConstraints(maxWidth: 800), child: Column(children: [
            Container(padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 7),
              decoration: BoxDecoration(color: Colors.white.withValues(alpha: 0.8), borderRadius: BorderRadius.circular(30), border: Border.all(color: const Color(0xFFD6E7E7))),
              child: const Text('BANGLADESH MEDICINE DIRECTORY', style: TextStyle(color: teal, fontSize: 10, letterSpacing: 1.3, fontWeight: FontWeight.w800))),
            const SizedBox(height: 19),
            Text('ওষুধের তথ্য খুঁজুন\nসহজে ও দ্রুত', textAlign: TextAlign.center,
              style: TextStyle(color: navy, fontSize: width < 600 ? 31 : 43, height: 1.18, fontWeight: FontWeight.w900, letterSpacing: -1)),
            const SizedBox(height: 13),
            const Text('Brand, Generic, Strength ও প্রস্তুতকারকের তথ্য এক জায়গায়', textAlign: TextAlign.center,
              style: TextStyle(color: muted, fontSize: 14, height: 1.5)),
            const SizedBox(height: 27),
            _searchBox(), _suggestions(),
            if (_selected != null) _details(_selected!),
            const SizedBox(height: 20),
            Wrap(alignment: WrapAlignment.center, spacing: 9, runSpacing: 9, children: [
              _pill(Icons.search_rounded, 'স্মার্ট সার্চ'),
              _pill(Icons.verified_outlined, 'যাচাইকৃত তথ্য'),
              _pill(Icons.phone_iphone_rounded, 'মোবাইল উপযোগী'),
            ]),
          ])))),
        ),
        SliverToBoxAdapter(child: Padding(padding: EdgeInsets.fromLTRB(horizontal, 25, horizontal, 22),
          child: Center(child: ConstrainedBox(constraints: const BoxConstraints(maxWidth: 1160), child: Column(children: [
            const Text('সঠিক তথ্য, সচেতন সিদ্ধান্ত', style: TextStyle(color: navy, fontWeight: FontWeight.w800, fontSize: 17)),
            const SizedBox(height: 7),
            const Text('MediStock-এ কেবল সক্রিয় ও যাচাইকৃত ওষুধের তথ্য প্রকাশ করা হবে.', textAlign: TextAlign.center,
              style: TextStyle(color: muted, fontSize: 12, height: 1.5)),
            const SizedBox(height: 19), const Divider(color: Color(0xFFDCE5EA)), const SizedBox(height: 13),
            const Text('© MediStock • ওষুধের তথ্যের জন্য নির্ভরযোগ্য উৎস যাচাই করুন', textAlign: TextAlign.center,
              style: TextStyle(color: muted, fontSize: 11)),
            TextButton(onPressed: () {
              final uri = Uri.base.replace(fragment: 'admin');
              ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Admin প্রবেশের ঠিকানা: ' + uri.toString())));
            }, child: const Text('প্রশাসনিক প্রবেশ', style: TextStyle(fontSize: 11, color: muted))),
          ]))))),
      ])),
    );
  }
}
