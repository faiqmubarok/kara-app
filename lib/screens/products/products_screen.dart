import 'package:flutter/material.dart';

import '../../models/category.dart';
import '../../models/product.dart';
import '../../providers/cart_provider.dart';
import '../../providers/session_provider.dart';
import '../../services/category_service.dart';
import '../../services/product_service.dart';
import '../../theme/app_theme.dart';
import '../../widgets/app_button.dart';
import '../../widgets/app_text_field.dart';
import '../../widgets/product_item_card.dart';
import '../../widgets/product_picker_sheet.dart';
import 'product_form_screen.dart';

class ProductsScreen extends StatefulWidget {
  const ProductsScreen({super.key});

  @override
  State<ProductsScreen> createState() => _ProductsScreenState();
}

class _ProductsScreenState extends State<ProductsScreen> {
  List<Product> _products = [];
  List<Category> _categories = [];
  String? _selectedCategoryId;
  String _searchQuery = '';
  bool _loadingProducts = true;

  // Controller dibuat sekali saja supaya teks tidak ter-reset saat rebuild.
  final TextEditingController _searchController = TextEditingController();

  bool get _isAdmin => SessionScope.of(context).user?.can('manage_products') ?? false;

  List<Product> get _filtered {
    var list = _products;
    if (_selectedCategoryId != null) {
      list = list.where((p) => p.categoryId == _selectedCategoryId).toList();
    }
    if (_searchQuery.isNotEmpty) {
      final q = _searchQuery.toLowerCase();
      list = list
          .where((p) => p.name.toLowerCase().contains(q) || p.description.toLowerCase().contains(q))
          .toList();
    }
    return list;
  }

  @override
  void initState() {
    super.initState();
    _loadAll();
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  Future<void> _loadAll() async {
    await Future.wait([_loadProducts(), _loadCategories()]);
  }

  Future<void> _loadProducts() async {
    if (!mounted) return;
    setState(() => _loadingProducts = true);
    try {
      final data = await ProductService.fetchAll();
      if (mounted) setState(() => _products = data);
    } catch (_) {
    } finally {
      if (mounted) setState(() => _loadingProducts = false);
    }
  }

  Future<void> _loadCategories() async {
    try {
      final data = await CategoryService.fetchAll();
      if (mounted) setState(() => _categories = data);
    } catch (_) {}
  }

  // ── Navigation ────────────────────────────────────────────────────────────

  void _openAddProduct() {
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) =>
            ProductFormScreen(onSaved: (product) => setState(() => _products.insert(0, product))),
      ),
    );
  }

  void _openEditProduct(Product product) {
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => ProductFormScreen(
          product: product,
          onSaved: (updated) => setState(() {
            final i = _products.indexWhere((p) => p.id == updated.id);
            if (i != -1) _products[i] = updated;
          }),
          onDeleted: (id) => setState(() => _products.removeWhere((p) => p.id == id)),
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
                            ..._categories.map(
                              (c) => _CategoryChip(
                                label: c.name,
                                active: _selectedCategoryId == c.id,
                                onTap: () => setState(() => _selectedCategoryId = c.id),
                              ),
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
                      ? const Center(child: CircularProgressIndicator())
                      : _filtered.isEmpty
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
                          onRefresh: _loadProducts,
                          child: ListView.builder(
                            padding: const EdgeInsets.fromLTRB(20, 0, 20, 100),
                            itemCount: _filtered.length,
                            itemBuilder: (_, i) {
                              final product = _filtered[i];
                              return GestureDetector(
                                onTap: _isAdmin ? () => _openEditProduct(product) : null,
                                child: ProductItemCard(
                                  product: product,
                                  trailing: AppIconButton(
                                    icon: Icons.add,
                                    variant: AppButtonVariant.primary,
                                    size: AppButtonSize.xs,
                                    onPressed: () => _openPickerSheet(product),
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
                          color: AppColors.primary.withOpacity(0.35),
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
