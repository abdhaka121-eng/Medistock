import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

class WebsitePublicationPage extends StatefulWidget {
  const WebsitePublicationPage({super.key});
  @override
  State<WebsitePublicationPage> createState() => _WebsitePublicationPageState();
}

class _WebsitePublicationPageState extends State<WebsitePublicationPage> {
  bool _loading = true;
  bool _publishing = false;
  String? _error;
  List<Map<String, dynamic>> _items = [];

  @override
  void initState() {
    super.initState();
    _loadPending();
  }

  Future<void> _loadPending() async {
    if (mounted) setState(() { _loading = true; _error = null; });
    try {
      final db = Supabase.instance.client;
      final user = db.auth.currentUser;
      if (user == null) throw Exception('Admin login প্রয়োজন।');
      final profile = await db.from('profiles').select('role,is_active')
          .eq('id', user.id).maybeSingle();
      if (profile == null || profile['is_active'] != true ||
          !['admin', 'super_admin'].contains(profile['role']?.toString().toLowerCase())) {
        throw Exception('শুধু সক্রিয় Admin এই অংশ ব্যবহার করতে পারবেন।');
      }
      final rows = await db.from('medicine_master')
          .select('id,brand_name,generic_name,strength,dosage_form,pack_label,units_per_pack,use_for,description,unit_mrp,pack_mrp,source_name,source_url,created_at,pharma_companies(name)')
          .eq('is_active', true)
          .eq('data_status', 'pending')
          .isFilter('verified_at', null)
          .order('created_at', ascending: false)
          .limit(500);
      if (mounted) setState(() {
        _items = List<Map<String, dynamic>>.from(rows);
        _loading = false;
      });
    } catch (e) {
      if (mounted) setState(() { _error = e.toString().replaceFirst('Exception: ', ''); _loading = false; });
    }
  }

