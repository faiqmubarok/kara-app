import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../helpers/thousand_separator_formatter.dart';
import '../../models/category.dart';
import '../../models/product.dart';
import '../../models/promo.dart';
import '../../services/category_service.dart';
import '../../services/product_service.dart';
import '../../services/promo_service.dart';
import '../../theme/app_theme.dart';
import '../../widgets/app_button.dart';
import '../../widgets/app_skeleton.dart';
import '../../widgets/app_text_field.dart';
import '../../widgets/product_item_card.dart';

class PromoFormScreen extends StatefulWidget {
  final Promo? promo;
  final void Function(Promo) onSaved;
  final void Function(String id)? onDeleted;

  const PromoFormScreen({super.key, this.promo, required this.onSaved, this.onDeleted});

  @override
  State<PromoFormScreen> createState() => _PromoFormScreenState();
}

class _PromoFormScreenState extends State<PromoFormScreen> {
  final _nameCtrl = TextEditingController();
  final _descCtrl = TextEditingController();
  final _percentCtrl = TextEditingController();
  final _fixedCtrl = TextEditingController();
  final _maxDiscountCtrl = TextEditingController();
  final _minSubtotalCtrl = TextEditingController();
  final _maxUsageCtrl = TextEditingController();

  PromoDiscountType _discountType = PromoDiscountType.percent;
  DateTime? _validFrom;
  DateTime? _validUntil;
  bool _requireAllProducts = false;

  /// Sumber kebenaran: SEMUA produk yang tercentang (termasuk yang masuk via kategori).
  List<String> _selectedProductIds = [];

  /// Kategori yang tercentang penuh.
  List<String> _selectedCategoryIds = [];

  List<Product> _products = [];
  List<Category> _categories = [];
  bool _loadingRefs = true;
  bool _refsFailed = false;
  bool _saving = false;

  bool get _isEdit => widget.promo != null;

  // ── Scope helpers ─────────────────────────────────────────────────────────

  List<Product> _productsOf(String categoryId) =>
      _products.where((p) => p.categoryId == categoryId).toList();

  /// Kategori dianggap "penuh" kalau semua produknya tercentang
  /// (atau kategori kosong yang memang dipilih).
  bool _isCategoryFull(Category c) {
    final ps = _productsOf(c.id);
    if (ps.isEmpty) return _selectedCategoryIds.contains(c.id);
    return ps.every((p) => _selectedProductIds.contains(p.id));
  }

  /// Rapikan state: kategori terpilih -> semua produknya ikut,
  /// lalu hitung ulang kategori penuh dari produk yang tercentang.
  void _normalizeSelection() {
    final ids = <String>{..._selectedProductIds};
    for (final cId in _selectedCategoryIds) {
      ids.addAll(_productsOf(cId).map((p) => p.id));
    }
    // buang produk yang sudah tidak ada
    final valid = _products.map((p) => p.id).toSet();
    ids.removeWhere((id) => !valid.contains(id));
    _selectedProductIds = ids.toList();

    final emptySelected = _selectedCategoryIds.where((cId) => _productsOf(cId).isEmpty).toSet();
    _selectedCategoryIds = _categories
        .where((c) {
          final ps = _productsOf(c.id);
          if (ps.isEmpty) return emptySelected.contains(c.id);
          return ps.every((p) => ids.contains(p.id));
        })
        .map((c) => c.id)
        .toList();
  }

  int get _totalSelectedCount => _selectedProductIds.length;

  bool get _hasScope => _selectedProductIds.isNotEmpty || _selectedCategoryIds.isNotEmpty;

  /// Ringkasan teks "berlaku untuk".
  String get _scopeSummary {
    if (!_hasScope) return 'Semua produk';

    final parts = <String>[];
    final coveredByCategory = <String>{};

    for (final c in _categories) {
      if (!_isCategoryFull(c)) continue;
      final ps = _productsOf(c.id);
      if (ps.isEmpty) continue;
      coveredByCategory.addAll(ps.map((p) => p.id));
      parts.add('${c.name} (${ps.length} produk)');
    }

    for (final p in _products) {
      if (_selectedProductIds.contains(p.id) && !coveredByCategory.contains(p.id)) {
        parts.add(p.name);
      }
    }

    if (parts.isEmpty) return 'Semua produk';
    return parts.join(', ');
  }

