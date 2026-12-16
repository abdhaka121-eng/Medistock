import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'supabase_config.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await Supabase.initialize(
    url: SupabaseConfig.url,
    anonKey: SupabaseConfig.publishableKey,
  );
  runApp(const MediStockApp());
}

class MediStockApp extends StatelessWidget {
  const MediStockApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'MediStock',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        useMaterial3: true,
        colorScheme: ColorScheme.fromSeed(
          seedColor: const Color(0xFF087F8C),
          brightness: Brightness.light,
        ),
        scaffoldBackgroundColor: const Color(0xFFF3F6F8),
        fontFamily: 'Roboto',
      ),
      home: const DashboardPage(),
    );
  }
}

class DashboardPage extends StatefulWidget {
  const DashboardPage({super.key});

  @override
  State<DashboardPage> createState() => _DashboardPageState();
}

class _DashboardPageState extends State<DashboardPage> {
  int selectedIndex = 0;

  static const sections = [
    ('ড্যাশবোর্ড', Icons.dashboard_rounded),
    ('ওষুধের তালিকা', Icons.medication_rounded),
    ('স্টক ব্যবস্থাপনা', Icons.inventory_2_rounded),
    ('ক্রয়', Icons.shopping_cart_checkout_rounded),
    ('বিক্রয়', Icons.point_of_sale_rounded),
    ('সাপ্লায়ার', Icons.local_shipping_rounded),
    ('রিপোর্ট', Icons.bar_chart_rounded),
    ('ব্যবহারকারী', Icons.people_alt_rounded),
    ('সেটিংস', Icons.settings_rounded),
  ];

