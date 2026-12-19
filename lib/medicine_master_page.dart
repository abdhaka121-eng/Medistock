import 'dart:async';
import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

class MedicineMasterPage extends StatefulWidget {
  const MedicineMasterPage({super.key});
  @override
  State<MedicineMasterPage> createState() => _MedicineMasterPageState();
}

class _MedicineMasterPageState extends State<MedicineMasterPage> {
  final _search = TextEditingController();
  Timer? _timer;
  String _mode = 'default';
  bool _loading = false, _isAdmin = false, _importingDataset = false;
  String? _importProgress;
  String? _error;
  List<Map<String, dynamic>> _results = [];
  List<String> _companyNames = [];
  Map<String, dynamic> _cfg = {
    'defaultLabel': 'Default', 'brandLabel': 'Brand',
    'genericLabel': 'Generic', 'indicationLabel': 'Indication',
    'brandEnabled': true, 'genericEnabled': true, 'indicationEnabled': true,
    'hintText': 'ওষুধের English নাম অথবা Generic নাম লিখুন',
    'minCharacters': 1, 'suggestionLimit': 12, 'debounceMilliseconds': 250,
  };

  @override
  void initState() { super.initState(); _loadSettings(); }

  @override
  void dispose() { _timer?.cancel(); _search.dispose(); super.dispose(); }

  Future<void> _loadSettings() async {
    try {
      final db = Supabase.instance.client;
      final user = db.auth.currentUser;
      if (user != null) {
        final p = await db.from('profiles').select('role,is_active').eq('id', user.id).maybeSingle();
        _isAdmin = p != null && p['is_active'] == true &&
          ['admin', 'super_admin'].contains(p['role'].toString().toLowerCase());
      }
      final row = await db.from('app_settings').select('setting_value')
        .eq('setting_key', 'medicine_search').maybeSingle();
      if (row != null && row['setting_value'] is Map) {
        _cfg = {..._cfg, ...Map<String, dynamic>.from(row['setting_value'])};
      }
      try {
        final companies = await db.from('pharma_companies').select('name')
            .eq('is_active', true).order('name').limit(1000);
        _companyNames = List<Map<String, dynamic>>.from(companies)
            .map((row) => row['name'].toString()).toList();
      } catch (_) {}
      _mode = 'default';
      if (mounted) setState(() {});
      if (_isAdmin) _runSearch();
    } catch (_) {}
  }

  void _changed(String value) {
    _timer?.cancel();
    final ms = (_cfg['debounceMilliseconds'] as num?)?.toInt() ?? 250;
    _timer = Timer(Duration(milliseconds: ms.clamp(0, 1500).toInt()), _runSearch);
  }

