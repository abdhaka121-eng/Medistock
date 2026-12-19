
import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'supabase_config.dart';
import 'medicine_master_page.dart';
import 'user_management_page.dart';
import 'pharmaceutical_vat_calculator.dart';
import 'supplier_invoice_page.dart';
import 'stock_management_page.dart';
import 'medistock_ai_chat_page.dart';
import 'website_publication_page.dart';
import 'public_medicine_website.dart';
import 'pharmaceutical_companies_page.dart';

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
      routes: {
        '/admin': (context) => const AuthGate(),
      },
      // GitHub Pages serves a generated /admin/index.html entry point.
      // Keep the public catalogue as the default, login-free landing page.
      home: (Uri.base.path == '/Medistock/admin' ||
              Uri.base.path == '/Medistock/admin/')
          ? const AuthGate()
          : const PublicMedicineWebsite(),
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
    ('ফার্মাসিটিক্যাল কোম্পানি', Icons.business_rounded),
    ('বাংলা AI Chat', Icons.auto_awesome_rounded),
    ('Website প্রকাশনা', Icons.public_rounded),
  ];

  int get mobileNavIndex {
    switch (selectedIndex) {
      case 0:
        return 0;
      case 1:
        return 1;
      case 2:
        return 2;
      case 4:
        return 3;
      default:
        return 4;
    }
  }

  void _openMoreMenu() {
    showModalBottomSheet(
      context: context,
      builder: (sheetContext) {
        return SafeArea(
          child: ListView(
            shrinkWrap: true,
            children: [
              for (final i in [11, 9, 3, 5, 6, 7, 8, 10])
                ListTile(
                  leading: Icon(sections[i].$2),
                  title: Text(sections[i].$1),
                  onTap: () {
                    Navigator.pop(sheetContext);
                    setState(() {
                      selectedIndex = i;
                    });
                  },
                ),
            ],
          ),
        );
      },
    );
  }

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
            const Icon(
              Icons.local_pharmacy_rounded,
              color: Color(0xFF65D6C4),
            ),
            const SizedBox(width: 10),
            const Text(
              'MediStock',
              style: TextStyle(fontWeight: FontWeight.w800),
            ),
            const SizedBox(width: 12),
            if (wide)
              const Text(
                'SMART PHARMACY MANAGEMENT',
                style: TextStyle(
                  fontSize: 10,
                  letterSpacing: 1.5,
                  color: Color(0xFFB8C7D1),
                ),
              ),
          ],
        ),
        actions: [
          IconButton(
            tooltip: 'লগআউট',
            onPressed: () async {
              await Supabase.instance.client.auth.signOut();
            },
            icon: const Icon(Icons.logout_rounded),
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
              child: Text(
                'A',
                style: TextStyle(
                  color: Colors.white,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ),
          ),
        ],
      ),
      body: Row(
        children: [
          if (wide) _sideNavigation(),
          Expanded(
            child: selectedIndex == 0
                ? _dashboardContent(wide)
                : selectedIndex == 1
                    ? const MedicineMasterPage()
                    : selectedIndex == 9
                        ? const PharmaceuticalCompaniesPage()
                        : selectedIndex == 2
                        ? const StockManagementPage()
                        : selectedIndex == 3
                        ? const SupplierInvoicePage()
                        : selectedIndex == 11
                            ? const WebsitePublicationPage()
                            : selectedIndex == 10
                            ? const MediStockAiChatPage()
                            : selectedIndex == 7
                        ? const UserManagementPage()
                        : selectedIndex == 8
                            ? const AdminPasswordResetPage()
                            : _placeholderContent(),
          ),
        ],
      ),
      bottomNavigationBar: wide
          ? null
          : NavigationBar(
              selectedIndex: mobileNavIndex,
              onDestinationSelected: (index) {
                if (index == 4) {
                  _openMoreMenu();
                  return;
                }

                const pageIndexes = [0, 1, 2, 4];

                setState(() {
                  selectedIndex = pageIndexes[index];
                });
              },
              destinations: const [
                NavigationDestination(
                  icon: Icon(Icons.dashboard_outlined),
                  label: 'হোম',
                ),
                NavigationDestination(
                  icon: Icon(Icons.medication_outlined),
                  label: 'ওষুধ',
                ),
                NavigationDestination(
                  icon: Icon(Icons.inventory_2_outlined),
                  label: 'স্টক',
                ),
                NavigationDestination(
                  icon: Icon(Icons.point_of_sale_outlined),
                  label: 'বিক্রয়',
                ),
                NavigationDestination(
                  icon: Icon(Icons.menu_rounded),
                  label: 'আরও',
                ),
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
            child: Text(
              'MANAGEMENT',
              style: TextStyle(
                color: Color(0xFF9FB3C8),
                fontSize: 10,
                letterSpacing: 1.6,
              ),
            ),
          ),
          for (var i = 0; i < sections.length; i++)
            Padding(
              padding: const EdgeInsets.only(bottom: 5),
              child: ListTile(
                dense: true,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(10),
                ),
                selected: selectedIndex == i,
                selectedTileColor: const Color(0xFF087F8C),
                textColor: Colors.white,
                iconColor: selectedIndex == i
                    ? Colors.white
                    : const Color(0xFFB8C7D1),
                leading: Icon(sections[i].$2, size: 20),
                title: Text(
                  sections[i].$1,
                  style: const TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                onTap: () {
                  setState(() {
                    selectedIndex = i;
                  });
                },
              ),
            ),
          const Divider(
            color: Color(0xFF36566E),
            height: 28,
          ),
          const Padding(
            padding: EdgeInsets.all(12),
            child: Text(
              'নিরাপদ • নির্ভরযোগ্য • সহজ',
              style: TextStyle(
                color: Color(0xFF9FB3C8),
                fontSize: 11,
              ),
            ),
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
          const PharmaceuticalVatCalculator(),
          const SizedBox(height: 20),
          const Text(
            'স্বাগতম, Admin',
            style: TextStyle(
              fontSize: 25,
              fontWeight: FontWeight.w800,
              color: Color(0xFF102A43),
            ),
          ),
          const SizedBox(height: 5),
          const Text(
            'আপনার ফার্মেসির সার্বিক অবস্থা এক নজরে দেখুন।',
            style: TextStyle(color: Color(0xFF627D98)),
          ),
          const SizedBox(height: 24),
          LayoutBuilder(
            builder: (context, constraints) {
              final columns = constraints.maxWidth > 850
                  ? 4
                  : constraints.maxWidth > 520
                      ? 2
                      : 2;

              final cardWidth =
                  (constraints.maxWidth - (columns - 1) * 14) / columns;

              return Wrap(
                spacing: 14,
                runSpacing: 14,
                children: [
                  _summaryCard(
                    'আজকের বিক্রয়',
                    '৳ ০',
                    Icons.trending_up_rounded,
                    const Color(0xFF087F8C),
                    cardWidth,
                  ),
                  _summaryCard(
                    'মোট ওষুধ',
                    '০',
                    Icons.medication_rounded,
                    const Color(0xFF4169A1),
                    cardWidth,
                  ),
                  _summaryCard(
                    'কম স্টক',
                    '০',
                    Icons.warning_amber_rounded,
                    const Color(0xFFB7791F),
                    cardWidth,
                  ),
                  _summaryCard(
                    'মেয়াদোত্তীর্ণ',
                    '০',
                    Icons.event_busy_rounded,
                    const Color(0xFFB94A48),
                    cardWidth,
                  ),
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
              border: Border.all(
                color: const Color(0xFFE3EAF0),
              ),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'দ্রুত কাজ',
                  style: TextStyle(
                    fontSize: 17,
                    fontWeight: FontWeight.w800,
                    color: Color(0xFF102A43),
                  ),
                ),
                const SizedBox(height: 16),
                Wrap(
                  spacing: 10,
                  runSpacing: 10,
                  children: [
                    _quickAction(
                      'নতুন বিক্রয়',
                      Icons.add_shopping_cart_rounded,
                      () => setState(() => selectedIndex = 4),
                    ),
                    _quickAction(
                      'ওষুধ যোগ করুন',
                      Icons.add_box_rounded,
                      () => setState(() => selectedIndex = 1),
                    ),
                    _quickAction(
                      'স্টক দেখুন',
                      Icons.inventory_2_rounded,
                      () => setState(() => selectedIndex = 2),
                    ),
                    _quickAction(
                      'রিপোর্ট',
                      Icons.analytics_rounded,
                      () => setState(() => selectedIndex = 6),
                    ),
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
                Icon(
                  Icons.info_outline_rounded,
                  color: Color(0xFF087F8C),
                ),
                SizedBox(width: 12),
                Expanded(
                  child: Text(
                    'নতুন সিস্টেম প্রস্তুত হচ্ছে। এখনো কোনো বাস্তব ওষুধ, স্টক বা বিক্রয়ের তথ্য যুক্ত হয়নি। ডেটাবেস ও নিরাপদ লগইন যুক্ত হওয়ার পর এখানে প্রকৃত হিসাব দেখা যাবে।',
                    style: TextStyle(
                      color: Color(0xFF245B60),
                      height: 1.5,
                      fontSize: 12,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _summaryCard(
    String label,
    String value,
    IconData icon,
    Color color,
    double width,
  ) {
    return SizedBox(
      width: width,
      child: Container(
        padding: const EdgeInsets.all(17),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(
            color: const Color(0xFFE3EAF0),
          ),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            CircleAvatar(
              radius: 19,
              backgroundColor: color.withValues(alpha: .12),
              child: Icon(icon, color: color, size: 20),
            ),
            const SizedBox(height: 15),
            Text(
              value,
              style: const TextStyle(
                fontSize: 23,
                fontWeight: FontWeight.w800,
                color: Color(0xFF102A43),
              ),
            ),
            const SizedBox(height: 3),
            Text(
              label,
              style: const TextStyle(
                fontSize: 12,
                color: Color(0xFF627D98),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _quickAction(
    String label,
    IconData icon,
    VoidCallback onTap,
  ) {
    return OutlinedButton.icon(
      onPressed: onTap,
      icon: Icon(icon, size: 18),
      label: Text(label),
      style: OutlinedButton.styleFrom(
        foregroundColor: const Color(0xFF087F8C),
        side: const BorderSide(
          color: Color(0xFFD6E4E8),
        ),
        padding: const EdgeInsets.symmetric(
          horizontal: 15,
          vertical: 14,
        ),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(11),
        ),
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
            Icon(
              item.$2,
              size: 48,
              color: const Color(0xFF087F8C),
            ),
            const SizedBox(height: 14),
            Text(
              item.$1,
              style: const TextStyle(
                fontSize: 22,
                fontWeight: FontWeight.bold,
              ),
            ),
            const SizedBox(height: 8),
            const Text(
              'এই মডিউলটি পরবর্তী ধাপে তৈরি করা হবে।',
              style: TextStyle(color: Color(0xFF627D98)),
            ),
          ],
        ),
      ),
    );
  }
}

class AuthGate extends StatelessWidget {
  const AuthGate({super.key});

  Future<Map<String, dynamic>?> _loadProfile(String userId) async {
    return await Supabase.instance.client
        .from('profiles')
        .select('full_name, role, is_active')
        .eq('id', userId)
        .maybeSingle();
  }

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<AuthState>(
      stream: Supabase.instance.client.auth.onAuthStateChange,
      builder: (context, snapshot) {
        final user = Supabase.instance.client.auth.currentUser;

        if (user == null) {
          return const LoginPage();
        }

        return FutureBuilder<Map<String, dynamic>?>(
          future: _loadProfile(user.id),
          builder: (context, profileSnapshot) {
            if (profileSnapshot.connectionState != ConnectionState.done) {
              return const Scaffold(
                body: Center(
                  child: CircularProgressIndicator(),
                ),
              );
            }

            if (profileSnapshot.hasError) {
              return const AccessProblemPage(
                message:
                    'প্রোফাইল যাচাই করা যায়নি। Database permission policy সেটআপ করুন।',
              );
            }

            final profile = profileSnapshot.data;

            if (profile == null ||
                profile['is_active'] != true ||
                !['admin', 'super_admin'].contains(profile['role']?.toString().toLowerCase())) {
              return const AccessProblemPage(
                message:
                    'আপনার অ্যাকাউন্ট সক্রিয় নয় অথবা Admin Profile পাওয়া যায়নি।',
              );
            }

            return const DashboardPage();
          },
        );
      },
    );
  }
}

class LoginPage extends StatefulWidget {
  const LoginPage({super.key});

  @override
  State<LoginPage> createState() => _LoginPageState();
}

class _LoginPageState extends State<LoginPage> {
  final _emailController = TextEditingController();
  final _passwordController = TextEditingController();

  bool _loading = false;
  bool _hidePassword = true;
  String? _error;


  @override
  void initState() {
    super.initState();
    _loadRememberedEmail();
  }

  Future<void> _loadRememberedEmail() async {
    final prefs = await SharedPreferences.getInstance();
    final savedEmail = prefs.getString('medistock_login_email') ?? '';
    if (mounted && savedEmail.isNotEmpty) {
      _emailController.text = savedEmail;
    }
  }

  Future<void> _login() async {
    final email = _emailController.text.trim().toLowerCase();
    final password = _passwordController.text;

    if (email.isEmpty || password.isEmpty) {
      setState(() {
        _error = 'ইমেইল ও পাসওয়ার্ড লিখুন।';
      });
      return;
    }

    setState(() {
      _loading = true;
      _error = null;
    });

    try {
      final client = Supabase.instance.client;
      final response = await client.auth.signInWithPassword(
        email: email,
        password: password,
      );

      // Keep only the email, never the password, after login/logout.
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString('medistock_login_email', email);

      if (response.user == null || response.session == null) {
        throw const AuthException('লগইন সেশন তৈরি হয়নি।');
      }
    } on AuthException catch (e) {
      if (mounted) {
        setState(() {
          _error = 'লগইন ব্যর্থ: ${e.message}';
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _error = 'লগইন ত্রুটি: ${e.toString()}';
        });
      }
    } finally {
      if (mounted) {
        setState(() {
          _loading = false;
        });
      }
    }
  }

  @override
  void dispose() {
    _emailController.dispose();
    _passwordController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(22),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 430),
            child: Card(
              elevation: 3,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(22),
              ),
              child: Padding(
                padding: const EdgeInsets.all(26),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    const CircleAvatar(
                      radius: 34,
                      backgroundColor: Color(0xFFE2F4F1),
                      child: Icon(
                        Icons.local_pharmacy_rounded,
                        size: 36,
                        color: Color(0xFF087F8C),
                      ),
                    ),
                    const SizedBox(height: 16),
                    const Text(
                      'MediStock',
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        fontSize: 27,
                        fontWeight: FontWeight.w800,
                        color: Color(0xFF102A43),
                      ),
                    ),
                    const SizedBox(height: 5),
                    const Text(
                      'ফার্মেসি ম্যানেজমেন্ট সিস্টেম',
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        color: Color(0xFF627D98),
                      ),
                    ),
                    const SizedBox(height: 28),
                    TextField(
                      controller: _emailController,
                      keyboardType: TextInputType.emailAddress,
                      textInputAction: TextInputAction.next,
                      autofillHints: const [AutofillHints.username, AutofillHints.email],
                      decoration: const InputDecoration(
                        labelText: 'ইমেইল',
                        hintText: 'আপনার অ্যাকাউন্টের ইমেইল',
                        prefixIcon: Icon(Icons.email_outlined),
                        border: OutlineInputBorder(),
                      ),
                    ),
                    const SizedBox(height: 15),
                    TextField(
                      controller: _passwordController,
                      obscureText: _hidePassword,
                      autofillHints: const [AutofillHints.password],
                      onSubmitted: (_) {
                        if (!_loading) _login();
                      },
                      decoration: InputDecoration(
                        labelText: 'পাসওয়ার্ড',
                        prefixIcon: const Icon(
                          Icons.lock_outline_rounded,
                        ),
                        border: const OutlineInputBorder(),
                        suffixIcon: IconButton(
                          onPressed: () {
                            setState(() {
                              _hidePassword = !_hidePassword;
                            });
                          },
                          icon: Icon(
                            _hidePassword
                                ? Icons.visibility
                                : Icons.visibility_off,
                          ),
                        ),
                      ),
                    ),
                    if (_error != null) ...[
                      const SizedBox(height: 12),
                      Text(
                        _error!,
                        style: const TextStyle(
                          color: Colors.red,
                          fontSize: 13,
                        ),
                      ),
                    ],
                    const SizedBox(height: 22),
                    FilledButton(
                      onPressed: _loading ? null : _login,
                      style: FilledButton.styleFrom(
                        backgroundColor: const Color(0xFF087F8C),
                        padding: const EdgeInsets.symmetric(
                          vertical: 16,
                        ),
                      ),
                      child: _loading
                          ? const SizedBox(
                              height: 20,
                              width: 20,
                              child: CircularProgressIndicator(
                                strokeWidth: 2,
                                color: Colors.white,
                              ),
                            )
                          : const Text('লগইন করুন'),
                    ),
                    const SizedBox(height: 14),
                    const Text(
                      'নিরাপদ অ্যাক্সেস • অনুমোদিত ব্যবহারকারীদের জন্য',
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        fontSize: 11,
                        color: Color(0xFF829AB1),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class AdminPasswordResetPage extends StatefulWidget {
  const AdminPasswordResetPage({super.key});

  @override
  State<AdminPasswordResetPage> createState() => _AdminPasswordResetPageState();
}

class _AdminPasswordResetPageState extends State<AdminPasswordResetPage> {
  final _passwordController = TextEditingController();
  final _confirmController = TextEditingController();
  bool _loading = false;
  bool _hidePassword = true;
  bool _hideConfirm = true;
  String? _message;
  bool _success = false;

  Future<void> _changePassword() async {
    final password = _passwordController.text;
    final confirm = _confirmController.text;

    if (password.length < 8) {
      setState(() {
        _success = false;
        _message = 'নতুন পাসওয়ার্ড কমপক্ষে ৮ অক্ষরের হতে হবে।';
      });
      return;
    }
    if (password != confirm) {
      setState(() {
        _success = false;
        _message = 'দুটি পাসওয়ার্ড এক নয়।';
      });
      return;
    }

    setState(() {
      _loading = true;
      _message = null;
    });

    try {
      await Supabase.instance.client.auth.updateUser(
        UserAttributes(password: password),
      );

      if (!mounted) return;
      setState(() {
        _success = true;
        _message = 'পাসওয়ার্ড পরিবর্তন হয়েছে। আপনার Web Login চালু থাকবে। এখন Android App-এ নতুন পাসওয়ার্ড ব্যবহার করুন।';
        _passwordController.clear();
        _confirmController.clear();
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _success = false;
        _message = 'পাসওয়ার্ড পরিবর্তন ব্যর্থ: $e';
      });
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  void dispose() {
    _passwordController.dispose();
    _confirmController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(20),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 480),
          child: Card(
            child: Padding(
              padding: const EdgeInsets.all(22),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const Icon(Icons.lock_reset_rounded, size: 42, color: Color(0xFF087F8C)),
                  const SizedBox(height: 12),
                  const Text(
                    'Admin Password পরিবর্তন',
                    textAlign: TextAlign.center,
                    style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold),
                  ),
                  const SizedBox(height: 8),
                  const Text(
                    'আপনার বর্তমান সক্রিয় Admin Login যাচাই করে নতুন পাসওয়ার্ড সেট হবে। পুরোনো পাসওয়ার্ড প্রয়োজন নেই।',
                    textAlign: TextAlign.center,
                  ),
                  const SizedBox(height: 20),
                  TextField(
                    controller: _passwordController,
                    obscureText: _hidePassword,
                    decoration: InputDecoration(
                      labelText: 'নতুন পাসওয়ার্ড',
                      border: const OutlineInputBorder(),
                      suffixIcon: IconButton(
                        onPressed: () => setState(() => _hidePassword = !_hidePassword),
                        icon: Icon(_hidePassword ? Icons.visibility : Icons.visibility_off),
                      ),
                    ),
                  ),
                  const SizedBox(height: 14),
                  TextField(
                    controller: _confirmController,
                    obscureText: _hideConfirm,
                    decoration: InputDecoration(
                      labelText: 'নতুন পাসওয়ার্ড নিশ্চিত করুন',
                      border: const OutlineInputBorder(),
                      suffixIcon: IconButton(
                        onPressed: () => setState(() => _hideConfirm = !_hideConfirm),
                        icon: Icon(_hideConfirm ? Icons.visibility : Icons.visibility_off),
                      ),
                    ),
                  ),
                  if (_message != null) ...[
                    const SizedBox(height: 14),
                    Text(
                      _message!,
                      style: TextStyle(
                        color: _success ? Colors.green.shade700 : Colors.red,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ],
                  const SizedBox(height: 18),
                  FilledButton(
                    onPressed: _loading ? null : _changePassword,
                    child: _loading
                        ? const SizedBox(
                            height: 20,
                            width: 20,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          )
                        : const Text('নতুন পাসওয়ার্ড সেট করুন'),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class AccessProblemPage extends StatelessWidget {
  final String message;

  const AccessProblemPage({
    super.key,
    required this.message,
  });

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(
                Icons.admin_panel_settings_outlined,
                size: 48,
                color: Color(0xFFB7791F),
              ),
              const SizedBox(height: 14),
              const Text(
                'অ্যাক্সেস যাচাই প্রয়োজন',
                style: TextStyle(
                  fontSize: 20,
                  fontWeight: FontWeight.bold,
                ),
              ),
              const SizedBox(height: 8),
              Text(
                message,
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 18),
              OutlinedButton(
                onPressed: () {
                  Supabase.instance.client.auth.signOut();
                },
                child: const Text('লগআউট'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
