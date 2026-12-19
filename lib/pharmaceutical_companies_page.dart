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

  @override
  void initState() {
    super.initState();
    _companiesFuture = _loadCompanies();
  }

  Future<List<Map<String, dynamic>>> _loadCompanies() async {
    final rows = await Supabase.instance.client
        .from('pharma_companies')
        .select('id,name,display_order,is_active')
        .order('display_order')
        .order('name');
    return List<Map<String, dynamic>>.from(rows);
  }

  void _reload() {
    setState(() => _companiesFuture = _loadCompanies());
  }

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFF3F6F8),
      appBar: AppBar(
        title: const Text('ফার্মাসিটিক্যাল কোম্পানি'),
        backgroundColor: const Color(0xFF102A43),
        foregroundColor: Colors.white,
        actions: [
          IconButton(
            tooltip: 'রিফ্রেশ',
            onPressed: _reload,
            icon: const Icon(Icons.refresh_rounded),
          ),
        ],
      ),
      body: FutureBuilder<List<Map<String, dynamic>>>(
        future: _companiesFuture,
        builder: (context, snapshot) {
          if (snapshot.connectionState != ConnectionState.done) {
            return const Center(child: CircularProgressIndicator());
          }
          if (snapshot.hasError) {
            return Center(
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Icon(Icons.cloud_off_rounded, size: 42, color: Color(0xFF829AB1)),
                    const SizedBox(height: 12),
                    const Text('কোম্পানির তালিকা লোড করা যায়নি।'),
                    const SizedBox(height: 8),
                    Text(snapshot.error.toString(), textAlign: TextAlign.center,
                      style: const TextStyle(fontSize: 11, color: Color(0xFF829AB1))),
                    const SizedBox(height: 12),
                    FilledButton.icon(onPressed: _reload,
                      icon: const Icon(Icons.refresh), label: const Text('আবার চেষ্টা করুন')),
                  ],
                ),
              ),
            );
          }

          final companies = snapshot.data ?? [];
          final query = _search.text.trim().toLowerCase();
          final filtered = companies.where((company) =>
            company['name']?.toString().toLowerCase().contains(query) ?? false
          ).toList();

          return Column(
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 16, 16, 10),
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
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(13),
                      borderSide: const BorderSide(color: Color(0xFFD9E2EC)),
                    ),
                    enabledBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(13),
                      borderSide: const BorderSide(color: Color(0xFFD9E2EC)),
                    ),
                  ),
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(18, 2, 18, 10),
                child: Row(
                  children: [
                    const Icon(Icons.business_rounded, size: 18, color: Color(0xFF087F8C)),
                    const SizedBox(width: 8),
                    Text('মোট কোম্পানি: ${companies.length}',
                      style: const TextStyle(fontWeight: FontWeight.w700, color: Color(0xFF243B53))),
                    const Spacer(),
                    Text('দেখানো হচ্ছে: ${filtered.length}',
                      style: const TextStyle(fontSize: 12, color: Color(0xFF627D98))),
                  ],
                ),
              ),
              Expanded(
                child: filtered.isEmpty
                  ? const Center(child: Text('কোনো কোম্পানির নাম পাওয়া যায়নি।'))
                  : LayoutBuilder(builder: (context, constraints) {
                      final columns = constraints.maxWidth >= 1100 ? 4
                        : constraints.maxWidth >= 700 ? 3
                        : constraints.maxWidth >= 420 ? 2 : 1;
                      return GridView.builder(
                        padding: const EdgeInsets.fromLTRB(16, 4, 16, 20),
                        itemCount: filtered.length,
                        gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                          crossAxisCount: columns,
                          mainAxisSpacing: 9,
                          crossAxisSpacing: 9,
                          mainAxisExtent: 66,
                        ),
                        itemBuilder: (context, index) {
                          final company = filtered[index];
                          return Container(
                            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
                            decoration: BoxDecoration(
                              color: Colors.white,
                              borderRadius: BorderRadius.circular(12),
                              border: Border.all(color: const Color(0xFFE1E8EF)),
                            ),
                            child: Row(
                              children: [
                                Container(
                                  width: 34,
                                  height: 34,
                                  alignment: Alignment.center,
                                  decoration: BoxDecoration(
                                    color: const Color(0xFFE8F4F3),
                                    borderRadius: BorderRadius.circular(10),
                                  ),
                                  child: Text('${index + 1}',
                                    style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w800,
                                      color: Color(0xFF087F8C))),
                                ),
                                const SizedBox(width: 10),
                                Expanded(
                                  child: Text(company['name']?.toString() ?? '',
                                    maxLines: 2,
                                    overflow: TextOverflow.ellipsis,
                                    style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600,
                                      color: Color(0xFF243B53))),
                                ),
                              ],
                            ),
                          );
                        },
                      );
                    }),
              ),
            ],
          );
        },
      ),
    );
  }
}
