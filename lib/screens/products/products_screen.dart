import 'package:flutter/material.dart';
import '../../models/cart_item.dart';
import '../../models/category.dart';
import '../../models/product.dart';
import '../../providers/session_provider.dart';
import '../../services/category_service.dart';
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
  String _selectedCategory = 'Semua';
  // 'Semua' selalu ada, sisanya load dari Supabase
  List<String> _categories = ['Semua'];

  bool get _isAdmin =>
      SessionScope.of(context).user?.can('manage_categories') ?? false;

  @override
  void initState() {
    super.initState();
    _loadCategories();
  }

  Future<void> _loadCategories() async {
    try {
      final data = await CategoryService.fetchAll();
      if (mounted) {
        setState(() {
          _categories = ['Semua', ...data.map((c) => c.name)];
        });
      }
    } catch (_) {
      // Gagal load — tetap tampilkan "Semua"
    }
  }

  // Cart items — in real app this lives in a provider/state manager
  final List<CartItem> _cart = [];

  int get _cartCount =>
      _cart.fold(0, (s, e) => s + e.quantity);

  List<Product> _products = [
    Product(
      id: '1',
      name: 'Beef Burger',
      description: 'Daging sapi panggang dengan saus spesial chef',
      price: 65000,
      emoji: '🍔',
      tag: 'Populer',
      variantGroups: [
        VariantGroup(
          id: 'vg1',
          name: 'Ukuran',
          required: true,
          options: [
            VariantOption(id: 'vo1', name: 'Regular'),
            VariantOption(id: 'vo2', name: 'Large', extraPrice: 10000),
          ],
        ),
      ],
      addOns: [
        AddOn(id: 'ao1', name: 'Extra Keju', price: 8000),
        AddOn(id: 'ao2', name: 'Saus Pedas', price: 3000),
      ],
    ),
    Product(
      id: '2',
      name: 'Caesar Salad',
      description: 'Ayam fillet dengan selada romaine segar',
      price: 48000,
      emoji: '🥗',
      tag: 'Sehat',
    ),
    Product(
      id: '3',
      name: 'Latte',
      description: 'Espresso dengan susu segar yang dikukus',
      price: 32000,
      emoji: '☕',
      variantGroups: [
        VariantGroup(
          id: 'vg2',
          name: 'Suhu',
          required: true,
          options: [
            VariantOption(id: 'vo3', name: 'Hot'),
            VariantOption(id: 'vo4', name: 'Iced', extraPrice: 3000),
          ],
        ),
        VariantGroup(
          id: 'vg3',
          name: 'Ukuran',
          required: false,
          options: [
            VariantOption(id: 'vo5', name: 'Small'),
            VariantOption(id: 'vo6', name: 'Medium', extraPrice: 5000),
            VariantOption(id: 'vo7', name: 'Large', extraPrice: 10000),
          ],
        ),
      ],
    ),
    Product(
      id: '4',
      name: 'Cheesecake',
      description: 'Cheesecake lembut dengan saus berry',
      price: 42000,
      emoji: '🍰',
      tag: 'Baru',
    ),
  ];

  List<Product> get _filtered => _products;

  // ── Navigation helpers ────────────────────────────────────────────────────

  void _openAddProduct() {
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => ProductFormScreen(
          onSave: (product) => setState(() => _products.add(product)),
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
          onSave: (updated) => setState(() {
            final i = _products.indexWhere((p) => p.id == updated.id);
            if (i != -1) _products[i] = updated;
          }),
          onDelete: (id) => setState(
              () => _products.removeWhere((p) => p.id == id)),
        ),
      ),
    );
  }

  void _openPickerSheet(Product product) {
    ProductPickerSheet.show(
      context,
      product: product,
      onAddToCart: (item) {
        setState(() {
          // Merge if same product + same variants/addons
          final existing = _cart.indexWhere((c) =>
              c.product.id == item.product.id &&
              c.variantSummary == item.variantSummary);
          if (existing != -1) {
            _cart[existing].quantity += item.quantity;
          } else {
            _cart.add(item);
          }
        });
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
                // ── Header ────────────────────────────────────────────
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
                                const Icon(Icons.storefront_outlined,
                                    size: 14, color: AppColors.subtle),
                                const SizedBox(width: 4),
                                Text(
                                  'Kara Coffee  ·  ${SessionScope.userOf(context)?.name ?? ''}',
                                  style: const TextStyle(
                                      fontSize: 12,
                                      color: AppColors.subtle),
                                ),
                              ],
                            ),
                            const SizedBox(height: 6),
                            const Text('Produk',
                                style: TextStyle(
                                    fontSize: 26,
                                    fontWeight: FontWeight.bold)),
                          ],
                        ),
                      ),
                      // Cart badge
                      Stack(
                        clipBehavior: Clip.none,
                        children: [
                          Material(
                            color: AppColors.card,
                            borderRadius: BorderRadius.circular(14),
                            child: InkWell(
                              borderRadius: BorderRadius.circular(14),
                              onTap: () =>
                                  Navigator.pushNamed(context, '/cart'),
                              child: const Padding(
                                padding: EdgeInsets.all(10),
                                child: Icon(Icons.shopping_cart_outlined,
                                    size: 24),
                              ),
                            ),
                          ),
                          if (_cartCount > 0)
                            Positioned(
                              right: -4,
                              top: -4,
                              child: Container(
                                padding: const EdgeInsets.all(4),
                                decoration: const BoxDecoration(
                                    color: Colors.red,
                                    shape: BoxShape.circle),
                                constraints: const BoxConstraints(
                                    minWidth: 18, minHeight: 18),
                                child: Text(
                                  '$_cartCount',
                                  style: const TextStyle(
                                      color: Colors.white,
                                      fontSize: 10,
                                      fontWeight: FontWeight.bold),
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

                // ── Search ──────────────────────────────────────────
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 20),
                  child: AppTextField(
                    label: '',
                    hint: 'Cari produk...',
                    controller: TextEditingController(),
                    prefixIcon: const Icon(Icons.search,
                        color: AppColors.subtle, size: 20),
                  ),
                ),

                const SizedBox(height: 16),

                // ── Category tabs + manage button ────────────────────
                SizedBox(
                  height: 36,
                  child: Row(
                    children: [
                      Expanded(
                        child: ListView.builder(
                          scrollDirection: Axis.horizontal,
                          padding: const EdgeInsets.only(left: 20),
                          itemCount: _categories.length,
                          itemBuilder: (_, i) {
                            final cat = _categories[i];
                            final active = cat == _selectedCategory;
                            return GestureDetector(
                              onTap: () => setState(
                                  () => _selectedCategory = cat),
                              child: AnimatedContainer(
                                duration:
                                    const Duration(milliseconds: 160),
                                margin: const EdgeInsets.only(right: 8),
                                padding: const EdgeInsets.symmetric(
                                    horizontal: 16, vertical: 8),
                                decoration: BoxDecoration(
                                  color: active
                                      ? AppColors.primary
                                      : AppColors.card,
                                  borderRadius:
                                      BorderRadius.circular(10),
                                  border: Border.all(
                                    color: active
                                        ? AppColors.primary
                                        : AppColors.border,
                                  ),
                                ),
                                child: Text(cat,
                                    style: TextStyle(
                                      fontSize: 13,
                                      fontWeight: active
                                          ? FontWeight.w600
                                          : FontWeight.w400,
                                      color: active
                                          ? Colors.white
                                          : AppColors.onBackground,
                                    )),
                              ),
                            );
                          },
                        ),
                      ),
                      // Tombol manage hanya tampil untuk admin
                      if (_isAdmin)
                        Padding(
                          padding:
                              const EdgeInsets.symmetric(horizontal: 12),
                          child: AppIconButton(
                            icon: Icons.tune_rounded,
                            variant: AppButtonVariant.outline,
                            size: AppButtonSize.sm,
                            onPressed: () async {
                              await Navigator.pushNamed(
                                  context, '/categories');
                              // Reload saat kembali dari halaman kategori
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
                  child: ListView.builder(
                    // Extra bottom padding so FAB doesn't cover last item
                    padding:
                        const EdgeInsets.fromLTRB(20, 0, 20, 100),
                    itemCount: _filtered.length,
                    itemBuilder: (_, i) {
                      final product = _filtered[i];
                      return GestureDetector(
                        onTap: () => _openEditProduct(product),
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
              ],
            ),

            // ── FAB: Tambah Produk ─────────────────────────────────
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
