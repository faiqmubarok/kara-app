import 'dart:async';

import 'package:flutter/material.dart';

import '../../models/category.dart';
import '../../models/product.dart';
import '../../models/product_badge.dart';
import '../../providers/cart_provider.dart';
import '../../providers/session_provider.dart';
import '../../services/category_service.dart';
import '../../services/product_service.dart';
import '../../services/product_badge_service.dart';
import '../../theme/app_theme.dart';
import '../../widgets/app_button.dart';
import '../../widgets/app_skeleton.dart';
import '../../widgets/app_text_field.dart';
import '../../widgets/product_item_card.dart';
import '../../widgets/product_picker_sheet.dart';
import 'product_form_screen.dart';
import '../transactions/widgets/report_section_card.dart';

typedef _ProductRow = ({Product product, List<ProductBadge> badges});

class ProductsScreen extends StatefulWidget {
  const ProductsScreen({super.key});

  @override
  State<ProductsScreen> createState() => _ProductsScreenState();
}

class _ProductsScreenState extends State<ProductsScreen> with WidgetsBindingObserver {
  List<Product> _products = [];
  List<Category> _categories = [];
  String? _selectedCategoryId;
  String _searchQuery = '';
  bool _loadingProducts = true;
  bool _loadingCategories = true;
  bool _loadFailed = false;
  ProductRanking? _ranking;
  Timer? _refreshTimer;
  int _badgeRequest = 0;

  // Controller dibuat sekali saja supaya teks tidak ter-reset saat rebuild.
  final TextEditingController _searchController = TextEditingController();

  bool get _isAdmin => SessionScope.of(context).user?.can('manage_products') ?? false;

