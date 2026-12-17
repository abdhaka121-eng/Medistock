import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

class UserManagementPage extends StatefulWidget {
  const UserManagementPage({super.key});

  @override
  State<UserManagementPage> createState() => _UserManagementPageState();
}

class _UserManagementPageState extends State<UserManagementPage> {
  bool _loading = true;
  String? _error;
  List<Map<String, dynamic>> _users = [];

  @override
  void initState() {
    super.initState();
    _loadUsers();
  }

  Future<void> _loadUsers() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final data = await Supabase.instance.client
          .from('profiles')
          .select('id, full_name, role, is_active')
          .order('full_name');
      if (!mounted) return;
      setState(() {
        _users = List<Map<String, dynamic>>.from(data);
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = 'ব্যবহারকারীর তালিকা পাওয়া যায়নি। Admin profile read policy চালু আছে কি না দেখুন।';
      });
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFF3F6F8),
      appBar: AppBar(
        title: const Text('ব্যবহারকারী ব্যবস্থাপনা'),
        backgroundColor: Colors.white,
        actions: [
          IconButton(
            tooltip: 'রিফ্রেশ',
            onPressed: _loadUsers,
            icon: const Icon(Icons.refresh_rounded),
          ),
        ],
      ),
      body: RefreshIndicator(
        onRefresh: _loadUsers,
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            Card(
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Row(
                  children: [
                    const Icon(Icons.people_alt_rounded, size: 32, color: Color(0xFF087F8C)),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Text('মোট ব্যবহারকারী', style: TextStyle(color: Colors.blueGrey)),
                          Text('${_users.length}', style: const TextStyle(fontSize: 25, fontWeight: FontWeight.bold)),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 12),
            Card(
              child: Padding(
                padding: const EdgeInsets.all(14),
                child: Text(
                  'নতুন User-এর Login account নিরাপদভাবে তৈরি করতে Admin server function প্রয়োজন। সেটি যুক্ত না হওয়া পর্যন্ত এখানে শুধু বিদ্যমান Profile তালিকা দেখানো হচ্ছে।',
                  style: TextStyle(color: Colors.blueGrey.shade700),
                ),
              ),
            ),
            const SizedBox(height: 8),
            if (_loading)
              const Padding(
                padding: EdgeInsets.all(30),
                child: Center(child: CircularProgressIndicator()),
              )
            else if (_error != null)
              Padding(
                padding: const EdgeInsets.all(20),
                child: Text(_error!, style: const TextStyle(color: Colors.red)),
              )
            else if (_users.isEmpty)
              const Padding(
                padding: EdgeInsets.all(24),
                child: Center(child: Text('কোনো ব্যবহারকারী পাওয়া যায়নি।')),
              )
            else
              ..._users.map((user) {
                final active = user['is_active'] == true;
                return Card(
                  margin: const EdgeInsets.only(bottom: 10),
                  child: ListTile(
                    leading: CircleAvatar(
                      backgroundColor: const Color(0xFFE0F2F1),
                      child: Text(
                        (user['full_name'] ?? 'U').toString().isNotEmpty
                            ? (user['full_name'] ?? 'U').toString()[0].toUpperCase()
                            : 'U',
                        style: const TextStyle(color: Color(0xFF087F8C), fontWeight: FontWeight.bold),
                      ),
                    ),
                    title: Text((user['full_name'] ?? 'নাম নেই').toString()),
                    subtitle: Text('Role: ${user['role'] ?? 'user'}'),
                    trailing: Chip(
                      label: Text(active ? 'সক্রিয়' : 'নিষ্ক্রিয়'),
                      backgroundColor: active ? const Color(0xFFE2F5E9) : const Color(0xFFFCE8E6),
                    ),
                  ),
                );
              }),
          ],
        ),
      ),
    );
  }
}