  Future<void> _publish(Map<String, dynamic> item) async {
    if (_publishing) return;
    final sourceName = item['source_name']?.toString().trim() ?? '';
    final sourceUrl = item['source_url']?.toString().trim() ?? '';
    if (sourceName.isEmpty || !sourceUrl.startsWith('https://')) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
        content: Text('প্রকাশের আগে Medicine Master থেকে নির্ভরযোগ্য Source Name ও HTTPS URL যোগ করুন।'),
      ));
      return;
    }
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Website-এ প্রকাশ করবেন?'),
        content: Text('“${item['brand_name']}” পণ্যটি যাচাই করে Public Website-এ প্রকাশ করা হবে। প্রকাশের পর পাবলিক ব্যবহারকারীরা এটি দেখতে পারবেন।'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('এখন নয়')),
          FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('যাচাই করে প্রকাশ')),
        ],
      ),
    );
    if (ok != true || !mounted) return;
    setState(() => _publishing = true);
    try {
      final db = Supabase.instance.client;
      final user = db.auth.currentUser;
      if (user == null) throw Exception('Admin login session পাওয়া যায়নি।');
      final profile = await db.from('profiles').select('role,is_active')
          .eq('id', user.id).maybeSingle();
      if (profile == null || profile['is_active'] != true ||
          !['admin', 'super_admin'].contains(profile['role']?.toString().toLowerCase())) {
        throw Exception('Admin অনুমতি যাচাই করা যায়নি।');
      }
      await db.from('medicine_master').update({
        'data_status': 'verified',
        'verified_at': DateTime.now().toUtc().toIso8601String(),
        'is_active': true,
        'updated_at': DateTime.now().toUtc().toIso8601String(),
      }).eq('id', item['id']).eq('data_status', 'pending').isFilter('verified_at', null);
      if (!mounted) return;
      setState(() => _items.removeWhere((row) => row['id'] == item['id']));
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
        content: Text('পণ্যটি Public Website-এ প্রকাশ করা হয়েছে।'),
      ));
    } catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(
        content: Text('প্রকাশ করা যায়নি: ${e.toString().replaceFirst('Exception: ', '')}'),
      ));
    } finally {
      if (mounted) setState(() => _publishing = false);
    }
  }

  Widget _detail(String label, dynamic value) {
    if (value == null || value.toString().trim().isEmpty) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.only(top: 4),
      child: Text('$label: $value', style: const TextStyle(fontSize: 12, color: Color(0xFF627D98))),
    );
  }


  Future<void> _runAiForSection(Map<String, dynamic> item, String sectionTitle, String instruction) async {
    final medicineContext = <String, dynamic>{
      'Brand Name': item['brand_name'],
      'Generic Name': item['generic_name'],
      'Strength': item['strength'],
      'Dosage Form': item['dosage_form'],
      'Company': (item['pharma_companies'] is Map) ? item['pharma_companies']['name'] : null,
      'Pack Size': item['pack_label'],
      'Indication already recorded': item['use_for'],
      'Description already recorded': item['description'],
      'Source Name': item['source_name'],
      'Source URL': item['source_url'],
    };
    showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (dialogContext) => const AlertDialog(
        content: Row(children: [
          SizedBox(width: 22, height: 22, child: CircularProgressIndicator(strokeWidth: 2)),
          SizedBox(width: 14),
          Expanded(child: Text('AI এই Item-এর নির্দিষ্ট অংশ নিয়ে কাজ শুরু করেছে...')),
        ]),
      ),
    );
    var loadingDialogOpen = true;
    try {
      final prompt = '''
আপনি MediStock-এর medicine information research assistant। নিচের ওষুধটির শুধু "$sectionTitle" অংশ তৈরি/যাচাই করুন।
ওষুধের তথ্য: ${medicineContext.entries.map((e) => '${e.key}: ${e.value ?? 'তথ্য নেই'}').join('\n')}
কাজ: $instruction
নিরাপত্তা: কোনো তথ্য অনুমান করে লিখবেন না। নির্ভরযোগ্য উৎসে নিশ্চিত না হলে স্পষ্টভাবে "যাচাইযোগ্য তথ্য পাওয়া যায়নি" বলুন। Brand/Generic/Strength/Manufacturer মিলিয়ে একই ওষুধ নিশ্চিত না হলে তথ্য প্রয়োগ করবেন না। রোগ নির্ণয়, ব্যক্তিগত চিকিৎসা বা রোগীভিত্তিক ডোজ দেবেন না। সাধারণ পাঠকের উপযোগী সহজ বাংলায় লিখুন, Generic Name ও মেডিকেল টার্ম ইংরেজিতে রাখুন। সম্ভাব্য নির্ভরযোগ্য তথ্যসূত্রের নাম/URL আলাদা করে দিন; বানানো URL দেবেন না। এটি Admin review-এর জন্য খসড়া, প্রকাশিত চিকিৎসা-পরামর্শ নয়।
শুধু "$sectionTitle" অংশের খসড়া দিন; অন্য বিভাগ লিখবেন না।
''';
      final response = await Supabase.instance.client.functions.invoke(
        'medistock-ai-chat',
        body: {'messages': [
          {'role': 'user', 'text': prompt}
        ]},
      );
      if (!mounted) return;
      Navigator.of(context, rootNavigator: true).pop();
      loadingDialogOpen = false;
      final data = response.data;
      if (data is! Map || data['reply'] == null) {
        throw Exception(data is Map ? (data['error'] ?? 'AI উত্তর দেয়নি।') : 'AI উত্তর পাওয়া যায়নি।');
      }
      await showDialog<void>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: Row(children: [
            const Icon(Icons.auto_awesome, color: Color(0xFF087F8C)),
            const SizedBox(width: 8),
            Expanded(child: Text('$sectionTitle — AI খসড়া')),
          ]),
          content: SizedBox(
            width: 620,
            child: SingleChildScrollView(child: SelectableText(
              data['reply'].toString(),
              style: const TextStyle(height: 1.5, fontSize: 13),
            )),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('বন্ধ করুন')),
          ],
        ),
      );
    } catch (e) {
      if (mounted) {
        if (loadingDialogOpen) Navigator.of(context, rootNavigator: true).maybePop();
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(
          content: Text('AI কাজ সম্পন্ন করতে পারেনি: ${e.toString().replaceFirst('Exception: ', '')}'),
        ));
      }
    }
  }

  Widget _aiSectionBox(Map<String, dynamic> item, String title, String subtitle, IconData icon, String instruction) {
    return Container(
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(11),
        border: Border.all(color: const Color(0xFFDCE7ED)),
      ),
      padding: const EdgeInsets.fromLTRB(11, 10, 7, 10),
      child: Row(children: [
        Icon(icon, size: 20, color: const Color(0xFF087F8C)),
        const SizedBox(width: 8),
        Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(title, style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: Color(0xFF243B53))),
          const SizedBox(height: 2),
          Text(subtitle, style: const TextStyle(fontSize: 10, color: Color(0xFF8293A3))),
        ])),
        IconButton(
          tooltip: 'এই অংশে AI দিয়ে কাজ শুরু করুন',
          visualDensity: VisualDensity.compact,
          onPressed: _publishing ? null : () => _runAiForSection(
            item, title, instruction,
          ),
          icon: const Icon(Icons.visibility_rounded, size: 19, color: Color(0xFF087F8C)),
        ),
      ]),
    );
  }

  Widget _aiSections(Map<String, dynamic> item) {
    final sections = <Widget>[
      _aiSectionBox(item, 'ওষুধের পরিচিতি', 'Composition, শ্রেণি ও পরিচয়', Icons.medication_outlined,
        'Composition, pharmacological class এবং ওষুধের পরিচয় লিখুন।'),
      _aiSectionBox(item, 'ব্যবহার ও কার্যকারিতা', 'Uses, indications ও mechanism', Icons.health_and_safety_outlined,
        'প্রমাণসমর্থিত ব্যবহার, indication এবং কীভাবে কাজ করে তা ব্যাখ্যা করুন।'),
      _aiSectionBox(item, 'সেবনবিধি', 'সাধারণ নির্দেশনা ও dose সতর্কতা', Icons.schedule_rounded,
        'শুধু অনুমোদিত লেবেল/লিফলেটে থাকা সাধারণ administration guidance দিন; ব্যক্তিগত dose নির্ধারণ নয়।'),
      _aiSectionBox(item, 'পার্শ্বপ্রতিক্রিয়া', 'Common ও serious adverse effects', Icons.warning_amber_rounded,
        'সাধারণ ও গুরুতর adverse effects এবং জরুরি সতর্কতার লক্ষণ লিখুন।'),
      _aiSectionBox(item, 'সতর্কতা ও Contraindications', 'কারা সতর্ক থাকবেন', Icons.shield_outlined,
        'Contraindications, precautions এবং বিশেষ ঝুঁকির বিষয় লিখুন।'),
      _aiSectionBox(item, 'Drug Interactions', 'অন্যান্য ওষুধের সঙ্গে মিথস্ক্রিয়া', Icons.compare_arrows_rounded,
        'গুরুত্বপূর্ণ clinically relevant drug interactions লিখুন; নিশ্চিত না হলে উল্লেখ করুন।'),
      _aiSectionBox(item, 'গর্ভাবস্থা ও স্তন্যদান', 'Pregnancy ও breastfeeding', Icons.pregnant_woman_rounded,
        'Pregnancy এবং lactation বিষয়ে নির্ভরযোগ্য তথ্য ও অনিশ্চয়তা লিখুন।'),
      _aiSectionBox(item, 'শিশু ও বয়স্কদের সতর্কতা', 'বিশেষ জনগোষ্ঠী', Icons.family_restroom_rounded,
        'শিশু ও বয়স্কদের ক্ষেত্রে প্রাসঙ্গিক সতর্কতা লিখুন; dose অনুমান করবেন না।'),
      _aiSectionBox(item, 'সংরক্ষণ পদ্ধতি', 'Storage ও handling', Icons.inventory_2_outlined,
        'প্রস্তুতকারকের নির্দেশনা অনুযায়ী storage condition ও handling লিখুন।'),
      _aiSectionBox(item, 'প্রশ্নোত্তর (FAQ)', 'সাধারণ ব্যবহারকারীর প্রশ্ন', Icons.quiz_outlined,
        'ওষুধটি নিয়ে সাধারণ মানুষের সম্ভাব্য ৫-৭টি প্রশ্ন ও নিরাপদ, তথ্যভিত্তিক উত্তর দিন।'),
      _aiSectionBox(item, 'তথ্যসূত্র', 'Official leaflet ও trusted sources', Icons.source_outlined,
        'এই নির্দিষ্ট ওষুধের নির্ভরযোগ্য official source, leaflet ও regulator reference শনাক্ত করুন।'),
    ];
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      const SizedBox(height: 15),
      const Text('Public Website-এর বিস্তারিত তথ্য — AI Option Box',
        style: TextStyle(fontSize: 14, fontWeight: FontWeight.w800, color: Color(0xFF102A43))),
      const SizedBox(height: 4),
      const Text('প্রতিটি Box-এর চোখের আইকনে চাপলে AI শুধু ওই অংশের খসড়া তৈরি করবে।',
        style: TextStyle(fontSize: 11, color: Color(0xFF627D98))),
      const SizedBox(height: 9),
      LayoutBuilder(builder: (context, constraints) {
        final columns = constraints.maxWidth >= 700 ? 2 : 1;
        return GridView.count(
          crossAxisCount: columns,
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          childAspectRatio: columns == 2 ? 4.7 : 5.0,
          crossAxisSpacing: 8,
          mainAxisSpacing: 8,
          children: sections,
        );
      }),
    ]);
  }

  Widget _itemCard(Map<String, dynamic> item) {
    final company = item['pharma_companies'];
    final companyName = company is Map ? company['name'] : null;
    return Card(
      margin: const EdgeInsets.only(bottom: 12),
      elevation: 0,
      color: Colors.white,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(14),
        side: const BorderSide(color: Color(0xFFE3EAF0)),
      ),
      child: Padding(
        padding: const EdgeInsets.all(15),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            const Icon(Icons.pending_actions_rounded, color: Color(0xFFB7791F)),
            const SizedBox(width: 9),
            Expanded(child: Text(item['brand_name']?.toString() ?? 'নাম নেই',
              style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w800, color: Color(0xFF102A43)))),
            const Chip(label: Text('প্রকাশের অপেক্ষায়', style: TextStyle(fontSize: 10))),
          ]),
          _detail('Generic Name', item['generic_name']),
          _detail('Company', companyName),
          _detail('Strength', item['strength']),
          _detail('Dosage Form', item['dosage_form']),
          _detail('Pack Size', item['pack_label']),
          _detail('Pieces per pack', item['units_per_pack']),
          _detail('Indication', item['use_for']),
          _detail('Unit MRP', item['unit_mrp']),
          _detail('Pack MRP', item['pack_mrp']),
          _detail('Source', item['source_name']),
          _detail('Source URL', item['source_url']),
          if ((item['description'] ?? '').toString().trim().isNotEmpty)
            _detail('বিবরণ', item['description']),
          _aiSections(item),
          const SizedBox(height: 13),
          SizedBox(
            width: double.infinity,
            child: FilledButton.icon(
              onPressed: _publishing ? null : () => _publish(item),
              icon: const Icon(Icons.public_rounded),
              label: const Text('যাচাই করে Website-এ প্রকাশ করুন'),
              style: FilledButton.styleFrom(
                backgroundColor: const Color(0xFF087F8C),
                foregroundColor: Colors.white,
              ),
            ),
          ),
        ]),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFF3F6F8),
      appBar: AppBar(
        title: const Text('Website প্রকাশনা'),
        backgroundColor: const Color(0xFF102A43),
        foregroundColor: Colors.white,
        actions: [
          IconButton(
            tooltip: 'রিফ্রেশ',
            onPressed: _loading || _publishing ? null : _loadPending,
            icon: const Icon(Icons.refresh_rounded),
          ),
        ],
      ),
      body: RefreshIndicator(
        onRefresh: _loadPending,
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            Container(
              padding: const EdgeInsets.all(15),
              decoration: BoxDecoration(
                color: const Color(0xFFE8F4F3),
                borderRadius: BorderRadius.circular(13),
                border: Border.all(color: const Color(0xFFC6E7E2)),
              ),
              child: const Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Icon(Icons.admin_panel_settings_rounded, color: Color(0xFF087F8C)),
                SizedBox(width: 10),
                Expanded(child: Text(
                  'নতুন Item প্রথমে এখানে জমা হবে। Admin তথ্য ও Source যাচাই করে প্রকাশ করলে তবেই Public Website-এ দেখা যাবে। Public User এই তালিকায় Item যোগ বা পরিবর্তন করতে পারবেন না।',
                  style: TextStyle(fontSize: 12, height: 1.5, color: Color(0xFF245B60)),
                )),
              ]),
            ),
            const SizedBox(height: 14),
            Row(children: [
              const Expanded(child: Text('প্রকাশের অপেক্ষায় থাকা Item',
                style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800, color: Color(0xFF102A43)))),
              Text('${_items.length}টি', style: const TextStyle(fontWeight: FontWeight.w800, color: Color(0xFF087F8C))),
            ]),
            const SizedBox(height: 12),
            if (_loading) const Padding(
              padding: EdgeInsets.all(35),
              child: Center(child: CircularProgressIndicator()),
            ),
            if (_error != null) Card(child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(children: [
                Text(_error!, style: const TextStyle(color: Colors.red)),
                const SizedBox(height: 8),
                FilledButton.icon(onPressed: _loadPending, icon: const Icon(Icons.refresh), label: const Text('আবার চেষ্টা করুন')),
              ]),
            )),
            if (!_loading && _error == null && _items.isEmpty)
              const Card(child: Padding(
                padding: EdgeInsets.all(24),
                child: Column(children: [
                  Icon(Icons.task_alt_rounded, size: 42, color: Color(0xFF087F8C)),
                  SizedBox(height: 10),
                  Text('প্রকাশের অপেক্ষায় কোনো নতুন Item নেই', style: TextStyle(fontWeight: FontWeight.w700)),
                  SizedBox(height: 5),
                  Text('Medicine Master থেকে নতুন Item যোগ করলে সেটি এখানে দেখা যাবে।',
                    textAlign: TextAlign.center, style: TextStyle(fontSize: 12, color: Color(0xFF627D98))),
                ]),
              )),
            for (final item in _items) _itemCard(item),
          ],
        ),
      ),
    );
  }
}