  @override
  Widget build(BuildContext context) {
    final wide = MediaQuery.sizeOf(context).width >= 900;
    return Scaffold(
      appBar: AppBar(
        backgroundColor: const Color(0xFF102A43),
        foregroundColor: Colors.white,
        titleSpacing: 20,
        title: Row(
          children: [
            const Icon(Icons.local_pharmacy_rounded, color: Color(0xFF65D6C4)),
            const SizedBox(width: 10),
            const Text('MediStock', style: TextStyle(fontWeight: FontWeight.w800)),
            const SizedBox(width: 12),
            if (wide)
              const Text(
                'SMART PHARMACY MANAGEMENT',
                style: TextStyle(fontSize: 10, letterSpacing: 1.5, color: Color(0xFFB8C7D1)),
              ),
          ],
        ),
        actions: [
          const Padding(
            padding: EdgeInsets.symmetric(horizontal: 8),
            child: Center(
              child: Text('ADMIN PREVIEW', style: TextStyle(fontSize: 10, letterSpacing: 1.1)),
            ),
          ),
          IconButton(
            tooltip: 'নোটিফিকেশন',
            onPressed: () {},
            icon: const Icon(Icons.notifications_none_rounded),
          ),
          const Padding(
            padding: EdgeInsets.only(left: 4, right: 18),
            child: CircleAvatar(
              radius: 17,
              backgroundColor: Color(0xFF1F9D8B),
              child: Text('A', style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold)),
            ),
          ),
        ],
      ),
      body: Row(
        children: [
          if (wide) _sideNavigation(),
          Expanded(
            child: selectedIndex == 0 ? _dashboardContent(wide) : _placeholderContent(),
          ),
        ],
      ),
      bottomNavigationBar: wide
          ? null
          : NavigationBar(
              selectedIndex: selectedIndex.clamp(0, 4),
              onDestinationSelected: (index) => setState(() => selectedIndex = index),
              destinations: const [
                NavigationDestination(icon: Icon(Icons.dashboard_outlined), label: 'হোম'),
                NavigationDestination(icon: Icon(Icons.medication_outlined), label: 'ওষুধ'),
                NavigationDestination(icon: Icon(Icons.inventory_2_outlined), label: 'স্টক'),
                NavigationDestination(icon: Icon(Icons.point_of_sale_outlined), label: 'বিক্রয়'),
                NavigationDestination(icon: Icon(Icons.menu_rounded), label: 'আরও'),
              ],
            ),
    );
  }

  Widget _sideNavigation() {
    return Container(
      width: 238,
      color: const Color(0xFF16364F),
      child: ListView(
        padding: const EdgeInsets.fromLTRB(12, 20, 12, 20),
        children: [
          const Padding(
            padding: EdgeInsets.fromLTRB(12, 4, 12, 16),
            child: Text('MANAGEMENT', style: TextStyle(color: Color(0xFF9FB3C8), fontSize: 10, letterSpacing: 1.6)),
          ),
          for (var i = 0; i < sections.length; i++)
            Padding(
              padding: const EdgeInsets.only(bottom: 5),
              child: ListTile(
                dense: true,
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                selected: selectedIndex == i,
                selectedTileColor: const Color(0xFF087F8C),
                textColor: Colors.white,
                iconColor: selectedIndex == i ? Colors.white : const Color(0xFFB8C7D1),
                leading: Icon(sections[i].$2, size: 20),
                title: Text(sections[i].$1, style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600)),
                onTap: () => setState(() => selectedIndex = i),
              ),
            ),
          const Divider(color: Color(0xFF36566E), height: 28),
          const Padding(
            padding: EdgeInsets.all(12),
            child: Text('নিরাপদ • নির্ভরযোগ্য • সহজ', style: TextStyle(color: Color(0xFF9FB3C8), fontSize: 11)),
          ),
        ],
      ),
    );
  }

  Widget _dashboardContent(bool wide) {
    return SingleChildScrollView(
      padding: EdgeInsets.all(wide ? 28 : 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text('স্বাগতম, Admin', style: TextStyle(fontSize: 25, fontWeight: FontWeight.w800, color: Color(0xFF102A43))),
          const SizedBox(height: 5),
          const Text('আপনার ফার্মেসির সার্বিক অবস্থা এক নজরে দেখুন।', style: TextStyle(color: Color(0xFF627D98))),
          const SizedBox(height: 24),
          LayoutBuilder(
            builder: (context, constraints) {
              final columns = constraints.maxWidth > 850 ? 4 : constraints.maxWidth > 520 ? 2 : 2;
              final cardWidth = (constraints.maxWidth - (columns - 1) * 14) / columns;
              return Wrap(
                spacing: 14,
                runSpacing: 14,
                children: [
                  _summaryCard('আজকের বিক্রয়', '৳ ০', Icons.trending_up_rounded, const Color(0xFF087F8C), cardWidth),
                  _summaryCard('মোট ওষুধ', '০', Icons.medication_rounded, const Color(0xFF4169A1), cardWidth),
                  _summaryCard('কম স্টক', '০', Icons.warning_amber_rounded, const Color(0xFFB7791F), cardWidth),
                  _summaryCard('মেয়াদোত্তীর্ণ', '০', Icons.event_busy_rounded, const Color(0xFFB94A48), cardWidth),
                ],
              );
            },
          ),
          const SizedBox(height: 24),
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(22),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(18),
              border: Border.all(color: const Color(0xFFE3EAF0)),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text('দ্রুত কাজ', style: TextStyle(fontSize: 17, fontWeight: FontWeight.w800, color: Color(0xFF102A43))),
                const SizedBox(height: 16),
                Wrap(
                  spacing: 10,
                  runSpacing: 10,
                  children: [
                    _quickAction('নতুন বিক্রয়', Icons.add_shopping_cart_rounded, () => setState(() => selectedIndex = 4)),
                    _quickAction('ওষুধ যোগ করুন', Icons.add_box_rounded, () => setState(() => selectedIndex = 1)),
                    _quickAction('স্টক দেখুন', Icons.inventory_2_rounded, () => setState(() => selectedIndex = 2)),
                    _quickAction('রিপোর্ট', Icons.analytics_rounded, () => setState(() => selectedIndex = 6)),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(height: 18),
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(20),
            decoration: BoxDecoration(
              color: const Color(0xFFE8F4F3),
              borderRadius: BorderRadius.circular(16),
            ),
            child: const Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Icon(Icons.info_outline_rounded, color: Color(0xFF087F8C)),
                SizedBox(width: 12),
                Expanded(
                  child: Text(
                    'নতুন সিস্টেম প্রস্তুত হচ্ছে। এখনো কোনো বাস্তব ওষুধ, স্টক বা বিক্রয়ের তথ্য যুক্ত হয়নি। ডেটাবেস ও নিরাপদ লগইন যুক্ত হওয়ার পর এখানে প্রকৃত হিসাব দেখা যাবে।',
                    style: TextStyle(color: Color(0xFF245B60), height: 1.5, fontSize: 12),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _summaryCard(String label, String value, IconData icon, Color color, double width) {
    return SizedBox(
      width: width,
      child: Container(
        padding: const EdgeInsets.all(17),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: const Color(0xFFE3EAF0)),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            CircleAvatar(radius: 19, backgroundColor: color.withValues(alpha: .12), child: Icon(icon, color: color, size: 20)),
            const SizedBox(height: 15),
            Text(value, style: const TextStyle(fontSize: 23, fontWeight: FontWeight.w800, color: Color(0xFF102A43))),
            const SizedBox(height: 3),
            Text(label, style: const TextStyle(fontSize: 12, color: Color(0xFF627D98))),
          ],
        ),
      ),
    );
  }

  Widget _quickAction(String label, IconData icon, VoidCallback onTap) {
    return OutlinedButton.icon(
      onPressed: onTap,
      icon: Icon(icon, size: 18),
      label: Text(label),
      style: OutlinedButton.styleFrom(
        foregroundColor: const Color(0xFF087F8C),
        side: const BorderSide(color: Color(0xFFD6E4E8)),
        padding: const EdgeInsets.symmetric(horizontal: 15, vertical: 14),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(11)),
      ),
    );
  }

  Widget _placeholderContent() {
    final item = sections[selectedIndex];
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(item.$2, size: 48, color: const Color(0xFF087F8C)),
            const SizedBox(height: 14),
            Text(item.$1, style: const TextStyle(fontSize: 22, fontWeight: FontWeight.bold)),
            const SizedBox(height: 8),
            const Text('এই মডিউলটি পরবর্তী ধাপে তৈরি করা হবে।', style: TextStyle(color: Color(0xFF627D98))),
          ],
        ),
      ),
    );
  }
}