  // ── Init ──────────────────────────────────────────────────────────────────

  @override
  void initState() {
    super.initState();
    _loadRefs();
    final p = widget.promo;
    if (p != null) {
      _nameCtrl.text = p.name;
      _descCtrl.text = p.description;
      if (p.discountType == PromoDiscountType.fixed) {
        _fixedCtrl.text = formatRupiahInput(p.discountValue);
      } else {
        _percentCtrl.text = p.discountValue.toStringAsFixed(0);
      }
      _maxDiscountCtrl.text = p.maxDiscount != null ? formatRupiahInput(p.maxDiscount!) : '';
      _minSubtotalCtrl.text = p.minSubtotal > 0 ? formatRupiahInput(p.minSubtotal) : '';
      _maxUsageCtrl.text = p.maxUsage?.toString() ?? '';
      _discountType = p.discountType;
      _validFrom = p.validFrom;
      _validUntil = p.validUntil;
      _selectedProductIds = List.from(p.scope.productIds);
      _selectedCategoryIds = List.from(p.scope.categoryIds);
      _requireAllProducts = p.scope.requireAllProducts;
    }
  }

  @override
  void dispose() {
    _nameCtrl.dispose();
    _descCtrl.dispose();
    _percentCtrl.dispose();
    _fixedCtrl.dispose();
    _maxDiscountCtrl.dispose();
    _minSubtotalCtrl.dispose();
    _maxUsageCtrl.dispose();
    super.dispose();
  }

  Future<void> _loadRefs() async {
    if (!_loadingRefs) setState(() => _loadingRefs = true);
    try {
      final results = await Future.wait([ProductService.fetchAll(), CategoryService.fetchAll()]);
      if (mounted) {
        setState(() {
          _products = results[0] as List<Product>;
          _categories = results[1] as List<Category>;
          _normalizeSelection();
          _refsFailed = false;
        });
      }
    } catch (_) {
      if (mounted) setState(() => _refsFailed = true);
    } finally {
      if (mounted) setState(() => _loadingRefs = false);
    }
  }

  // ── Date picker ───────────────────────────────────────────────────────────

  Future<void> _pickDate({required bool isFrom}) async {
    final initial = isFrom
        ? (_validFrom ?? DateTime.now())
        : (_validUntil ?? DateTime.now().add(const Duration(days: 30)));

    final picked = await showDatePicker(
      context: context,
      initialDate: initial,
      firstDate: DateTime(2024),
      lastDate: DateTime(2030),
      builder: (ctx, child) => Theme(
        data: Theme.of(ctx).copyWith(
          colorScheme: const ColorScheme.light(primary: AppColors.primary, onPrimary: Colors.white),
        ),
        child: child!,
      ),
    );
    if (picked == null) return;
    setState(() {
      if (isFrom) {
        _validFrom = picked;
      } else {
        _validUntil = DateTime(picked.year, picked.month, picked.day, 23, 59, 59);
      }
    });
  }

  // ── Scope picker bottom sheet ─────────────────────────────────────────────

