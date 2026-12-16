
Future<void> _login() async {
  if (_phoneController.text.trim().isEmpty ||
      _passwordController.text.isEmpty) {
    setState(() => _error = 'মোবাইল নম্বর ও পাসওয়ার্ড লিখুন।');
    return;
  }

  setState(() {
    _loading = true;
    _error = null;
  });

  try {
    final client = Supabase.instance.client;

    final response = await client.functions.invoke(
      'mobile-login',
      body: {
        'phone': _normalizePhone(_phoneController.text),
        'password': _passwordController.text,
      },
    );

    final result = Map<String, dynamic>.from(response.data as Map);
    final refreshToken = result['refresh_token'];

    if (refreshToken == null || refreshToken.toString().isEmpty) {
      throw Exception('লগইন সেশন পাওয়া যায়নি।');
    }

    await client.auth.setSession(refreshToken.toString());
  } catch (e) {
    if (mounted) {
      setState(() {
        _error = 'লগইন ব্যর্থ হয়েছে। মোবাইল নম্বর ও পাসওয়ার্ড পরীক্ষা করুন।';
      });
    }
  } finally {
    if (mounted) {
      setState(() => _loading = false);
    }
  }
}