  Future<void> _runSearch() async {
    final term = _search.text.trim();
    final min = (_cfg['minCharacters'] as num?)?.toInt() ?? 1;
    if (term.isNotEmpty && term.length < min) {
      if (mounted) setState(() { _results = []; _error = null; _loading = false; });
      return;
    }
    if (term.isEmpty && !_isAdmin) {
      if (mounted) setState(() { _results = []; _error = null; _loading = false; });
      return;
    }
    setState(() { _loading = true; _error = null; });
    try {
      dynamic q = Supabase.instance.client.from('medicine_master').select(
        'id,brand_name,generic_name,strength,dosage_form,pack_label,units_per_pack,use_for,description,unit_mrp,pack_mrp,source_name,source_url,registration_number,barcode,therapeutic_system,data_status,verified_at,is_active,pharma_companies(name)');
      if (term.isNotEmpty) {
        if (_mode == 'brand') {
          q = q.ilike('brand_name', '%' + term + '%');
        } else if (_mode == 'generic') {
          q = q.ilike('generic_name', '%' + term + '%');
        } else if (_mode == 'indication') {
          q = q.ilike('use_for', '%' + term + '%');
        } else {
          // Default always searches Product/Brand Name and Generic Name together.
          q = q.or('brand_name.ilike.%' + term + '%,generic_name.ilike.%' + term + '%');
        }
      }
      if (!_isAdmin) q = q.eq('is_active', true);
      final n = term.isEmpty ? 1000 : ((_cfg['suggestionLimit'] as num?)?.toInt() ?? 12).clamp(1, 50).toInt();
      final data = await q.order('brand_name').limit(n);
      if (!mounted) return;
      setState(() {
        _results = List<Map<String, dynamic>>.from(data);
        _error = _results.isEmpty ? 'কোনো মিল পাওয়া যায়নি।' : null;
      });
    } catch (_) {
      if (mounted) setState(() => _error = 'সার্চের তথ্য পাওয়া যায়নি। সংযোগ ও Database permission যাচাই করুন।');
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _save(Map<String, dynamic> value) async {
    try {
      await Supabase.instance.client.from('app_settings').upsert({
        'setting_key': 'medicine_search', 'setting_value': value,
        'updated_at': DateTime.now().toUtc().toIso8601String(),
      }, onConflict: 'setting_key');
      if (!mounted) return;
      setState(() { _cfg = value; if (_disabled(_mode)) _mode = 'default'; });
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('সার্চ সেটিংস সংরক্ষণ হয়েছে।')));
      _runSearch();
    } catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('সেটিংস সংরক্ষণ হয়নি: ' + e.toString())));
    }
  }

  Future<void> _importBdmeddata() async {
    if (_importingDataset) return;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('বিনামূল্যের ওষুধের ডেটাসেট আমদানি'),
        content: const Text('DGDA-র ডিসেম্বর ২০২৫ snapshot থেকে Allopathic, Ayurvedic, Herbal, Homeopathic/Biochemic ও Unani ওষুধের নাম, জেনেরিক, শক্তি, dosage form, কোম্পানি এবং যেখানে আছে MRP আমদানি হবে। উৎস: BDMedData (CC0)।'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('বাতিল')),
          FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('আমদানি শুরু')),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;

    const systems = <String>[
      'allopathic', 'ayurvedic', 'herbal', 'homeopathic_and_biochemic', 'unani',
    ];
    var totalMedicines = 0;
    var totalCompanies = 0;
    setState(() { _importingDataset = true; _importProgress = 'আমদানি শুরু হচ্ছে…'; });
    try {
      for (var i = 0; i < systems.length; i++) {
        final system = systems[i];
        if (mounted) setState(() => _importProgress = 'ডেটা আনা হচ্ছে: ${system.replaceAll('_', ' ')} (${i + 1}/${systems.length})');
        final response = await Supabase.instance.client.functions.invoke(
          'import-bdmeddata',
          body: {'system': system},
        );
        if (response.status < 200 || response.status >= 300) {
          throw Exception(response.data?.toString() ?? 'Import failed: HTTP ${response.status}');
        }
        final data = response.data;
        if (data is Map) {
          totalMedicines += int.tryParse(data['medicines_imported_or_updated'].toString()) ?? 0;
          totalCompanies += int.tryParse(data['companies_added'].toString()) ?? 0;
          if (data['success'] != true) throw Exception(data['error']?.toString() ?? 'Import failed');
        }
      }
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
        content: Text('আমদানি সম্পন্ন: ${totalMedicines}টি ওষুধ, ${totalCompanies}টি নতুন কোম্পানি।'),
        duration: const Duration(seconds: 6),
      ));
      _runSearch();
    } catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('ডেটা আমদানি সম্পূর্ণ হয়নি: ${e.toString()}'), duration: const Duration(seconds: 8)),
      );
    } finally {
      if (mounted) setState(() { _importingDataset = false; _importProgress = null; });
    }
  }

  Future<void> _editMedicine({Map<String, dynamic>? item}) async {
    final controllers = <String, TextEditingController>{
      'brand_name': TextEditingController(text: item?['brand_name']?.toString() ?? ''),
      'company': TextEditingController(text: ((item?['pharma_companies'] is Map) ? (item?['pharma_companies'] as Map)['name'] : '')?.toString() ?? ''),
      'generic_name': TextEditingController(text: item?['generic_name']?.toString() ?? ''),
      'strength': TextEditingController(text: item?['strength']?.toString() ?? ''),
      'dosage_form': TextEditingController(text: item?['dosage_form']?.toString() ?? ''),
      'pack_label': TextEditingController(text: item?['pack_label']?.toString() ?? ''),
      'units_per_pack': TextEditingController(text: item?['units_per_pack']?.toString() ?? ''),
      'use_for': TextEditingController(text: item?['use_for']?.toString() ?? ''),
      'unit_mrp': TextEditingController(text: item?['unit_mrp']?.toString() ?? ''),
      'pack_mrp': TextEditingController(text: item?['pack_mrp']?.toString() ?? ''),
      'description': TextEditingController(text: item?['description']?.toString() ?? ''),
      'source_name': TextEditingController(text: item?['source_name']?.toString() ?? ''),
      'source_url': TextEditingController(text: item?['source_url']?.toString() ?? ''),
      'registration_number': TextEditingController(text: item?['registration_number']?.toString() ?? ''),
      'barcode': TextEditingController(text: item?['barcode']?.toString() ?? ''),
      'therapeutic_system': TextEditingController(text: item?['therapeutic_system']?.toString() ?? 'allopathic'),
    };
    bool verified = item?['data_status'] == 'verified';
    bool saving = false;
    final screenWidth = MediaQuery.sizeOf(context).width;
    final dialogWidth = screenWidth >= 1100
        ? 1080.0
        : (screenWidth * .92).clamp(340.0, 760.0).toDouble();

    await showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (dialogContext) => StatefulBuilder(
        builder: (dialogContext, refresh) => AlertDialog(
          constraints: BoxConstraints(maxWidth: dialogWidth),
          title: Text(item == null ? 'নতুন Item Add' : 'ওষুধের তথ্য সম্পাদনা'),
          content: SizedBox(
            width: dialogWidth,
            child: LayoutBuilder(
              builder: (formContext, constraints) {
                final columns = constraints.maxWidth >= 900
                    ? 3
                    : constraints.maxWidth >= 560
                        ? 2
                        : 1;
                const gap = 12.0;
                final fieldWidth =
                    (constraints.maxWidth - (gap * (columns - 1))) / columns;

                Widget buildField(MapEntry<String, TextEditingController> entry) {
                  final key = entry.key;
                  final label = {
                    'brand_name': 'Item Name / Brand Name *',
                    'generic_name': 'Generic Name *',
                    'strength': 'Strength (MG)',
                    'dosage_form': 'Dosage Form (Tablet / Capsule / Injection)',
                    'company': 'Company Name',
                    'pack_label': 'Pack Size / প্যাকের বিবরণ',
                    'units_per_pack': 'এক প্যাকেটে পিস সংখ্যা',
                    'use_for': 'ব্যবহার / Indication',
                    'unit_mrp': 'প্রতি ইউনিটের MRP',
                    'pack_mrp': 'প্যাকের MRP',
                    'description': 'বিস্তারিত বিবরণ',
                    'source_name': 'তথ্যসূত্রের নাম',
                    'source_url': 'তথ্যসূত্রের URL (https://)',
                    'registration_number': 'DGDA Registration Number',
                    'barcode': 'Barcode',
                    'therapeutic_system': 'Therapeutic System',
                  }[key]!;
                  final numeric = ['unit_mrp', 'pack_mrp', 'units_per_pack'].contains(key);
                  final maxLines = key == 'description' ? 3 : 1;

                  Widget field;
                  if (key == 'company') {
                    field = Autocomplete<String>(
                      initialValue: TextEditingValue(text: entry.value.text),
                      optionsBuilder: (value) {
                        final term = value.text.trim().toLowerCase();
                        if (term.isEmpty) return const Iterable<String>.empty();
                        return _companyNames.where(
                          (name) => name.toLowerCase().startsWith(term),
                        ).take(12);
                      },
                      onSelected: (value) {
                        entry.value.text = value;
                        refresh(() {});
                      },
                      fieldViewBuilder: (context, textController, focusNode, onSubmitted) {
                        if (textController.text.isEmpty && entry.value.text.isNotEmpty) {
                          textController.text = entry.value.text;
                        }
                        return TextField(
                          controller: textController,
                          focusNode: focusNode,
                          onChanged: (value) => entry.value.text = value,
                          onSubmitted: (_) => onSubmitted(),
                          decoration: InputDecoration(
                            labelText: label,
                            border: const OutlineInputBorder(),
                            isDense: true,
                            suffixIcon: const Icon(Icons.search, size: 18),
                          ),
                        );
                      },
                    );
                  } else {
                    field = TextField(
                      controller: entry.value,
                      keyboardType: numeric
                          ? const TextInputType.numberWithOptions(decimal: true)
                          : TextInputType.text,
                      maxLines: maxLines,
                      decoration: InputDecoration(
                        labelText: label,
                        border: const OutlineInputBorder(),
                        isDense: true,
                      ),
                    );
                  }

                  final fullWidth = key == 'description' || key == 'source_url';
                  return SizedBox(
                    width: fullWidth ? constraints.maxWidth : fieldWidth,
                    child: field,
                  );
                }

                return SingleChildScrollView(
                  child: Wrap(
                    spacing: gap,
                    runSpacing: gap,
                    children: [
                      for (final entry in controllers.entries) buildField(entry),
                      SizedBox(
                        width: constraints.maxWidth,
                        child: SwitchListTile(
                          contentPadding: EdgeInsets.zero,
                          value: verified,
                          onChanged: (value) => refresh(() => verified = value),
                          title: const Text('তথ্য যাচাই সম্পন্ন — Public Website-এ প্রকাশযোগ্য'),
                          subtitle: const Text('চালু করলে তথ্যসূত্রের নাম ও HTTPS URL দিতে হবে।'),
                        ),
                      ),
                      SizedBox(
                        width: constraints.maxWidth,
                        child: const Text(
                          'নতুন Item সংরক্ষণের পর Website প্রকাশনা ঘরে যাবে। Admin যাচাই করে প্রকাশ না করা পর্যন্ত Public Website-এ দেখা যাবে না।',
                          style: TextStyle(fontSize: 12, color: Color(0xFFB7791F)),
                        ),
                      ),
                    ],
                  ),
                );
              },
            ),
          ),
          actions: [
            TextButton(
              onPressed: saving ? null : () => Navigator.pop(dialogContext),
              child: const Text('বাতিল'),
            ),
            FilledButton(
              onPressed: saving ? null : () async {
                final brand = controllers['brand_name']!.text.trim();
                final sourceName = controllers['source_name']!.text.trim();
                final sourceUrl = controllers['source_url']!.text.trim();
                final companyName = controllers['company']!.text.trim();
                final genericName = controllers['generic_name']!.text.trim();
                if (brand.isEmpty) {
                  ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Brand Name লিখুন।')));
                  return;
                }
                if (genericName.isEmpty) {
                  ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Generic Name অবশ্যই লিখুন।')));
                  return;
                }
                if (verified && (sourceName.isEmpty || !sourceUrl.startsWith('https://'))) {
                  ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Public-এ প্রকাশের আগে তথ্যসূত্রের নাম ও HTTPS URL দিন।')));
                  return;
                }
                final unitsPerPackText = controllers['units_per_pack']!.text.trim();
                final unitsPerPack = unitsPerPackText.isEmpty
                    ? null
                    : num.tryParse(unitsPerPackText);
                if (unitsPerPackText.isNotEmpty &&
                    (unitsPerPack == null || unitsPerPack <= 0)) {
                  ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('এক প্যাকেটে পিস সংখ্যা সঠিকভাবে লিখুন।')));
                  return;
                }
                refresh(() => saving = true);
                try {
                  final db = Supabase.instance.client;
                  final now = DateTime.now().toUtc().toIso8601String();
                  String? companyId;
                  if (companyName.isNotEmpty) {
                    if (!_companyNames.any((name) => name.toLowerCase() == companyName.toLowerCase())) {
                      throw Exception('তালিকা থেকে বিদ্যমান Company নির্বাচন করুন। নতুন Company তৈরি করতে Company Management ব্যবহার করুন।');
                    }
                    final existing = await db.from('pharma_companies')
                        .select('id').ilike('name', companyName).eq('is_active', true).maybeSingle();
                    if (existing == null) {
                      throw Exception('নির্বাচিত Company আর সক্রিয় নেই। আবার নির্বাচন করুন।');
                    }
                    companyId = existing['id'].toString();
                  }

                  // Prevent duplicate catalogue entries by manufacturer + brand + strength + dosage form.
                  dynamic duplicateQuery = db.from('medicine_master')
                      .select('id,strength,dosage_form')
                      .ilike('brand_name', brand);
                  duplicateQuery = companyId == null
                      ? duplicateQuery.isFilter('company_id', null)
                      : duplicateQuery.eq('company_id', companyId);
                  final possibleDuplicates = await duplicateQuery;
                  String normalize(String value) =>
                      value.toLowerCase().replaceAll(RegExp(r'[^a-z0-9]'), '');
                  final normalizedStrength = normalize(controllers['strength']!.text.trim());
                  final normalizedForm = normalize(controllers['dosage_form']!.text.trim());
                  final duplicate = List<Map<String, dynamic>>.from(possibleDuplicates).any((row) {
                    if (item != null && row['id'].toString() == item['id'].toString()) return false;
                    return normalize(row['strength']?.toString() ?? '') == normalizedStrength &&
                        normalize(row['dosage_form']?.toString() ?? '') == normalizedForm;
                  });
                  if (duplicate) {
                    throw Exception('এই Company-তে একই Brand, Strength ও Dosage Form-এর Item আগে থেকেই আছে।');
                  }

                  final payload = <String, dynamic>{
                    'company_id': companyId,
                    'brand_name': brand,
                    'generic_name': genericName,
                    'strength': controllers['strength']!.text.trim().isEmpty ? null : controllers['strength']!.text.trim(),
                    'dosage_form': controllers['dosage_form']!.text.trim().isEmpty ? null : controllers['dosage_form']!.text.trim(),
                    'pack_label': controllers['pack_label']!.text.trim().isEmpty ? null : controllers['pack_label']!.text.trim(),
                    'units_per_pack': unitsPerPack,
                    'use_for': controllers['use_for']!.text.trim().isEmpty ? null : controllers['use_for']!.text.trim(),
                    'description': controllers['description']!.text.trim().isEmpty ? null : controllers['description']!.text.trim().replaceAll(RegExp(r'জেনেরিক নাম\s*:-'), 'Generic Name :-'),
                    'unit_mrp': num.tryParse(controllers['unit_mrp']!.text.trim()),
                    'pack_mrp': num.tryParse(controllers['pack_mrp']!.text.trim()),
                    'source_name': sourceName.isEmpty ? null : sourceName,
                    'source_url': sourceUrl.isEmpty ? null : sourceUrl,
                    'registration_number': controllers['registration_number']!.text.trim().isEmpty ? null : controllers['registration_number']!.text.trim(),
                    'barcode': controllers['barcode']!.text.trim().isEmpty ? null : controllers['barcode']!.text.trim(),
                    'therapeutic_system': controllers['therapeutic_system']!.text.trim().isEmpty ? 'allopathic' : controllers['therapeutic_system']!.text.trim(),
                    'data_status': verified ? 'verified' : 'pending',
                    'verified_at': verified ? (item?['verified_at'] ?? now) : null,
                    'is_active': item == null ? true : item['is_active'] == true,
                    'updated_at': now,
                  };
                  if (item == null) {
                    await db.from('medicine_master').insert(payload);
                  } else {
                    await db.from('medicine_master').update(payload).eq('id', item['id']);
                  }
                  if (!mounted) return;
                  Navigator.pop(dialogContext);
                  ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(item == null ? 'নতুন Item Website প্রকাশনার অপেক্ষায় সংরক্ষণ হয়েছে।' : 'ওষুধের তথ্য সংরক্ষণ হয়েছে।')));
                  _runSearch();
                } catch (e) {
                  refresh(() => saving = false);
                  ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('সংরক্ষণ ব্যর্থ: ' + e.toString().replaceFirst('Exception: ', ''))));
                }
              },
              child: saving
                  ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2))
                  : const Text('সংরক্ষণ'),
            ),
          ],
        ),
      ),
    );
    for (final controller in controllers.values) {
      controller.dispose();
    }
  }


  Future<void> _manageCompanyProfile(Map<String, dynamic> company) async {
    if (!_isAdmin) return;
    final db = Supabase.instance.client;
    Map<String, dynamic>? profile;
    try {
      profile = await db.from('pharma_company_profiles')
          .select()
          .eq('company_id', company['id'])
          .maybeSingle();
    } catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('কোম্পানির প্রোফাইল লোড হয়নি: ${e.toString()}')));
      return;
    }
    final fields = <String, TextEditingController>{
      'overview': TextEditingController(text: profile?['overview']?.toString() ?? ''),
      'founded_year': TextEditingController(text: profile?['founded_year']?.toString() ?? ''),
      'headquarters': TextEditingController(text: profile?['headquarters']?.toString() ?? ''),
      'website': TextEditingController(text: profile?['website']?.toString() ?? ''),
      'contact_info': TextEditingController(text: profile?['contact_info']?.toString() ?? ''),
      'product_categories': TextEditingController(text: (profile?['product_categories'] is List
          ? (profile!['product_categories'] as List).join('\n') : '')),
      'product_counts': TextEditingController(text: profile?['product_counts']?.toString() ?? ''),
      'catalog_url': TextEditingController(text: profile?['catalog_url']?.toString() ?? ''),
      'source_name': TextEditingController(text: profile?['source_name']?.toString() ?? ''),
      'source_url': TextEditingController(text: profile?['source_url']?.toString() ?? ''),
    };
    bool published = profile?['is_published'] == true;
    bool saving = false;
    await showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (dialogContext) => StatefulBuilder(
        builder: (dialogContext, refresh) => AlertDialog(
          title: Text('${company['name']} — কোম্পানির তথ্য'),
          content: SizedBox(
            width: 560,
            child: SingleChildScrollView(child: Column(mainAxisSize: MainAxisSize.min, children: [
              for (final entry in fields.entries)
                Padding(
                  padding: const EdgeInsets.only(bottom: 10),
                  child: TextField(
                    controller: entry.value,
                    maxLines: ['overview', 'contact_info', 'product_categories', 'product_counts'].contains(entry.key) ? 3 : 1,
                    keyboardType: entry.key == 'founded_year' ? TextInputType.number : TextInputType.text,
                    decoration: InputDecoration(
                      labelText: {
                        'overview': 'কোম্পানির পরিচিতি',
                        'founded_year': 'প্রতিষ্ঠার বছর',
                        'headquarters': 'প্রধান কার্যালয়',
                        'website': 'অফিসিয়াল ওয়েবসাইট',
                        'contact_info': 'যোগাযোগের তথ্য',
                        'product_categories': 'পণ্যের বিভাগ (প্রতি লাইনে একটি)',
                        'product_counts': 'বিভাগভিত্তিক পণ্যের সংখ্যা (প্রতি লাইনে লিখুন)',
                        'catalog_url': 'পণ্য ক্যাটালগ PDF / URL',
                        'source_name': 'তথ্যের উৎসের নাম',
                        'source_url': 'তথ্যের উৎসের URL',
                      }[entry.key],
                      border: const OutlineInputBorder(),
                    ),
                  ),
                ),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                value: published,
                onChanged: (value) => refresh(() => published = value),
                title: const Text('Visitor-দের জন্য প্রকাশ করুন'),
                subtitle: const Text('প্রকাশিত না করলে Visitor এই তথ্য দেখতে পাবে না।'),
              ),
            ])),
          ),
          actions: [
            TextButton(onPressed: saving ? null : () => Navigator.pop(dialogContext), child: const Text('বাতিল')),
            FilledButton(
              onPressed: saving ? null : () async {
                final yearText = fields['founded_year']!.text.trim();
                final sourceUrl = fields['source_url']!.text.trim();
                if (published && (fields['source_name']!.text.trim().isEmpty || !sourceUrl.startsWith('https://'))) {
                  ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('প্রকাশের আগে তথ্যের উৎসের নাম ও HTTPS URL দিতে হবে।')));
                  return;
                }
                refresh(() => saving = true);
                try {
                  await db.from('pharma_company_profiles').upsert({
                    'company_id': company['id'],
                    'overview': fields['overview']!.text.trim().isEmpty ? null : fields['overview']!.text.trim(),
                    'founded_year': int.tryParse(yearText),
                    'headquarters': fields['headquarters']!.text.trim().isEmpty ? null : fields['headquarters']!.text.trim(),
                    'website': fields['website']!.text.trim().isEmpty ? null : fields['website']!.text.trim(),
                    'contact_info': fields['contact_info']!.text.trim().isEmpty ? null : fields['contact_info']!.text.trim(),
                    'product_categories': fields['product_categories']!.text.split('\n').map((v) => v.trim()).where((v) => v.isNotEmpty).toList(),
                    'product_counts': fields['product_counts']!.text.trim().isEmpty ? null : fields['product_counts']!.text.trim(),
                    'catalog_url': fields['catalog_url']!.text.trim().isEmpty ? null : fields['catalog_url']!.text.trim(),
                    'source_name': fields['source_name']!.text.trim().isEmpty ? null : fields['source_name']!.text.trim(),
                    'source_url': sourceUrl.isEmpty ? null : sourceUrl,
                    'is_published': published,
                    'updated_at': DateTime.now().toUtc().toIso8601String(),
                  }, onConflict: 'company_id');
                  if (dialogContext.mounted) Navigator.pop(dialogContext);
                  if (mounted) ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(content: Text('কোম্পানির প্রোফাইল সংরক্ষণ হয়েছে।')));
                } catch (e) {
                  refresh(() => saving = false);
                  if (mounted) ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(content: Text('সংরক্ষণ হয়নি: ${e.toString()}')));
                }
              },
              child: saving ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2)) : const Text('সংরক্ষণ'),
            ),
          ],
        ),
      ),
    );
    for (final controller in fields.values) { controller.dispose(); }
  }

  Future<void> _manageCompanies() async {
    if (!_isAdmin) return;
    Future<List<Map<String, dynamic>>> loadRows() async {
      final rows = await Supabase.instance.client.from('pharma_companies')
          .select('id,name,display_order,is_active')
          .order('display_order').order('name');
      return List<Map<String, dynamic>>.from(rows);
    }

    Future<void> editCompany(Map<String, dynamic>? company, StateSetter refresh,
        List<Map<String, dynamic>> rows) async {
      final controller = TextEditingController(text: company?['name']?.toString() ?? '');
      final formKey = GlobalKey<FormState>();
      await showDialog<void>(context: context, builder: (ctx) => AlertDialog(
        title: Text(company == null ? 'কোম্পানি যোগ করুন' : 'কোম্পানির নাম সম্পাদনা'),
        content: Form(key: formKey, child: TextFormField(
          controller: controller, autofocus: true, maxLength: 160,
          decoration: const InputDecoration(labelText: 'কোম্পানির নাম', border: OutlineInputBorder()),
          validator: (v) => (v == null || v.trim().isEmpty) ? 'কোম্পানির নাম লিখুন' : null,
        )),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('বাতিল')),
          FilledButton(onPressed: () async {
            if (!formKey.currentState!.validate()) return;
            final name = controller.text.trim();
            try {
              final db = Supabase.instance.client;
              if (company == null) {
                await db.from('pharma_companies').insert({
                  'name': name, 'display_order': rows.length + 1,
                  'is_active': true, 'source_name': 'Admin added',
                });
              } else {
                await db.from('pharma_companies').update({
                  'name': name, 'updated_at': DateTime.now().toUtc().toIso8601String(),
                }).eq('id', company['id']);
              }
              if (ctx.mounted) Navigator.pop(ctx);
              rows
                ..clear()
                ..addAll(await loadRows());
              refresh(() {});
              if (mounted) ScaffoldMessenger.of(context).showSnackBar(
                const SnackBar(content: Text('কোম্পানির তথ্য সংরক্ষণ হয়েছে।')));
            } catch (e) {
              if (mounted) ScaffoldMessenger.of(context).showSnackBar(
                SnackBar(content: Text('সংরক্ষণ হয়নি: ${e.toString()}')));
            }
          }, child: const Text('সংরক্ষণ')),
        ],
      ));
      controller.dispose();
    }

    try {
      final rows = await loadRows();
      if (!mounted) return;
      await showDialog<void>(context: context, builder: (dialogContext) =>
        StatefulBuilder(builder: (dialogContext, refresh) => AlertDialog(
          title: const Text('ফার্মাসিউটিক্যাল কোম্পানি ব্যবস্থাপনা'),
          content: SizedBox(width: 560, height: 520, child: Column(children: [
            const Text('টেনে ধরে কোম্পানির ক্রম সাজাও। এই ক্রম Web-এও দেখা যাবে।',
              style: TextStyle(fontSize: 12, color: Color(0xFF627D98))),
            const SizedBox(height: 10),
            Expanded(child: rows.isEmpty
              ? const Center(child: Text('কোনো কোম্পানি নেই।'))
              : ReorderableListView.builder(
                itemCount: rows.length,
                onReorder: (oldIndex, newIndex) async {
                  if (newIndex > oldIndex) newIndex--;
                  final moved = rows.removeAt(oldIndex);
                  rows.insert(newIndex, moved);
                  refresh(() {});
                  try {
                    final db = Supabase.instance.client;
                    for (var i = 0; i < rows.length; i++) {
                      await db.from('pharma_companies').update({
                        'display_order': i + 1,
                        'updated_at': DateTime.now().toUtc().toIso8601String(),
                      }).eq('id', rows[i]['id']);
                    }
                    if (mounted) ScaffoldMessenger.of(context).showSnackBar(
                      const SnackBar(content: Text('Web প্রদর্শনের ক্রম সংরক্ষণ হয়েছে।')));
                  } catch (e) {
                    if (mounted) ScaffoldMessenger.of(context).showSnackBar(
                      SnackBar(content: Text('ক্রম সংরক্ষণ হয়নি: ${e.toString()}')));
                    final restored = await loadRows();
                    rows..clear()..addAll(restored);
                    refresh(() {});
                  }
                },
                itemBuilder: (ctx, i) {
                  final item = rows[i];
                  return ListTile(
                    key: ValueKey(item['id']),
                    leading: CircleAvatar(radius: 15, child: Text('${i + 1}', style: const TextStyle(fontSize: 11))),
                    title: Text(item['name'].toString(), maxLines: 2, overflow: TextOverflow.ellipsis,
                      style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600)),
                    subtitle: Text(item['is_active'] == true ? 'Web-এ সক্রিয়' : 'Web-এ লুকানো',
                      style: const TextStyle(fontSize: 10)),
                    trailing: Row(mainAxisSize: MainAxisSize.min, children: [
                      if (item['is_active'] == true) IconButton(
                        tooltip: 'কোম্পানির বিস্তারিত তথ্য',
                        onPressed: () => _manageCompanyProfile(item),
                        icon: const Icon(Icons.article_outlined, size: 19),
                      ),
                      Switch(
                        value: item['is_active'] == true,
                        onChanged: (value) async {
                          final previous = item['is_active'] == true;
                          item['is_active'] = value;
                          refresh(() {});
                          try {
                            await Supabase.instance.client
                                .from('pharma_companies')
                                .update({
                                  'is_active': value,
                                  'updated_at': DateTime.now().toUtc().toIso8601String(),
                                }).eq('id', item['id']);
                            if (mounted) ScaffoldMessenger.of(context).showSnackBar(
                              SnackBar(content: Text(value
                                ? 'এই কোম্পানি এখন Web-এ দেখা যাবে।'
                                : 'এই কোম্পানি Web থেকে লুকানো হয়েছে।')));
                          } catch (e) {
                            item['is_active'] = previous;
                            refresh(() {});
                            if (mounted) ScaffoldMessenger.of(context).showSnackBar(
                              SnackBar(content: Text('পরিবর্তন সংরক্ষণ হয়নি: ${e.toString()}')));
                          }
                        },
                      ),
                      IconButton(tooltip: 'নাম সম্পাদনা', onPressed: () => editCompany(item, refresh, rows),
                        icon: const Icon(Icons.edit_outlined, size: 19)),
                      const Icon(Icons.drag_handle_rounded, color: Colors.blueGrey),
                    ]),
                  );
                },
              )),
          ])),
          actions: [
            TextButton.icon(onPressed: () => editCompany(null, refresh, rows),
              icon: const Icon(Icons.add), label: const Text('কোম্পানি যোগ')),
            FilledButton(onPressed: () => Navigator.pop(dialogContext), child: const Text('বন্ধ করুন')),
          ],
        )));
    } catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('কোম্পানির তালিকা লোড হয়নি: ${e.toString()}')));
    }
  }

  bool _disabled(String m) {
    if (m == 'brand') return _cfg['brandEnabled'] != true;
    if (m == 'generic') return _cfg['genericEnabled'] != true;
    if (m == 'indication') return _cfg['indicationEnabled'] != true;
    return false;
  }

  Future<void> _editSettings() async {
    final v = Map<String, dynamic>.from(_cfg);
    final fields = <String, TextEditingController>{
      'defaultLabel': TextEditingController(text: v['defaultLabel'].toString()),
      'brandLabel': TextEditingController(text: v['brandLabel'].toString()),
      'genericLabel': TextEditingController(text: v['genericLabel'].toString()),
      'indicationLabel': TextEditingController(text: v['indicationLabel'].toString()),
      'hintText': TextEditingController(text: v['hintText'].toString()),
      'minCharacters': TextEditingController(text: v['minCharacters'].toString()),
      'suggestionLimit': TextEditingController(text: v['suggestionLimit'].toString()),
    };
    await showDialog<void>(context: context, builder: (ctx) => StatefulBuilder(
      builder: (ctx, refresh) => AlertDialog(
        title: const Text('সার্চ সেটিংস সম্পাদনা'),
        content: SizedBox(width: 420, child: SingleChildScrollView(child: Column(mainAxisSize: MainAxisSize.min, children: [
          SwitchListTile(contentPadding: EdgeInsets.zero, title: const Text('Brand Filter দেখান'), value: v['brandEnabled'] == true, onChanged: (x) => refresh(() => v['brandEnabled'] = x)),
          SwitchListTile(contentPadding: EdgeInsets.zero, title: const Text('Generic Filter দেখান'), value: v['genericEnabled'] == true, onChanged: (x) => refresh(() => v['genericEnabled'] = x)),
          SwitchListTile(contentPadding: EdgeInsets.zero, title: const Text('Indication Filter দেখান'), value: v['indicationEnabled'] == true, onChanged: (x) => refresh(() => v['indicationEnabled'] = x)),
          for (final entry in fields.entries)
            TextField(controller: entry.value, decoration: InputDecoration(labelText: entry.key)),
          const SizedBox(height: 8),
          const Text('Default মোডে Product Name + Generic Name একসঙ্গে সার্চ হবে।', style: TextStyle(fontSize: 12)),
        ]))),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('বাতিল')),
          FilledButton(onPressed: () {
            for (final key in ['defaultLabel','brandLabel','genericLabel','indicationLabel','hintText']) {
              v[key] = fields[key]!.text.trim();
            }
            v['minCharacters'] = (int.tryParse(fields['minCharacters']!.text) ?? 1).clamp(1, 5);
            v['suggestionLimit'] = (int.tryParse(fields['suggestionLimit']!.text) ?? 12).clamp(1, 50);
            Navigator.pop(ctx); _save(v);
          }, child: const Text('সংরক্ষণ')),
        ],
      ),
    ));
    for (final c in fields.values) { c.dispose(); }
  }

  Widget _filters() {
    final items = <DropdownMenuItem<String>>[
      DropdownMenuItem(value: 'default', child: Text(_cfg['defaultLabel'].toString())),
      if (_cfg['brandEnabled'] == true) DropdownMenuItem(value: 'brand', child: Text(_cfg['brandLabel'].toString())),
      if (_cfg['genericEnabled'] == true) DropdownMenuItem(value: 'generic', child: Text(_cfg['genericLabel'].toString())),
      if (_cfg['indicationEnabled'] == true) DropdownMenuItem(value: 'indication', child: Text(_cfg['indicationLabel'].toString())),
    ];
    return DropdownButtonHideUnderline(child: DropdownButton<String>(
      value: items.any((e) => e.value == _mode) ? _mode : 'default',
      items: items, onChanged: (v) { if (v != null) { setState(() => _mode = v); _changed(_search.text); } },
      style: const TextStyle(fontSize: 12, color: Color(0xFF243B53), fontWeight: FontWeight.w600),
    ));
  }

  Future<void> _setMedicineActive(Map<String, dynamic> item, bool active) async {
    if (!_isAdmin) return;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(active ? 'ওষুধ পুনরায় সক্রিয় করবেন?' : 'ওষুধ Delete করবেন?'),
        content: Text(active
            ? 'এই ওষুধটি আবার All Medicines তালিকায় সক্রিয় হবে।'
            : 'ওষুধটি সক্রিয় তালিকা ও Public Website থেকে সরানো হবে। মূল ইনভয়েস, ক্রয়মূল্য, স্টক ও পুরোনো রেকর্ড অক্ষত থাকবে।'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('বাতিল')),
          FilledButton(
            style: active ? null : FilledButton.styleFrom(backgroundColor: const Color(0xFFB42318)),
            onPressed: () => Navigator.pop(ctx, true),
            child: Text(active ? 'সক্রিয় করুন' : 'Delete'),
          ),
        ],
      ),
    );
    if (confirmed != true) return;
    try {
      await Supabase.instance.client.from('medicine_master').update({
        'is_active': active,
        'updated_at': DateTime.now().toUtc().toIso8601String(),
      }).eq('id', item['id']);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
        content: Text(active ? 'ওষুধটি পুনরায় সক্রিয় হয়েছে।' : 'ওষুধটি তালিকা থেকে সরানো হয়েছে।'),
      ));
      await _runSearch();
    } catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('পরিবর্তন করা যায়নি: ${e.toString()}')),
      );
    }
  }

  Widget _detail(String label, dynamic value) {
    if (value == null || value.toString().trim().isEmpty) return const SizedBox.shrink();
    return Padding(padding: const EdgeInsets.only(top: 4),
      child: Text(label + ': ' + value.toString(), style: const TextStyle(fontSize: 12, color: Color(0xFF627D98))));
  }

  Widget _card(Map<String, dynamic> item) {
    final company = item['pharma_companies'];
    final companyName = company is Map ? company['name'] : null;
    return Card(margin: const EdgeInsets.only(bottom: 9), elevation: 0, color: Colors.white,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(13), side: const BorderSide(color: Color(0xFFE3EAF0))),
      child: Padding(padding: const EdgeInsets.all(14), child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          Expanded(child: Text((item['brand_name'] ?? 'Unknown').toString(), style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w800, color: Color(0xFF102A43)))),
          if (_isAdmin && item['is_active'] != true)
            const Padding(padding: EdgeInsets.only(right: 6), child: Chip(label: Text('নিষ্ক্রিয়', style: TextStyle(fontSize: 10)), visualDensity: VisualDensity.compact)),
          if (_isAdmin) IconButton(tooltip: 'সম্পাদনা', onPressed: () => _editMedicine(item: item), icon: const Icon(Icons.edit_outlined, size: 18)),
          if (_isAdmin) IconButton(
            tooltip: item['is_active'] == true ? 'Delete' : 'পুনরায় সক্রিয় করুন',
            onPressed: () => _setMedicineActive(item, item['is_active'] != true),
            icon: Icon(item['is_active'] == true ? Icons.delete_outline_rounded : Icons.restore_rounded,
              size: 19, color: item['is_active'] == true ? const Color(0xFFB42318) : const Color(0xFF087F8C)),
          ),
        ]),
        _detail('Generic', item['generic_name']),
        _detail('কোম্পানি', companyName),
        _detail('Strength', item['strength']),
        _detail('Dosage form', item['dosage_form']),
        _detail('Pack Size', item['pack_label']),
        _detail('Pieces per pack', item['units_per_pack']),
        _detail('Indication', item['use_for']),
        const SizedBox(height: 7),
        Wrap(spacing: 16, children: [
          Text('প্রতি পিস: ' + (item['unit_mrp'] == null ? 'তথ্য নেই' : '৳ ' + item['unit_mrp'].toString()), style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 12)),
          Text('প্যাক: ' + (item['pack_mrp'] == null ? 'তথ্য নেই' : '৳ ' + item['pack_mrp'].toString()), style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 12)),
        ]),
      ])));
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFF3F6F8),
      appBar: AppBar(title: const Text('Medicine Management • All Medicines'), backgroundColor: const Color(0xFF102A43), foregroundColor: Colors.white,
        actions: [
          if (_isAdmin) IconButton(tooltip: 'কোম্পানি ব্যবস্থাপনা', onPressed: _manageCompanies, icon: const Icon(Icons.business_outlined)),
          if (_isAdmin) IconButton(tooltip: 'DGDA-র ফ্রি ডেটা আমদানি', onPressed: _importingDataset ? null : _importBdmeddata, icon: const Icon(Icons.cloud_download_outlined)),
          if (_isAdmin) IconButton(tooltip: 'ওষুধ যোগ করুন', onPressed: () => _editMedicine(), icon: const Icon(Icons.add_circle_outline_rounded)),
          if (_isAdmin) IconButton(tooltip: 'সার্চ সেটিংস', onPressed: _editSettings, icon: const Icon(Icons.tune_rounded)),
        ]),
      body: ListView(padding: const EdgeInsets.all(16), children: [
        if (_importingDataset) Card(color: const Color(0xFFE8F5F4), child: Padding(padding: const EdgeInsets.all(12), child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(_importProgress ?? 'ডেটা আমদানি হচ্ছে…', style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700)),
          const SizedBox(height: 8), const LinearProgressIndicator(),
        ]))),
        const Text('ডেটা উৎস: BDMedData — DGDA snapshot (ডিসেম্বর ২০২৫), CC0 লাইসেন্স। অনুপস্থিত তথ্য ফাঁকা রাখা হয়; MRP কেবল উৎসে থাকলে যোগ হয়।', style: TextStyle(fontSize: 10, color: Color(0xFF627D98))),
        const SizedBox(height: 10),
        Row(children: [
          Expanded(child: TextField(controller: _search, onChanged: _changed, textInputAction: TextInputAction.search,
            onSubmitted: (_) { _timer?.cancel(); _runSearch(); },
            decoration: InputDecoration(hintText: _cfg['hintText'].toString(), prefixIcon: const Icon(Icons.search_rounded),
              suffixIcon: _search.text.isEmpty ? null : IconButton(onPressed: () { _timer?.cancel(); _search.clear(); setState(() { _results = []; _error = null; }); }, icon: const Icon(Icons.close_rounded)),
              filled: true, fillColor: Colors.white, contentPadding: const EdgeInsets.symmetric(vertical: 15),
              border: OutlineInputBorder(borderRadius: BorderRadius.circular(13), borderSide: const BorderSide(color: Color(0xFFD9E2EC))),
              enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(13), borderSide: const BorderSide(color: Color(0xFFD9E2EC)))))),
          const SizedBox(width: 8),
          Container(padding: const EdgeInsets.symmetric(horizontal: 8), decoration: BoxDecoration(color: Colors.white, border: Border.all(color: const Color(0xFFD9E2EC)), borderRadius: BorderRadius.circular(11)), child: _filters()),
        ]),
        const SizedBox(height: 6),
        const Text('ওষুধের English নাম অথবা Generic নাম লিখলেই সাজেশন দেখাবে।', style: TextStyle(fontSize: 11, color: Color(0xFF829AB1))),
        if (_loading) const Padding(padding: EdgeInsets.all(18), child: Center(child: SizedBox(width: 22, height: 22, child: CircularProgressIndicator(strokeWidth: 2)))),
        if (_error != null) Padding(padding: const EdgeInsets.all(12), child: Text(_error!, textAlign: TextAlign.center, style: const TextStyle(color: Color(0xFF627D98)))),
        if (_results.isNotEmpty) Padding(padding: const EdgeInsets.only(top: 12, bottom: 8), child: Text((_search.text.trim().isEmpty ? 'All Medicines • ' : 'সার্চ ফলাফল • ') + _results.length.toString() + 'টি', style: const TextStyle(fontWeight: FontWeight.w700, color: Color(0xFF334E68)))),
        ..._results.map(_card),
      ]),
    );
  }
}