  void _openScopePicker() {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => _ScopePickerSheet(
        products: _products,
        categories: _categories,
        selectedProductIds: List.from(_selectedProductIds),
        selectedCategoryIds: List.from(_selectedCategoryIds),
        requireAllProducts: _requireAllProducts,
        onConfirm: (productIds, categoryIds, requireAll) {
          setState(() {
            _selectedProductIds = productIds;
            _selectedCategoryIds = categoryIds;
            _requireAllProducts = productIds.length >= 2 ? requireAll : false;
            _normalizeSelection();
          });
        },
      ),
    );
  }

  // ── Save ──────────────────────────────────────────────────────────────────

  Future<void> _save() async {
    final name = _nameCtrl.text.trim();
    final value = _discountType == PromoDiscountType.fixed
        ? parseRupiahInput(_fixedCtrl.text)
        : double.tryParse(_percentCtrl.text);

    if (name.isEmpty || value == null || value <= 0) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Nama promo dan nilai diskon wajib diisi'),
          behavior: SnackBarBehavior.floating,
        ),
      );
      return;
    }

    setState(() => _saving = true);
    try {
      final promo = Promo(
        id: widget.promo?.id ?? '',
        name: name,
        description: _descCtrl.text.trim(),
        discountType: _discountType,
        discountValue: value,
        maxDiscount: parseRupiahInput(_maxDiscountCtrl.text),
        minSubtotal: parseRupiahInput(_minSubtotalCtrl.text) ?? 0,
        scope: PromoScope(
          productIds: _selectedProductIds,
          categoryIds: _selectedCategoryIds,
          requireAllProducts: _selectedProductIds.length >= 2 ? _requireAllProducts : false,
        ),
        validFrom: _validFrom,
        validUntil: _validUntil,
        maxUsage: _maxUsageCtrl.text.isNotEmpty ? int.tryParse(_maxUsageCtrl.text) : null,
        usageCount: widget.promo?.usageCount ?? 0,
      );

      final saved = _isEdit ? await PromoService.update(promo) : await PromoService.create(promo);
      if (!mounted) return;
      widget.onSaved(saved);
      Navigator.pop(context);
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Gagal menyimpan: ${e.toString()}'),
          backgroundColor: const Color(0xFFB91C1C),
          behavior: SnackBarBehavior.floating,
        ),
      );
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  void _confirmDelete() {
    showDialog(
      context: context,
      builder: (dialogCtx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        backgroundColor: AppColors.card,
        title: const Text(
          'Hapus Promo',
          style: TextStyle(fontSize: 17, fontWeight: FontWeight.w600),
        ),
        content: Text(
          'Yakin ingin menghapus "${_nameCtrl.text.trim()}"?',
          style: const TextStyle(fontSize: 14, color: AppColors.subtle),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogCtx),
            child: const Text('Batal', style: TextStyle(color: AppColors.subtle)),
          ),
          TextButton(
            onPressed: () async {
              Navigator.pop(dialogCtx);
              try {
                await PromoService.softDelete(widget.promo!.id);
                if (!mounted) return;
                widget.onDeleted?.call(widget.promo!.id);
                Navigator.pop(context);
              } catch (_) {
                if (mounted) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(
                      content: Text('Gagal menghapus promo'),
                      backgroundColor: Color(0xFFB91C1C),
                      behavior: SnackBarBehavior.floating,
                    ),
                  );
                }
              }
            },
            child: const Text(
              'Hapus',
              style: TextStyle(color: Color(0xFFB91C1C), fontWeight: FontWeight.w600),
            ),
          ),
        ],
      ),
    );
  }

  // ── Build ─────────────────────────────────────────────────────────────────

  @override
  Widget build(BuildContext context) {
    final showCombo = _requireAllProducts && _selectedProductIds.length >= 2;
    final isPercent = _discountType == PromoDiscountType.percent;

    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(
        backgroundColor: AppColors.background,
        elevation: 0,
        surfaceTintColor: Colors.transparent,
        leading: IconButton(
          onPressed: () => Navigator.pop(context),
          icon: const Icon(Icons.arrow_back_ios_new_rounded, color: AppColors.primary, size: 20),
        ),
        title: Text(
          _isEdit ? 'Edit Promo' : 'Tambah Promo',
          style: const TextStyle(
            color: AppColors.primary,
            fontSize: 17,
            fontWeight: FontWeight.w600,
          ),
        ),
        centerTitle: true,
      ),
      body: Column(
        children: [
          Expanded(
            child: SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(20, 16, 20, 20),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  // ── Info Dasar ───────────────────────────────────
                  _sectionLabel('Informasi Promo'),
                  const SizedBox(height: 12),
                  AppTextField(
                    label: 'Nama Promo',
                    hint: 'cth. Diskon Akhir Tahun',
                    controller: _nameCtrl,
                    textInputAction: TextInputAction.next,
                  ),
                  const SizedBox(height: 12),
                  AppTextField(
                    label: 'Deskripsi (opsional)',
                    hint: 'Keterangan singkat promo',
                    controller: _descCtrl,
                    maxLines: 2,
                    textInputAction: TextInputAction.next,
                  ),

                  const SizedBox(height: 24),

                  // ── Jenis Diskon ─────────────────────────────────
                  _sectionLabel('Jenis Diskon'),
                  const SizedBox(height: 12),
                  Row(
                    children: [
                      Expanded(
                        child: _Chip(
                          label: 'Persen (%)',
                          selected: isPercent,
                          onTap: () => setState(() => _discountType = PromoDiscountType.percent),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: _Chip(
                          label: 'Nominal (Rp)',
                          selected: !isPercent,
                          onTap: () => setState(() => _discountType = PromoDiscountType.fixed),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  AppTextField(
                    label: isPercent ? 'Besar Diskon (%)' : 'Nominal Diskon',
                    hint: isPercent ? 'cth. 10' : 'cth. 15.000',
                    controller: isPercent ? _percentCtrl : _fixedCtrl,
                    suffixIcon: isPercent
                        ? const Text('%', style: TextStyle(fontWeight: FontWeight.w600))
                        : null,
                    prefixText: isPercent ? null : 'Rp ',
                    keyboardType: TextInputType.number,
                    inputFormatters: isPercent
                        ? [FilteringTextInputFormatter.digitsOnly]
                        : rupiahInputFormatters,
                  ),
                  if (isPercent) ...[
                    const SizedBox(height: 12),
                    AppTextField(
                      label: 'Maks. Potongan (opsional)',
                      hint: 'cth. 25.000',
                      controller: _maxDiscountCtrl,
                      prefixText: 'Rp ',
                      keyboardType: TextInputType.number,
                      inputFormatters: rupiahInputFormatters,
                    ),
                  ],

                  const SizedBox(height: 24),

                  // ── Syarat ───────────────────────────────────────
                  _sectionLabel('Syarat Berlaku'),
                  const SizedBox(height: 12),
                  AppTextField(
                    label: 'Min. Belanja (opsional)',
                    hint: 'Tidak ada minimum',
                    controller: _minSubtotalCtrl,
                    prefixText: 'Rp ',
                    keyboardType: TextInputType.number,
                    inputFormatters: rupiahInputFormatters,
                  ),
                  const SizedBox(height: 12),
                  AppTextField(
                    label: 'Maks. Pemakaian (opsional)',
                    hint: 'Tidak terbatas',
                    controller: _maxUsageCtrl,
                    keyboardType: TextInputType.number,
                    inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                  ),

                  const SizedBox(height: 24),

                  // ── Masa Berlaku ─────────────────────────────────
                  _sectionLabel('Masa Berlaku'),
                  const SizedBox(height: 12),
                  _DateField(
                    label: 'Mulai (opsional)',
                    date: _validFrom,
                    onTap: () => _pickDate(isFrom: true),
                    onClear: () => setState(() => _validFrom = null),
                  ),
                  const SizedBox(height: 12),
                  _DateField(
                    label: 'Berakhir (opsional)',
                    date: _validUntil,
                    onTap: () => _pickDate(isFrom: false),
                    onClear: () => setState(() => _validUntil = null),
                  ),

                  const SizedBox(height: 24),

                  // ── Berlaku Untuk ────────────────────────────────
                  _sectionLabel('Berlaku Untuk'),
                  const SizedBox(height: 12),

                  GestureDetector(
                    onTap: _loadingRefs
                        ? null
                        : _refsFailed
                        ? _loadRefs
                        : _openScopePicker,
                    child: Container(
                      padding: const EdgeInsets.all(16),
                      decoration: BoxDecoration(
                        color: AppColors.card,
                        borderRadius: BorderRadius.circular(14),
                        border: Border.all(color: _hasScope ? AppColors.primary : AppColors.border),
                      ),
                      child: Row(
                        children: [
                          Icon(
                            Icons.inventory_2_outlined,
                            size: 20,
                            color: _hasScope ? AppColors.primary : AppColors.subtle,
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: _loadingRefs
                                ? const AppSkeleton(
                                    label: 'Memuat produk dan kategori',
                                    child: SkeletonLine(0.7, height: 15),
                                  )
                                : _refsFailed
                                ? const Text('Produk gagal dimuat. Coba lagi')
                                : Column(
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        _scopeSummary,
                                        style: const TextStyle(
                                          fontSize: 14,
                                          fontWeight: FontWeight.w500,
                                          color: AppColors.onBackground,
                                        ),
                                        maxLines: 2,
                                        overflow: TextOverflow.ellipsis,
                                      ),
                                      if (_hasScope) ...[
                                        const SizedBox(height: 2),
                                        Text(
                                          showCombo
                                              ? '$_totalSelectedCount produk dipilih • wajib semua ada di keranjang'
                                              : '$_totalSelectedCount produk dipilih',
                                          style: const TextStyle(
                                            fontSize: 12,
                                            color: AppColors.subtle,
                                          ),
                                        ),
                                      ],
                                    ],
                                  ),
                          ),
                          const Icon(
                            Icons.arrow_forward_ios_rounded,
                            size: 14,
                            color: AppColors.border,
                          ),
                        ],
                      ),
                    ),
                  ),

                  const SizedBox(height: 32),
                ],
              ),
            ),
          ),

          // ── Bottom buttons ───────────────────────────────────────
          Container(
            color: AppColors.background,
            padding: const EdgeInsets.fromLTRB(20, 8, 20, 24),
            child: Column(
              children: [
                AppButton(
                  label: _isEdit ? 'Simpan Perubahan' : 'Tambah Promo',
                  isLoading: _saving,
                  onPressed: _saving ? null : _save,
                ),
                if (_isEdit) ...[
                  const SizedBox(height: 10),
                  AppButton(
                    label: 'Hapus Promo',
                    prefixIcon: Icons.delete_outline_rounded,
                    variant: AppButtonVariant.danger,
                    onPressed: _saving ? null : _confirmDelete,
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _sectionLabel(String text) => Text(
    text,
    style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700, color: AppColors.primary),
  );
}

// ─── Scope Picker Sheet ───────────────────────────────────────────────────────

class _ScopePickerSheet extends StatefulWidget {
  final List<Product> products;
  final List<Category> categories;
  final List<String> selectedProductIds;
  final List<String> selectedCategoryIds;
  final bool requireAllProducts;
  final void Function(List<String> productIds, List<String> categoryIds, bool requireAll) onConfirm;

  const _ScopePickerSheet({
    required this.products,
    required this.categories,
    required this.selectedProductIds,
    required this.selectedCategoryIds,
    required this.requireAllProducts,
    required this.onConfirm,
  });

  @override
  State<_ScopePickerSheet> createState() => _ScopePickerSheetState();
}

class _ScopePickerSheetState extends State<_ScopePickerSheet> {
  late Set<String> _productIds;
  late Set<String> _categoryIds;
  late bool _requireAll;

  @override
  void initState() {
    super.initState();
    _productIds = {...widget.selectedProductIds};
    _categoryIds = {...widget.selectedCategoryIds};
    _requireAll = widget.requireAllProducts;

    // Kategori yang dipilih -> semua produknya ikut tercentang
    for (final cId in _categoryIds) {
      _productIds.addAll(_productsOf(cId).map((p) => p.id));
    }
    // Hitung ulang kategori penuh dari produk
    for (final c in widget.categories) {
      _syncCategory(c.id);
    }
  }

  List<Product> _productsOf(String categoryId) =>
      widget.products.where((p) => p.categoryId == categoryId).toList();

  /// 0 = kosong, 1 = sebagian, 2 = penuh
  int _categoryState(Category c) {
    final ps = _productsOf(c.id);
    if (ps.isEmpty) return _categoryIds.contains(c.id) ? 2 : 0;
    final count = ps.where((p) => _productIds.contains(p.id)).length;
    if (count == 0) return 0;
    if (count == ps.length) return 2;
    return 1;
  }

  void _syncCategory(String? categoryId) {
    if (categoryId == null) return;
    final ps = _productsOf(categoryId);
    if (ps.isEmpty) return;
    if (ps.every((p) => _productIds.contains(p.id))) {
      _categoryIds.add(categoryId);
    } else {
      _categoryIds.remove(categoryId);
    }
  }

  void _toggleCategory(Category cat) {
    final ids = _productsOf(cat.id).map((p) => p.id);
    final isFull = _categoryState(cat) == 2;
    setState(() {
      if (isFull) {
        _categoryIds.remove(cat.id);
        _productIds.removeAll(ids);
      } else {
        _categoryIds.add(cat.id);
        _productIds.addAll(ids);
      }
      if (_productIds.length < 2) _requireAll = false;
    });
  }

  void _toggleProduct(Product p) {
    setState(() {
      if (_productIds.contains(p.id)) {
        _productIds.remove(p.id);
      } else {
        _productIds.add(p.id);
      }
      _syncCategory(p.categoryId);
      if (_productIds.length < 2) _requireAll = false;
    });
  }

  @override
  Widget build(BuildContext context) {
    final media = MediaQuery.of(context);
    final bottom = media.viewInsets.bottom;
    final canRequireAll = _productIds.length >= 2;
    final noCat = widget.products.where((p) => p.categoryId == null).toList();

    return ConstrainedBox(
      constraints: BoxConstraints(maxHeight: media.size.height * 0.9),
      child: Container(
        decoration: const BoxDecoration(
          color: AppColors.background,
          borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
        ),
        padding: EdgeInsets.only(bottom: 24 + bottom),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            // Handle
            Padding(
              padding: const EdgeInsets.only(top: 14, bottom: 4),
              child: Center(
                child: Container(
                  width: 40,
                  height: 4,
                  decoration: BoxDecoration(
                    color: AppColors.border,
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
              ),
            ),

            // Header
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 12, 20, 0),
              child: Row(
                children: [
                  const Expanded(
                    child: Text(
                      'Berlaku Untuk',
                      style: TextStyle(fontSize: 17, fontWeight: FontWeight.w700),
                    ),
                  ),
                  if (_productIds.isNotEmpty || _categoryIds.isNotEmpty)
                    TextButton(
                      onPressed: () => setState(() {
                        _productIds.clear();
                        _categoryIds.clear();
                        _requireAll = false;
                      }),
                      style: TextButton.styleFrom(
                        padding: EdgeInsets.zero,
                        minimumSize: Size.zero,
                        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                      ),
                      child: const Text(
                        'Reset',
                        style: TextStyle(fontSize: 14, color: AppColors.subtle),
                      ),
                    ),
                ],
              ),
            ),

            // ── Syarat kombinasi (toggle, paling atas di modal) ──
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 12, 20, 0),
              child: Container(
                padding: const EdgeInsets.fromLTRB(14, 10, 8, 10),
                decoration: BoxDecoration(
                  color: AppColors.card,
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(
                    color: _requireAll && canRequireAll ? AppColors.primary : AppColors.border,
                  ),
                ),
                child: Row(
                  children: [
                    Expanded(
                      child: Opacity(
                        opacity: canRequireAll ? 1 : 0.5,
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const Text(
                              'Semua produk yang dipilih harus ada di keranjang',
                              style: TextStyle(
                                fontSize: 13,
                                fontWeight: FontWeight.w600,
                                color: AppColors.onBackground,
                                height: 1.3,
                              ),
                            ),
                            const SizedBox(height: 2),
                            Text(
                              canRequireAll
                                  ? 'Syarat kombinasi'
                                  : 'Pilih minimal 2 produk untuk mengaktifkan',
                              style: const TextStyle(fontSize: 12, color: AppColors.subtle),
                            ),
                          ],
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Switch.adaptive(
                      value: _requireAll && canRequireAll,
                      activeColor: AppColors.primary,
                      onChanged: canRequireAll ? (v) => setState(() => _requireAll = v) : null,
                    ),
                  ],
                ),
              ),
            ),

            Flexible(
              child: SingleChildScrollView(
                padding: const EdgeInsets.fromLTRB(20, 16, 20, 0),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    // ── Kategori + produknya ──
                    ...widget.categories.map((cat) {
                      final catProducts = _productsOf(cat.id);
                      final state = _categoryState(cat);
                      final selCount = catProducts.where((p) => _productIds.contains(p.id)).length;

                      return Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          _CategoryHeaderRow(
                            name: cat.name,
                            state: state,
                            countText: catProducts.isEmpty
                                ? 'Belum ada produk'
                                : '$selCount/${catProducts.length} produk',
                            onTap: () => _toggleCategory(cat),
                          ),
                          const SizedBox(height: 8),
                          ...catProducts.map(
                            (p) => _ProductPickerRow(
                              product: p,
                              selected: _productIds.contains(p.id),
                              onTap: () => _toggleProduct(p),
                            ),
                          ),
                          const SizedBox(height: 12),
                        ],
                      );
                    }),

                    // ── Produk tanpa kategori ──
                    if (noCat.isNotEmpty)
                      Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Text(
                            'Produk Lainnya',
                            style: TextStyle(
                              fontSize: 14,
                              fontWeight: FontWeight.w700,
                              color: AppColors.primary,
                            ),
                          ),
                          const SizedBox(height: 8),
                          ...noCat.map(
                            (p) => _ProductPickerRow(
                              product: p,
                              selected: _productIds.contains(p.id),
                              onTap: () => _toggleProduct(p),
                            ),
                          ),
                          const SizedBox(height: 12),
                        ],
                      ),
                  ],
                ),
              ),
            ),

            // Confirm
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 12, 20, 0),
              child: AppButton(
                label: _productIds.isEmpty && _categoryIds.isEmpty
                    ? 'Berlaku Semua Produk'
                    : 'Pilih ${_productIds.length} Produk',
                onPressed: () {
                  widget.onConfirm(
                    _productIds.toList(),
                    _categoryIds.toList(),
                    _productIds.length >= 2 ? _requireAll : false,
                  );
                  Navigator.pop(context);
                },
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// ─── Checkbox (0 = kosong, 1 = sebagian, 2 = penuh) ───────────────────────────

class _PickerCheckbox extends StatelessWidget {
  final int state;

  const _PickerCheckbox({required this.state});

  @override
  Widget build(BuildContext context) {
    final active = state > 0;

    return AnimatedContainer(
      duration: const Duration(milliseconds: 150),
      width: 22,
      height: 22,
      decoration: BoxDecoration(
        color: active ? AppColors.primary : Colors.transparent,
        borderRadius: BorderRadius.circular(6),
        border: Border.all(color: active ? AppColors.primary : AppColors.border, width: 1.5),
      ),
      child: state == 2
          ? const Icon(Icons.check, color: Colors.white, size: 14)
          : state == 1
          ? const Icon(Icons.remove, color: Colors.white, size: 14)
          : null,
    );
  }
}

// ─── Category Header Row ──────────────────────────────────────────────────────

class _CategoryHeaderRow extends StatelessWidget {
  final String name;
  final int state;
  final String countText;
  final VoidCallback onTap;

  const _CategoryHeaderRow({
    required this.name,
    required this.state,
    required this.countText,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 4),
        child: Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    name,
                    style: const TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w700,
                      color: AppColors.primary,
                    ),
                    overflow: TextOverflow.ellipsis,
                  ),
                  Text(countText, style: const TextStyle(fontSize: 12, color: AppColors.subtle)),
                ],
              ),
            ),
            const SizedBox(width: 10),
            _PickerCheckbox(state: state),
          ],
        ),
      ),
    );
  }
}

