import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

class UserManagementPage extends StatefulWidget {
  const UserManagementPage({super.key});

  @override
  State<UserManagementPage> createState() => _UserManagementPageState();
}

class _UserManagementPageState extends State<UserManagementPage> {
  bool _loading = true;
  bool _saving = false;
  String? _error;
  List<Map<String, dynamic>> _users = [];

  final _nameController = TextEditingController();
  final _phoneController = TextEditingController();
  final _passwordController = TextEditingController();
  String _newRole = 'staff';

  @override
  void initState() {
    super.initState();
    _loadUsers();
  }

  @override
  void dispose() {
    _nameController.dispose();
    _phoneController.dispose();
    _passwordController.dispose();
    super.dispose();
  }

  Future<void> _loadUsers() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final data = await Supabase.instance.client
          .from('profiles')
          .select('id, full_name, phone, role, is_active')
          .order('full_name');
      if (!mounted) return;
      setState(() {
        _users = List<Map<String, dynamic>>.from(data);
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = 'ব্যবহারকারীর তালিকা পাওয়া যায়নি। SQL 004 ও 005 migration Run হয়েছে কি না দেখুন।';
      });
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _createUser() async {
    final name = _nameController.text.trim();
    final phone = _phoneController.text.trim();
    final password = _passwordController.text;

    if (name.length < 2 || phone.isEmpty || password.length < 8) {
      setState(() => _error = 'নাম, সঠিক মোবাইল নম্বর এবং কমপক্ষে ৮ অক্ষরের Password দিন।');
      return;
    }

    setState(() {
      _saving = true;
      _error = null;
    });

    try {
      final response = await Supabase.instance.client.functions.invoke(
        'admin-create-user',
        body: {
          'full_name': name,
          'phone': phone,
          'password': password,
          'role': _newRole,
        },
      );

      if (response.status < 200 || response.status >= 300) {
        final data = response.data;
        throw Exception(data is Map ? data['error'] ?? 'User তৈরি হয়নি।' : 'User তৈরি হয়নি।');
      }

      if (!mounted) return;
      Navigator.of(context).pop();
      _nameController.clear();
      _phoneController.clear();
      _passwordController.clear();
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('নতুন User সফলভাবে তৈরি হয়েছে।')),
      );
      await _loadUsers();
    } catch (e) {
      if (!mounted) return;
      setState(() => _error = e.toString().replaceFirst('Exception: ', ''));
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  void _showAddUserDialog() {
    _error = null;
    _newRole = 'staff';
    showDialog<void>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (context, setDialogState) => AlertDialog(
          title: const Text('নতুন User যোগ করুন'),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextField(
                  controller: _nameController,
                  textCapitalization: TextCapitalization.words,
                  decoration: const InputDecoration(labelText: 'সম্পূর্ণ নাম'),
                ),
                TextField(
                  controller: _phoneController,
                  keyboardType: TextInputType.phone,
                  decoration: const InputDecoration(labelText: 'মোবাইল নম্বর'),
                ),
                TextField(
                  controller: _passwordController,
                  obscureText: true,
                  decoration: const InputDecoration(labelText: 'Password (কমপক্ষে ৮ অক্ষর)'),
                ),
                const SizedBox(height: 12),
                DropdownButtonFormField<String>(
                  value: _newRole,
                  decoration: const InputDecoration(labelText: 'User Role'),
                  items: const [
                    DropdownMenuItem(value: 'staff', child: Text('Staff')),
                    DropdownMenuItem(value: 'user', child: Text('User')),
                    DropdownMenuItem(value: 'admin', child: Text('Admin')),
                  ],
                  onChanged: (value) {
                    if (value != null) setDialogState(() => _newRole = value);
                  },
                ),
                if (_error != null)
                  Padding(
                    padding: const EdgeInsets.only(top: 10),
                    child: Text(_error!, style: const TextStyle(color: Colors.red)),
                  ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: _saving ? null : () => Navigator.pop(dialogContext),
              child: const Text('বাতিল'),
            ),
            FilledButton(
              onPressed: _saving ? null : _createUser,
              child: _saving
                  ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2))
                  : const Text('User তৈরি করুন'),
            ),
          ],
        ),
      ),
    );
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
      floatingActionButton: FloatingActionButton.extended(
        onPressed: _showAddUserDialog,
        icon: const Icon(Icons.person_add_alt_1_rounded),
        label: const Text('নতুন User'),
      ),
      body: RefreshIndicator(
        onRefresh: _loadUsers,
        child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 90),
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
            if (_error != null && !_loading)
              Padding(
                padding: const EdgeInsets.all(12),
                child: Text(_error!, style: const TextStyle(color: Colors.red)),
              ),
            if (_loading)
              const Padding(
                padding: EdgeInsets.all(30),
                child: Center(child: CircularProgressIndicator()),
              )
            else if (_users.isEmpty)
              const Padding(
                padding: EdgeInsets.all(24),
                child: Center(child: Text('কোনো ব্যবহারকারী পাওয়া যায়নি।')),
              )
            else
              ..._users.map((user) {
                final active = user['is_active'] == true;
                final name = (user['full_name'] ?? 'নাম নেই').toString();
                return Card(
                  margin: const EdgeInsets.only(bottom: 10),
                  child: ListTile(
                    leading: CircleAvatar(
                      backgroundColor: const Color(0xFFE0F2F1),
                      child: Text(
                        name.isNotEmpty ? name[0].toUpperCase() : 'U',
                        style: const TextStyle(color: Color(0xFF087F8C), fontWeight: FontWeight.bold),
                      ),
                    ),
                    title: Text(name),
                    subtitle: Text('${user['phone'] ?? 'মোবাইল নেই'} • Role: ${user['role'] ?? 'user'}'),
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
