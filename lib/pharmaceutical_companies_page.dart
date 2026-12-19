import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

class PharmaceuticalCompaniesPage extends StatefulWidget {
  const PharmaceuticalCompaniesPage({super.key});

  @override
  State<PharmaceuticalCompaniesPage> createState() => _PharmaceuticalCompaniesPageState();
}

class _PharmaceuticalCompaniesPageState extends State<PharmaceuticalCompaniesPage> {
  final TextEditingController _search = TextEditingController();
  late Future<List<Map<String, dynamic>>> _companiesFuture;
  final Set<String> _selectedVisible = {};
  final Set<String> _selectedHidden = {};
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    _companiesFuture = _loadCompanies();
  }

  Future<List<Map<String, dynamic>>> _loadCompanies() async {
    final rows = await Supabase.instance.client
        .from('pharma_companies')
        .select('id,name,display_order,is_active,is_public')
        .order('display_order', ascending: true).order('name', ascending: true);
    return List<Map<String, dynamic>>.from(rows);
  }

  void _reload() {
    setState(() {
      _selectedVisible.clear();
      _selectedHidden.clear();
      _companiesFuture = _loadCompanies();
    });
  }

  void _toggleSelection(Set<String> selected, String id, bool value) {
    setState(() {
      if (value) {
        selected.add(id);
      } else {
        selected.remove(id);
      }
    });
  }

  void _selectAll(Set<String> selected, List<Map<String, dynamic>> companies, bool value) {
    setState(() {
      if (value) {
        selected.addAll(companies.map((company) => company['id'].toString()));
      } else {
        selected.removeAll(companies.map((company) => company['id'].toString()));
      }
    });
  }

  Future<void> _setVisibility(Set<String> selected, bool visible) async {
    if (_saving || selected.isEmpty) return;
    final ids = selected.toList(growable: false);
    setState(() => _saving = true);
    try {
      // Send small batches so selecting all 225 companies works reliably.
      const batchSize = 30;
      for (var start = 0; start < ids.length; start += batchSize) {
        final end = (start + batchSize < ids.length) ? start + batchSize : ids.length;
        await Supabase.instance.client
            .from('pharma_companies')
            .update({'is_public': visible})
            .inFilter('id', ids.sublist(start, end));
      }
      if (!mounted) return;
      setState(() {
        selected.clear();
        _companiesFuture = _loadCompanies();
      });
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(visible
          ? '${ids.length}টি প্রতিষ্ঠান ওয়েবসাইটে দেখানোর জন্য নির্ধারণ করা হয়েছে।'
          : '${ids.length}টি প্রতিষ্ঠান ওয়েবসাইট থেকে লুকানো হয়েছে।')),
      );
    } catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('পরিবর্তন সংরক্ষণ করা যায়নি: $error')),
      );
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Widget _companySection({
    required String title,
    required String subtitle,
    required List<Map<String, dynamic>> companies,
    required Set<String> selected,
    required bool visible,
  }) {
    final ids = companies.map((company) => company['id'].toString()).toSet();
    final selectedCount = ids.intersection(selected).length;
    final allSelected = companies.isNotEmpty && selectedCount == companies.length;
    final someSelected = selectedCount > 0 && !allSelected;
    final accent = visible ? const Color(0xFF087F8C) : const Color(0xFFB45309);

    return Expanded(
      child: Container(
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(15),
          border: Border.all(color: const Color(0xFFDCE5EC)),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(14, 13, 14, 10),
              child: Row(children: [
                Icon(visible ? Icons.visibility_rounded : Icons.visibility_off_rounded,
                  color: accent, size: 19),
                const SizedBox(width: 8),
                Expanded(child: Text(title,
                  style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w900,
                    color: Color(0xFF243B53)))),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
                  decoration: BoxDecoration(color: accent.withValues(alpha: .10),
                    borderRadius: BorderRadius.circular(20)),
                  child: Text('${companies.length}',
                    style: TextStyle(color: accent, fontWeight: FontWeight.w800, fontSize: 12)),
                ),
              ]),
            ),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 10),
              child: Text(subtitle,
                style: const TextStyle(color: Color(0xFF627D98), fontSize: 11)),
            ),
            CheckboxListTile(
              dense: true,
              contentPadding: const EdgeInsets.symmetric(horizontal: 8),
              controlAffinity: ListTileControlAffinity.leading,
              value: allSelected ? true : someSelected ? null : false,
              tristate: true,
              onChanged: _saving ? null : (value) => _selectAll(selected, companies, value == true),
              title: const Text('Select All',
                style: TextStyle(fontSize: 12, fontWeight: FontWeight.w800)),
              subtitle: Text('নির্বাচিত: $selectedCount',
                style: const TextStyle(fontSize: 10, color: Color(0xFF829AB1))),
            ),
            const Divider(height: 1),
            Expanded(
              child: companies.isEmpty
                ? const Center(child: Text('কোনো প্রতিষ্ঠান নেই।',
                    style: TextStyle(color: Color(0xFF829AB1), fontSize: 12)))
                : ListView.separated(
                    itemCount: companies.length,
                    separatorBuilder: (_, __) => const Divider(height: 1, indent: 12, endIndent: 12),
                    itemBuilder: (context, index) {
                      final company = companies[index];
                      final id = company['id'].toString();
                      return CheckboxListTile(
                        dense: true,
                        contentPadding: const EdgeInsets.symmetric(horizontal: 8),
                        controlAffinity: ListTileControlAffinity.leading,
                        value: selected.contains(id),
                        onChanged: _saving ? null : (value) =>
                          _toggleSelection(selected, id, value == true),
                        title: Text(company['name']?.toString() ?? '',
                          maxLines: 2, overflow: TextOverflow.ellipsis,
                          style: const TextStyle(fontSize: 12, color: Color(0xFF243B53),
                            fontWeight: FontWeight.w600)),
                      );
                    },
                  ),
            ),
            Padding(
              padding: const EdgeInsets.all(10),
              child: FilledButton.icon(
                onPressed: _saving || selectedCount == 0
                  ? null
                  : () => _setVisibility(selected, visible ? false : true),
                icon: Icon(visible ? Icons.visibility_off_rounded : Icons.visibility_rounded, size: 17),
                label: Text(visible ? 'নির্বাচিতগুলো লুকান' : 'নির্বাচিতগুলো দেখান'),
                style: FilledButton.styleFrom(
                  backgroundColor: accent,
                  padding: const EdgeInsets.symmetric(vertical: 12),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return DefaultTabController(
      length: 2,
      child: Scaffold(
      backgroundColor: const Color(0xFFF3F6F8),
      appBar: AppBar(
        title: const Text('ফার্মাসিটিক্যাল কোম্পানি'),
        backgroundColor: const Color(0xFF102A43),
        foregroundColor: Colors.white,
        actions: [
          IconButton(tooltip: 'রিফ্রেশ', onPressed: _reload,
            icon: const Icon(Icons.refresh_rounded)),
        ],
      ),
      body: Column(
        children: [
          Material(
            color: const Color(0xFF102A43),
            child: const TabBar(
              isScrollable: false,
              indicatorColor: Color(0xFF45D6C8),
              indicatorWeight: 3,
              labelColor: Colors.white,
              unselectedLabelColor: Color(0xFFB8C7D1),
              tabs: [
                Tab(icon: Icon(Icons.visibility_rounded), text: 'দেখানো / না দেখানো'),
                Tab(icon: Icon(Icons.business_rounded), text: 'সকল কোম্পানির নাম'),
              ],
            ),
          ),
          Expanded(
            child: FutureBuilder<List<Map<String, dynamic>>>(
              future: _companiesFuture,
              builder: (context, snapshot) {
          if (snapshot.connectionState != ConnectionState.done) {
            return const Center(child: CircularProgressIndicator());
          }
          if (snapshot.hasError) {
            return Center(
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Column(mainAxisSize: MainAxisSize.min, children: [
                  const Icon(Icons.cloud_off_rounded, size: 42, color: Color(0xFF829AB1)),
                  const SizedBox(height: 12),
                  const Text('কোম্পানির তালিকা লোড করা যায়নি।'),
                  const SizedBox(height: 8),
                  Text(snapshot.error.toString(), textAlign: TextAlign.center,
                    style: const TextStyle(fontSize: 11, color: Color(0xFF829AB1))),
                  const SizedBox(height: 12),
                  FilledButton.icon(onPressed: _reload, icon: const Icon(Icons.refresh),
                    label: const Text('আবার চেষ্টা করুন')),
                ]),
              ),
            );
          }

          final companies = snapshot.data ?? [];
          final query = _search.text.trim().toLowerCase();
          final filtered = companies.where((company) =>
            company['name']?.toString().toLowerCase().contains(query) ?? false
          ).toList();
          final visible = filtered.where((company) => company['is_public'] == true).toList();
          final hidden = filtered.where((company) => company['is_public'] != true).toList();
          final wide = MediaQuery.sizeOf(context).width >= 900;

          return TabBarView(children: [
            Column(children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 14, 16, 8),
              child: TextField(
                controller: _search,
                onChanged: (_) => setState(() {}),
                decoration: InputDecoration(
                  hintText: 'কোম্পানির নাম খুঁজুন',
                  prefixIcon: const Icon(Icons.search_rounded),
                  suffixIcon: _search.text.isEmpty ? null : IconButton(
                    onPressed: () { _search.clear(); setState(() {}); },
                    icon: const Icon(Icons.close_rounded),
                  ),
                  filled: true,
                  fillColor: Colors.white,
                  border: OutlineInputBorder(borderRadius: BorderRadius.circular(13),
                    borderSide: const BorderSide(color: Color(0xFFD9E2EC))),
                  enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(13),
                    borderSide: const BorderSide(color: Color(0xFFD9E2EC))),
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(18, 2, 18, 10),
              child: Row(children: [
                const Icon(Icons.business_rounded, size: 18, color: Color(0xFF087F8C)),
                const SizedBox(width: 8),
                Text('মোট কোম্পানি: ${companies.length}',
                  style: const TextStyle(fontWeight: FontWeight.w700, color: Color(0xFF243B53))),
                const Spacer(),
                Text('দেখানো: ${visible.length}  •  লুকানো: ${hidden.length}',
                  style: const TextStyle(fontSize: 12, color: Color(0xFF627D98))),
              ]),
            ),
            if (_saving) const LinearProgressIndicator(minHeight: 2),
            Expanded(
              child: wide
                ? Padding(
                    padding: const EdgeInsets.fromLTRB(14, 2, 14, 14),
                    child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                      _companySection(title: 'ওয়েবসাইটে দেখানো হচ্ছে',
                        subtitle: 'এখান থেকে নির্বাচন করে একসঙ্গে লুকাতে পারবেন।',
                        companies: visible, selected: _selectedVisible, visible: true),
                      const SizedBox(width: 12),
                      _companySection(title: 'ওয়েবসাইটে দেখানো হচ্ছে না',
                        subtitle: 'এখান থেকে নির্বাচন করে একসঙ্গে দেখাতে পারবেন।',
                        companies: hidden, selected: _selectedHidden, visible: false),
                    ]),
                  )
                : ListView(
                    padding: const EdgeInsets.fromLTRB(12, 2, 12, 14),
                    children: [
                      SizedBox(height: 420, child: _companySection(
                        title: 'ওয়েবসাইটে দেখানো হচ্ছে',
                        subtitle: 'এখান থেকে নির্বাচন করে একসঙ্গে লুকাতে পারবেন।',
                        companies: visible, selected: _selectedVisible, visible: true)),
                      const SizedBox(height: 12),
                      SizedBox(height: 420, child: _companySection(
                        title: 'ওয়েবসাইটে দেখানো হচ্ছে না',
                        subtitle: 'এখান থেকে নির্বাচন করে একসঙ্গে দেখাতে পারবেন।',
                        companies: hidden, selected: _selectedHidden, visible: false)),
                    ],
                  ),
            ),
            ]),
            Column(children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(14, 14, 14, 10),
              child: Row(children: [
                const Icon(Icons.business_rounded, color: Color(0xFF087F8C)),
                const SizedBox(width: 8),
                Text('সকল ফার্মাসিটিক্যাল কোম্পানি (${filtered.length})',
                  style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 16,
                    color: Color(0xFF243B53))),
              ]),
            ),
            Expanded(
              child: filtered.isEmpty
                ? const Center(child: Text('কোনো প্রতিষ্ঠান পাওয়া যায়নি।'))
                : GridView.builder(
                    padding: const EdgeInsets.fromLTRB(14, 2, 14, 16),
                    itemCount: filtered.length,
                    gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                      crossAxisCount: MediaQuery.sizeOf(context).width >= 1100
                        ? 4 : MediaQuery.sizeOf(context).width >= 650 ? 3 : 2,
                      crossAxisSpacing: 10, mainAxisSpacing: 10,
                      childAspectRatio: MediaQuery.sizeOf(context).width >= 650 ? 3.4 : 2.8,
                    ),
                    itemBuilder: (context, index) {
                      final company = filtered[index];
                      final isPublic = company['is_public'] == true;
                      return Container(
                        alignment: Alignment.centerLeft,
                        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                        decoration: BoxDecoration(
                          color: Colors.white, borderRadius: BorderRadius.circular(11),
                          border: Border.all(color: const Color(0xFFDCE5EC)),
                        ),
                        child: Row(children: [
                          Expanded(child: Text(company['name']?.toString() ?? '',
                            maxLines: 2, overflow: TextOverflow.ellipsis,
                            style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600,
                              color: Color(0xFF243B53)))),
                          const SizedBox(width: 6),
                          Icon(isPublic ? Icons.visibility_rounded : Icons.visibility_off_rounded,
                            size: 16, color: isPublic ? const Color(0xFF087F8C) : const Color(0xFFB45309)),
                        ]),
                      );
                    },
                  ),
            ),
            ]),
          ]);
              },
            ),
          ),
        ],
      ),
    ),
    );
  }
}