// ─── Product Picker Row ───────────────────────────────────────────────────────

class _ProductPickerRow extends StatelessWidget {
  final Product product;
  final bool selected;
  final VoidCallback onTap;

  const _ProductPickerRow({required this.product, required this.selected, required this.onTap});

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        margin: const EdgeInsets.only(bottom: 8),
        padding: const EdgeInsets.all(10),
        decoration: BoxDecoration(
          color: selected ? const Color(0xFFF0F4FF) : AppColors.card,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(
            color: selected ? AppColors.primary : AppColors.border,
            width: selected ? 1.5 : 1,
          ),
        ),
        child: Row(
          children: [
            _ProductThumbnail(product: product),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    product.name,
                    style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w500),
                    overflow: TextOverflow.ellipsis,
                  ),
                  Text(
                    formatIdr(product.price),
                    style: const TextStyle(fontSize: 12, color: AppColors.subtle),
                  ),
                ],
              ),
            ),
            _PickerCheckbox(state: selected ? 2 : 0),
          ],
        ),
      ),
    );
  }
}

// ─── Chip ─────────────────────────────────────────────────────────────────────

class _Chip extends StatelessWidget {
  final String label;
  final bool selected;
  final VoidCallback onTap;

  const _Chip({required this.label, required this.selected, required this.onTap});

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 140),
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: selected ? AppColors.primary : AppColors.card,
          borderRadius: BorderRadius.circular(10),
          border: Border.all(color: selected ? AppColors.primary : AppColors.border),
        ),
        child: Text(
          label,
          style: TextStyle(
            fontSize: 13,
            fontWeight: selected ? FontWeight.w600 : FontWeight.w400,
            color: selected ? Colors.white : AppColors.onBackground,
          ),
        ),
      ),
    );
  }
}

