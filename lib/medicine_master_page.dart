Future<void> _search() async {
  final term = _searchController.text.trim();

  if (term.isEmpty) {
    setState(() {
      _results = [];
      _error = 'ওষুধ, জেনেরিক অথবা কোম্পানির নাম লিখুন।';
    });
    return;
  }

  setState(() {
    _loading = true;
    _error = null;
    _results = [];
  });

  try {
    dynamic request = Supabase.instance.client
        .from('medicine_master')
        .select(
          'id, brand_name, generic_name, strength, dosage_form, '
          'registration_number, barcode, pack_label, units_per_pack, '
          'unit_mrp, pack_mrp, description, therapeutic_system, use_for, '
          'pharma_companies(name)',
        );

    if (_mode == 'brand') {
      request = request.ilike('brand_name', '%$term%');
    } else if (_mode == 'generic') {
      request = request.ilike('generic_name', '%$term%');
    } else {
      request = request.ilike('pharma_companies.name', '%$term%');
    }

    final response = await request
        .eq('is_active', true)
        .order('brand_name')
        .limit(100);

    if (!mounted) return;

    setState(() {
      _results = List<Map<String, dynamic>>.from(response);
    });

    if (_results.isEmpty) {
      setState(() => _error = 'কোনো মিল পাওয়া যায়নি।');
    }
  } catch (e) {
    if (!mounted) return;
    setState(() {
      _error =
          'Medicine Master Database পাওয়া যাচ্ছে না। SQL migration Run হয়েছে কি না যাচাই করুন।';
    });
  } finally {
    if (mounted) {
      setState(() => _loading = false);
    }
  }
}