  List<_ProductRow> get _filtered {
    // CategoryService sudah mengurutkan kategori berdasarkan `order`, sama seperti tab.
    final categoryIndex = {for (final (i, category) in _categories.indexed) category.id: i};
    final query = _searchQuery.toLowerCase();
    final now = ProductBadgeService.now;
    final items = <_ProductRow>[];
    for (final product in _products) {
      if (_selectedCategoryId != null && product.categoryId != _selectedCategoryId) continue;
      if (query.isNotEmpty &&
          !product.name.toLowerCase().contains(query) &&
          !product.description.toLowerCase().contains(query)) {
        continue;
      }
      items.add((product: product, badges: _ranking?.badgesFor(product, now) ?? const []));
    }

    int priority(List<ProductBadge> badges) {
      if (badges.contains(ProductBadge.bestSeller)) return 0;
      if (badges.contains(ProductBadge.newest)) return 1;
      return 2;
    }

    items.sort((a, b) {
      final categoryA = categoryIndex[a.product.categoryId] ?? _categories.length;
      final categoryB = categoryIndex[b.product.categoryId] ?? _categories.length;
      if (categoryA != categoryB) return categoryA.compareTo(categoryB);

      final byBadge = priority(a.badges).compareTo(priority(b.badges));
      if (byBadge != 0) return byBadge;
      if (a.badges.contains(ProductBadge.newest) && b.badges.contains(ProductBadge.newest)) {
        final byDate = b.product.createdAt!.compareTo(a.product.createdAt!);
        if (byDate != 0) return byDate;
      }
      final byName = a.product.name.toLowerCase().compareTo(b.product.name.toLowerCase());
      return byName != 0 ? byName : a.product.id.compareTo(b.product.id);
    });
    return items;
  }

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _loadAll();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _refreshTimer?.cancel();
    _searchController.dispose();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) _loadBadges(force: true);
    if (state == AppLifecycleState.paused) _refreshTimer?.cancel();
  }

  Future<void> _loadAll({bool force = false}) async {
    unawaited(_loadBadges(force: force));
    await Future.wait([_loadProducts(), _loadCategories()]);
  }

  Future<void> _loadBadges({bool force = false}) async {
    final request = ++_badgeRequest;
    _refreshTimer?.cancel();
    try {
      final data = await ProductBadgeService.fetch(force: force);
      if (!mounted || request != _badgeRequest) return;
      setState(() => _ranking = data);
      _scheduleRefresh();
    } catch (_) {
      if (!mounted || request != _badgeRequest) return;
      // Jangan menghambat penjualan atau mempertahankan peringkat kedaluwarsa.
      setState(() => _ranking = null);
      _refreshTimer = Timer(const Duration(minutes: 1), _loadBadges);
    }
  }

  void _scheduleRefresh() {
    final ranking = _ranking;
    if (ranking == null) return;
    _refreshTimer?.cancel();
    final delay = ranking.nextRefresh(_products, ProductBadgeService.now);
    _refreshTimer = Timer(delay, _loadBadges);
  }

  Future<void> _loadProducts() async {
    if (!mounted) return;
    setState(() {
      _loadingProducts = _products.isEmpty;
      _loadFailed = false;
    });
    try {
      final data = await ProductService.fetchAll();
      if (!mounted) return;
      setState(() => _products = data);
      _scheduleRefresh();
    } catch (_) {
      if (mounted) setState(() => _loadFailed = true);
    } finally {
      if (mounted) setState(() => _loadingProducts = false);
    }
  }

  Future<void> _loadCategories() async {
    if (!mounted) return;
    setState(() => _loadingCategories = _categories.isEmpty);
    try {
      final data = await CategoryService.fetchAll();
      if (mounted) setState(() => _categories = data);
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: const Text('Kategori gagal dimuat.'),
          action: SnackBarAction(label: 'Coba Lagi', onPressed: _loadCategories),
        ),
      );
    } finally {
      if (mounted) setState(() => _loadingCategories = false);
    }
  }

  // ── Navigation ────────────────────────────────────────────────────────────

  void _openAddProduct() {
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => ProductFormScreen(
          onSaved: (product) {
            setState(() => _products.insert(0, product));
            _loadBadges(force: true);
          },
        ),
      ),
    );
  }

  void _openEditProduct(Product product) {
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => ProductFormScreen(
          product: product,
          onSaved: (updated) {
            setState(() {
              final i = _products.indexWhere((p) => p.id == updated.id);
              if (i != -1) _products[i] = updated;
            });
            _loadBadges(force: true);
          },
          onDeleted: (id) {
            setState(() => _products.removeWhere((p) => p.id == id));
            _loadBadges(force: true);
          },
        ),
      ),
    );
  }

  void _openPickerSheet(Product product) {
    ProductPickerSheet.show(
      context,
      product: product,
      onAddToCart: (item) {
        CartScope.of(context).add(item);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('${product.name} ditambahkan ke keranjang'),
            duration: const Duration(seconds: 1),
            behavior: SnackBarBehavior.floating,
          ),
        );
      },
    );
  }

  // ── Build ─────────────────────────────────────────────────────────────────

  @override
  Widget build(BuildContext context) {
    final products = _filtered;
    return Scaffold(
      backgroundColor: AppColors.background,
      body: SafeArea(
        child: Stack(
          children: [
            Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // ── Header ──────────────────────────────────────────
                Padding(
                  padding: const EdgeInsets.fromLTRB(20, 20, 16, 0),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                const Icon(
                                  Icons.storefront_outlined,
                                  size: 14,
                                  color: AppColors.subtle,
                                ),
                                const SizedBox(width: 4),
                                Text(
                                  'Kara Coffee  ·  ${SessionScope.userOf(context)?.name ?? ''}',
                                  style: const TextStyle(fontSize: 12, color: AppColors.subtle),
                                ),
                              ],
                            ),
                            const SizedBox(height: 6),
                            const Text(
                              'Produk',
                              style: TextStyle(fontSize: 26, fontWeight: FontWeight.bold),
                            ),
                          ],
                        ),
                      ),
                      Stack(
                        clipBehavior: Clip.none,
                        children: [
                          Material(
                            color: AppColors.card,
                            borderRadius: BorderRadius.circular(14),
                            child: InkWell(
                              borderRadius: BorderRadius.circular(14),
                              onTap: () => Navigator.pushNamed(context, '/cart'),
                              child: const Padding(
                                padding: EdgeInsets.all(10),
                                child: Icon(Icons.shopping_cart_outlined, size: 24),
                              ),
                            ),
                          ),
                          if (CartScope.of(context).itemCount > 0)
                            Positioned(
                              right: -4,
                              top: -4,
                              child: Container(
                                padding: const EdgeInsets.all(4),
                                decoration: const BoxDecoration(
                                  color: Colors.red,
                                  shape: BoxShape.circle,
                                ),
                                constraints: const BoxConstraints(minWidth: 18, minHeight: 18),
                                child: Text(
                                  '${CartScope.of(context).itemCount}',
                                  style: const TextStyle(
                                    color: Colors.white,
                                    fontSize: 10,
                                    fontWeight: FontWeight.bold,
                                  ),
                                  textAlign: TextAlign.center,
                                ),
                              ),
                            ),
                        ],
                      ),
                    ],
                  ),
                ),

                const SizedBox(height: 16),

                // ── Search ───────────────────────────────────────────
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 20),
                  child: AppTextField(
                    label: '',
                    hint: 'Cari produk...',
                    controller: _searchController,
                    prefixIcon: const Icon(Icons.search, color: AppColors.subtle, size: 20),
                    onChanged: (v) => setState(() {
                      _searchQuery = v.trim();
                      // Saat mencari, otomatis pindah ke "Semua" supaya
                      // pencarian mencakup semua kategori.
                      if (_searchQuery.isNotEmpty) _selectedCategoryId = null;
                    }),
                  ),
                ),

                const SizedBox(height: 16),

                // ── Category tabs + manage ───────────────────────────
                SizedBox(
                  height: 36,
                  child: Row(
                    children: [
                      Expanded(
                        child: ListView(
                          scrollDirection: Axis.horizontal,
                          padding: const EdgeInsets.only(left: 20),
                          children: [
                            // "Semua" chip
                            _CategoryChip(
                              label: 'Semua',
                              active: _selectedCategoryId == null,
                              onTap: () => setState(() => _selectedCategoryId = null),
                            ),
                            if (_loadingCategories)
                              const SkeletonChips()
                            else
                              for (final c in _categories)
                                _CategoryChip(
                                  label: c.name,
                                  active: _selectedCategoryId == c.id,
                                  onTap: () => setState(() => _selectedCategoryId = c.id),
                                ),
                          ],
                        ),
                      ),
                      if (_isAdmin)
                        Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 12),
                          child: AppIconButton(
                            icon: Icons.tune_rounded,
                            variant: AppButtonVariant.outline,
                            size: AppButtonSize.sm,
                            onPressed: () async {
                              await Navigator.pushNamed(context, '/categories');
                              _loadCategories();
                            },
                          ),
                        ),
                    ],
                  ),
                ),

                const SizedBox(height: 16),

                // ── Product list ─────────────────────────────────────
                Expanded(
                  child: _loadingProducts
                      ? const SkeletonList(
                          label: 'Memuat produk',
                          tile: SkeletonTile(
                            leadingSize: 52,
                            trailing: SkeletonBlock(width: 48, height: 48, radius: 12),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              spacing: 9,
                              children: [
                                SkeletonLine(0.72, height: 15),
                                SkeletonLine(0.92, height: 11),
                                SkeletonLine(0.48, height: 14),
                              ],
                            ),
                          ),
                        )
                      : _loadFailed
                      ? ReportLoadState('Gagal memuat produk', onRetry: () => _loadAll(force: true))
                      : products.isEmpty
                      ? Center(
                          child: Column(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              const Icon(
                                Icons.inventory_2_outlined,
                                size: 60,
                                color: AppColors.border,
                              ),
                              const SizedBox(height: 12),
                              Text(
                                _products.isEmpty ? 'Belum ada produk' : 'Produk tidak ditemukan',
                                style: const TextStyle(fontSize: 15, color: AppColors.subtle),
                              ),
                            ],
                          ),
                        )
                      : RefreshIndicator(
                          onRefresh: () => _loadAll(force: true),
                          child: ListView.builder(
                            physics: const AlwaysScrollableScrollPhysics(),
                            padding: const EdgeInsets.fromLTRB(20, 0, 20, 100),
                            itemCount: products.length,
                            itemBuilder: (_, i) {
                              final (:product, :badges) = products[i];
                              return GestureDetector(
                                onTap: _isAdmin ? () => _openEditProduct(product) : null,
                                child: ProductItemCard(
                                  product: product,
                                  badges: badges,
                                  trailing: Tooltip(
                                    message: 'Tambah ${product.name}',
                                    child: AppIconButton(
                                      icon: Icons.add,
                                      variant: AppButtonVariant.primary,
                                      size: AppButtonSize.md,
                                      onPressed: () => _openPickerSheet(product),
                                    ),
                                  ),
                                ),
                              );
                            },
                          ),
                        ),
                ),
              ],
            ),

            // ── FAB (admin only) ─────────────────────────────────────
            if (_isAdmin)
              Positioned(
                right: 20,
                bottom: 16,
                child: GestureDetector(
                  onTap: _openAddProduct,
                  child: Container(
                    width: 56,
                    height: 56,
                    decoration: BoxDecoration(
                      color: AppColors.primary,
                      borderRadius: BorderRadius.circular(16),
                      boxShadow: [
                        BoxShadow(
                          color: AppColors.primary.withValues(alpha: 0.35),
                          blurRadius: 12,
                          offset: const Offset(0, 4),
                        ),
                      ],
                    ),
                    child: const Icon(Icons.add, color: Colors.white, size: 28),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

// ─── Category Chip ────────────────────────────────────────────────────────────

class _CategoryChip extends StatelessWidget {
  final String label;
  final bool active;
  final VoidCallback onTap;

  const _CategoryChip({required this.label, required this.active, required this.onTap});

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 160),
        margin: const EdgeInsets.only(right: 8),
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
        decoration: BoxDecoration(
          color: active ? AppColors.primary : AppColors.card,
          borderRadius: BorderRadius.circular(10),
          border: Border.all(color: active ? AppColors.primary : AppColors.border),
        ),
        child: Text(
          label,
          style: TextStyle(
            fontSize: 13,
            fontWeight: active ? FontWeight.w600 : FontWeight.w400,
            color: active ? Colors.white : AppColors.onBackground,
          ),
        ),
      ),
    );
  }
}