// ─── Date field ───────────────────────────────────────────────────────────────

class _DateField extends StatelessWidget {
  final String label;
  final DateTime? date;
  final VoidCallback onTap;
  final VoidCallback onClear;

  const _DateField({required this.label, required this.onTap, required this.onClear, this.date});

  String get _text {
    if (date == null) return 'Pilih tanggal';
    return '${date!.day}/${date!.month}/${date!.year}';
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: const TextStyle(
            fontSize: 13,
            fontWeight: FontWeight.w600,
            color: AppColors.primary,
          ),
        ),
        const SizedBox(height: 6),
        GestureDetector(
          onTap: onTap,
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 15),
            decoration: BoxDecoration(
              color: AppColors.card,
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: date != null ? AppColors.primary : AppColors.border),
            ),
            child: Row(
              children: [
                Icon(
                  Icons.calendar_today_outlined,
                  size: 16,
                  color: date != null ? AppColors.primary : AppColors.subtle,
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    _text,
                    style: TextStyle(
                      fontSize: 14,
                      color: date != null ? AppColors.onBackground : AppColors.subtle,
                    ),
                  ),
                ),
                if (date != null)
                  GestureDetector(
                    onTap: onClear,
                    child: const Icon(Icons.close_rounded, size: 16, color: AppColors.subtle),
                  ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}

// ─── Product Thumbnail (mini) ─────────────────────────────────────────────────

const _kColors = [
  Color(0xFFE8F4FD),
  Color(0xFFFFF3E0),
  Color(0xFFE8F5E9),
  Color(0xFFFCE4EC),
  Color(0xFFEDE7F6),
  Color(0xFFE0F2F1),
];
const _kTextColors = [
  Color(0xFF1565C0),
  Color(0xFFE65100),
  Color(0xFF2E7D32),
  Color(0xFFC62828),
  Color(0xFF4527A0),
  Color(0xFF00695C),
];

class _ProductThumbnail extends StatelessWidget {
  final Product product;
  const _ProductThumbnail({required this.product});

  @override
  Widget build(BuildContext context) {
    final hasImage = product.imageUrl?.isNotEmpty == true;
    final idx = product.name.isNotEmpty ? product.name.codeUnitAt(0) % _kColors.length : 0;
    final initial = product.name.isNotEmpty ? product.name[0].toUpperCase() : '?';

    return ClipRRect(
      borderRadius: BorderRadius.circular(8),
      child: SizedBox(
        width: 40,
        height: 40,
        child: hasImage
            ? Image.network(
                product.imageUrl!,
                fit: BoxFit.cover,
                errorBuilder: (_, __, ___) => _fallback(idx, initial),
              )
            : _fallback(idx, initial),
      ),
    );
  }

  Widget _fallback(int idx, String initial) => Container(
    color: _kColors[idx],
    child: Center(
      child: Text(
        initial,
        style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700, color: _kTextColors[idx]),
      ),
    ),
  );
}
