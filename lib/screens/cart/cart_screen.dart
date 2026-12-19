import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../models/cart_item.dart';
import '../../models/promo.dart';
import '../../providers/cart_provider.dart';
import '../../services/promo_service.dart';
import '../../theme/app_theme.dart';
import '../../widgets/app_button.dart';
import '../../widgets/app_skeleton.dart';
import '../../widgets/product_item_card.dart';
import '../payment/payment_screen.dart' show PaymentArgs;

String _fmtDate(DateTime d) {
  const months = [
    'Jan',
    'Feb',
    'Mar',
    'Apr',
    'Mei',
    'Jun',
    'Jul',
    'Agu',
    'Sep',
    'Okt',
    'Nov',
    'Des',
  ];
  final l = d.toLocal();
  return '${l.day} ${months[l.month - 1]} ${l.year}';
}

class CartScreen extends StatefulWidget {
  const CartScreen({super.key});

  @override
  State<CartScreen> createState() => _CartScreenState();
}

class _CartScreenState extends State<CartScreen> {
  static const int _maxPromoShown = 4;

  Promo? _selectedPromo;
  List<Promo> _promos = [];
  bool _loadingPromos = true;
  bool _promosFailed = false;

  // id -> nama, untuk menampilkan "Berlaku untuk produk A"
  Map<String, String> _productNames = {};
  Map<String, String> _categoryNames = {};

  @override
  void initState() {
    super.initState();
    _loadPromos();
  }

  Future<void> _loadPromos() async {
    if (!_loadingPromos) setState(() => _loadingPromos = true);
    try {
      final data = await PromoService.fetchForCart();
      if (!mounted) return;
      setState(() {
        _promos = data;
        _promosFailed = false;
      });
      _loadScopeNames(data);
    } catch (_) {
      if (mounted) setState(() => _promosFailed = true);
    } finally {
      if (mounted) setState(() => _loadingPromos = false);
    }
  }

  /// Ambil nama produk & kategori yang dipakai di scope promo.
  /// ASUMSI: tabel `products` dan `categories`, masing-masing punya kolom `id` dan `name`.
  /// Kalau nama tabel kamu beda, ubah di sini. Kalau gagal, teks promo
  /// otomatis fallback ke "N produk tertentu".
  Future<void> _loadScopeNames(List<Promo> promos) async {
    final productIds = <String>{};
    final categoryIds = <String>{};
    for (final p in promos) {
      if (p.isExpired) continue;
      productIds.addAll(p.scope.productIds);
      categoryIds.addAll(p.scope.categoryIds);
    }

    Future<Map<String, String>> fetch(String table, Set<String> ids) async {
      if (ids.isEmpty) return {};
      try {
        final rows = await Supabase.instance.client
            .from(table)
            .select('id, name')
            .inFilter('id', ids.toList());
        return {for (final r in (rows as List)) r['id'].toString(): r['name'].toString()};
      } catch (_) {
        return {};
      }
    }

    final products = await fetch('products', productIds);
    final categories = await fetch('categories', categoryIds);
    if (mounted) {
      setState(() {
        _productNames = products;
        _categoryNames = categories;
      });
    }
  }

  // ── Computed ──────────────────────────────────────────────────────────────

  double get _subtotal => CartScope.of(context).subtotal;

  double get _discount => _selectedPromo?.calculate(CartScope.of(context).items, _subtotal) ?? 0;

  double get _total => (_subtotal - _discount).clamp(0, double.infinity);

  /// Aturan tampil di bottom sheet:
  /// - semua promo aktif tampil (yang memenuhi syarat di atas, yang belum di bawah)
  /// - promo berakhir tampil sebanyak max(0, 4 - jumlahAktif), terbaru berakhir dulu
  List<Promo> get _visiblePromos {
    final items = CartScope.of(context).items;

    final active = _promos.where((p) => !p.isExpired).toList()
      ..sort((a, b) {
        final ea = a.ineligibleReason(items, _subtotal) == null ? 0 : 1;
        final eb = b.ineligibleReason(items, _subtotal) == null ? 0 : 1;
        return ea.compareTo(eb);
      });

    final expiredQuota = (_maxPromoShown - active.length).clamp(0, _maxPromoShown);

    final expired = _promos.where((p) => p.isExpired).toList()
      ..sort((a, b) {
        final da = a.validUntil ?? DateTime.fromMillisecondsSinceEpoch(0);
        final db = b.validUntil ?? DateTime.fromMillisecondsSinceEpoch(0);
        return db.compareTo(da); // paling baru berakhir di atas
      });

    return [...active, ...expired.take(expiredQuota)];
  }

  Future<void> _openPromoSheet() async {
    final items = CartScope.of(context).items;
    final result = await showModalBottomSheet<_PromoPick>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (_) => _PromoSheet(
        promos: _visiblePromos,
        items: items,
        subtotal: _subtotal,
        selectedId: _selectedPromo?.id,
        productNames: _productNames,
        categoryNames: _categoryNames,
      ),
    );
    if (result != null && mounted) {
      setState(() => _selectedPromo = result.promo);
    }
  }

  void _revalidatePromo() {
    if (_selectedPromo == null) return;
    final items = CartScope.of(context).items;
    if (_selectedPromo!.ineligibleReason(items, _subtotal) != null) {
      final name = _selectedPromo!.name;
      setState(() => _selectedPromo = null);
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(
          SnackBar(
            content: Text('Promo "$name" dilepas, syarat tidak terpenuhi'),
            behavior: SnackBarBehavior.floating,
          ),
        );
    }
  }

  // ── Build ─────────────────────────────────────────────────────────────────

  @override
  Widget build(BuildContext context) {
    final cart = CartScope.of(context);
    final items = cart.items;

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
        title: const Text(
          'Keranjang',
          style: TextStyle(color: AppColors.primary, fontSize: 17, fontWeight: FontWeight.w600),
        ),
        centerTitle: true,
        actions: [
          if (items.isNotEmpty)
            IconButton(
              onPressed: () => setState(() {
                cart.clear();
                _selectedPromo = null;
              }),
              icon: const Icon(Icons.delete_outline_rounded, color: Colors.red, size: 22),
            ),
        ],
      ),
      body: items.isEmpty ? _buildEmpty() : _buildContent(cart, items),
    );
  }

  Widget _buildEmpty() {
    return const Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(Icons.shopping_cart_outlined, size: 72, color: AppColors.border),
          SizedBox(height: 16),
          Text(
            'Keranjang kosong',
            style: TextStyle(fontSize: 17, color: AppColors.subtle, fontWeight: FontWeight.w500),
          ),
        ],
      ),
    );
  }

  Widget _buildContent(CartProvider cart, List<CartItem> items) {
    return Column(
      children: [
        // ── List produk ──────────────────────────────────────────────
        Expanded(
          child: ListView.builder(
            padding: const EdgeInsets.fromLTRB(20, 4, 20, 16),
            itemCount: items.length + 2, // label item + produk + tombol promo
            itemBuilder: (_, listIndex) {
              // Paling atas: jumlah item
              if (listIndex == 0) {
                return Padding(
                  padding: const EdgeInsets.only(bottom: 10),
                  child: Text(
                    '${items.length} item',
                    style: const TextStyle(
                      color: AppColors.subtle,
                      fontSize: 13,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                );
              }

              // Paling bawah: tombol promo (di bawah product card)
              if (listIndex == items.length + 1) {
                return Padding(
                  padding: const EdgeInsets.only(top: 8),
                  child: _loadingPromos
                      ? const AppSkeleton(
                          label: 'Memuat promo',
                          child: SkeletonTile(
                            leadingSize: 20,
                            trailing: SkeletonBlock(width: 16, height: 16),
                            child: SkeletonLine(0.52, height: 13),
                          ),
                        )
                      : _promosFailed
                      ? TextButton(
                          onPressed: _loadPromos,
                          child: const Text('Promo gagal dimuat. Coba lagi'),
                        )
                      : _PromoEntry(
                          selected: _selectedPromo,
                          saving: _discount,
                          onTap: _openPromoSheet,
                          onClear: () => setState(() => _selectedPromo = null),
                        ),
                );
              }

              final index = listIndex - 1;
              final item = items[index];
              final summary = item.variantSummary;
              return ProductItemCard(
                product: item.product,
                subtitle: summary.isNotEmpty
                    ? summary
                    : '${item.quantity} × ${formatIdr(item.product.price)}',
                showStock: false,
                trailing: _QtyControl(
                  quantity: item.quantity,
                  onDecrement: () {
                    cart.updateQuantity(index, -1);
                    _revalidatePromo();
                  },
                  onIncrement: () {
                    cart.updateQuantity(index, 1);
                    _revalidatePromo();
                  },
                ),
              );
            },
          ),
        ),

        // ── Summary panel ────────────────────────────────────────────
        Container(
          width: double.infinity,
          padding: const EdgeInsets.fromLTRB(20, 18, 20, 0),
          decoration: const BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
            boxShadow: [BoxShadow(color: Color(0x1A000000), blurRadius: 24, offset: Offset(0, -6))],
          ),
          child: SafeArea(
            top: false,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                _PriceRow(label: 'Subtotal', value: _subtotal),
                if (_discount > 0) ...[
                  const SizedBox(height: 8),
                  _PriceRow(
                    label: 'Diskon (${_selectedPromo?.name ?? ''})',
                    value: -_discount,
                    isDiscount: true,
                  ),
                ],
                const SizedBox(height: 14),
                const Divider(height: 1),
                const SizedBox(height: 14),
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    const Text(
                      'Total',
                      style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
                    ),
                    Text(
                      formatIdr(_total),
                      style: const TextStyle(fontSize: 22, fontWeight: FontWeight.bold),
                    ),
                  ],
                ),
                const SizedBox(height: 16),
                AppButton(
                  label: 'Lanjut ke Pembayaran',
                  prefixIcon: Icons.credit_card_rounded,
                  onPressed: () => Navigator.pushNamed(
                    context,
                    '/payment',
                    arguments: PaymentArgs(
                      subtotal: _subtotal,
                      discount: _discount,
                      total: _total,
                      promo: _selectedPromo,
                    ),
                  ),
                ),
                const SizedBox(height: 20),
              ],
            ),
          ),
        ),
      ],
    );
  }
}

// ─── Promo Pick (hasil dari bottom sheet) ─────────────────────────────────────

class _PromoPick {
  final Promo? promo; // null = batalkan promo
  const _PromoPick(this.promo);
}

// ─── Promo Entry (tile di summary panel) ──────────────────────────────────────

class _PromoEntry extends StatelessWidget {
  final Promo? selected;
  final double saving;
  final VoidCallback onTap;
  final VoidCallback onClear;

  const _PromoEntry({
    required this.selected,
    required this.saving,
    required this.onTap,
    required this.onClear,
  });

  @override
  Widget build(BuildContext context) {
    final hasPromo = selected != null;
    final green = Colors.green.shade700;

    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(14),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
        decoration: BoxDecoration(
          color: hasPromo ? Colors.green.shade50 : AppColors.card,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: hasPromo ? Colors.green.shade400 : AppColors.border),
        ),
        child: Row(
          children: [
            Icon(Icons.local_offer_outlined, size: 20, color: hasPromo ? green : AppColors.subtle),
            const SizedBox(width: 10),
            Expanded(
              child: hasPromo
                  ? Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          selected!.name,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
                        ),
                        Text(
                          'Hemat ${promoIdr(saving)}',
                          style: TextStyle(fontSize: 11, color: green, fontWeight: FontWeight.w500),
                        ),
                      ],
                    )
                  : const Text(
                      'Pilih promo',
                      style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
                    ),
            ),
            if (hasPromo)
              GestureDetector(
                onTap: onClear,
                child: const Icon(Icons.close_rounded, size: 20, color: AppColors.subtle),
              )
            else
              const Icon(Icons.chevron_right_rounded, color: AppColors.subtle),
          ],
        ),
      ),
    );
  }
}

// ─── Promo Bottom Sheet ───────────────────────────────────────────────────────

class _PromoSheet extends StatelessWidget {
  final List<Promo> promos;
  final List<CartItem> items;
  final double subtotal;
  final String? selectedId;
  final Map<String, String> productNames;
  final Map<String, String> categoryNames;

  const _PromoSheet({
    required this.promos,
    required this.items,
    required this.subtotal,
    required this.selectedId,
    required this.productNames,
    required this.categoryNames,
  });

  @override
  Widget build(BuildContext context) {
    final maxHeight = MediaQuery.of(context).size.height * 0.75;

    return ConstrainedBox(
      constraints: BoxConstraints(maxHeight: maxHeight),
      child: SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const SizedBox(height: 10),
            Container(
              width: 40,
              height: 4,
              decoration: BoxDecoration(
                color: AppColors.border,
                borderRadius: BorderRadius.circular(2),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 16, 12, 8),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  const Text(
                    'Pilih Promo',
                    style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
                  ),
                  if (selectedId != null)
                    TextButton(
                      onPressed: () => Navigator.pop(context, const _PromoPick(null)),
                      child: const Text('Batalkan', style: TextStyle(color: Color(0xFFB91C1C))),
                    ),
                ],
              ),
            ),
            Flexible(
              child: promos.isEmpty
                  ? const Padding(
                      padding: EdgeInsets.symmetric(vertical: 40),
                      child: Text(
                        'Tidak ada promo tersedia',
                        style: TextStyle(fontSize: 13, color: AppColors.subtle),
                      ),
                    )
                  : ListView.builder(
                      shrinkWrap: true,
                      padding: const EdgeInsets.fromLTRB(20, 4, 20, 16),
                      itemCount: promos.length,
                      itemBuilder: (_, i) {
                        final promo = promos[i];
                        final expired = promo.isExpired;
                        final reason = expired
                            ? 'Promo sudah berakhir pada ${_fmtDate(promo.validUntil!)}'
                            : promo.ineligibleReason(items, subtotal);
                        final isSelected = selectedId == promo.id;
                        return _PromoCard(
                          promo: promo,
                          items: items,
                          subtotal: subtotal,
                          productNames: productNames,
                          categoryNames: categoryNames,
                          saving: promo.calculate(items, subtotal),
                          reason: reason,
                          expired: expired,
                          selected: isSelected,
                          onTap: reason == null
                              ? () => Navigator.pop(context, _PromoPick(isSelected ? null : promo))
                              : null,
                        );
                      },
                    ),
            ),
          ],
        ),
      ),
    );
  }
}

// ─── Promo Requirements (penjelasan syarat promo) ─────────────────────────────

class _Req {
  final bool? ok; // true = terpenuhi, false = belum, null = info saja
  final String text;
  const _Req(this.ok, this.text);
}

/// Gabungkan nama dari id, contoh: "produk Kopi, Teh" atau "2 produk tertentu"
/// kalau nama belum berhasil diambil.
String _joinNames(List<String> ids, Map<String, String> names, String noun) {
  final known = ids.map((id) => names[id]).whereType<String>().toList();
  final unknown = ids.length - known.length;
  if (known.isEmpty) return '$unknown $noun tertentu';
  if (unknown > 0) known.add('+$unknown lainnya');
  return '$noun ${known.join(', ')}';
}

List<_Req> _promoRequirements(
  Promo p,
  List<CartItem> items,
  double subtotal,
  String? ineligibleReason,
  Map<String, String> productNames,
  Map<String, String> categoryNames,
) {
  final reqs = <_Req>[];

  // nama produk: dari lookup + nama produk yang sudah ada di keranjang
  final pNames = {...productNames, for (final i in items) i.product.id: i.product.name};

  // 1. Belum dimulai / kuota habis
  if (p.isNotStarted && p.validFrom != null) {
    reqs.add(_Req(false, 'Promo baru mulai ${_fmtDate(p.validFrom!)}'));
  }
  if (p.isUsageLimitReached) {
    reqs.add(const _Req(false, 'Kuota promo sudah habis'));
  }

  // 2. Minimal belanja
  if (p.minSubtotal > 0) {
    if (subtotal >= p.minSubtotal) {
      reqs.add(_Req(true, 'Min. belanja ${promoIdr(p.minSubtotal)}'));
    } else {
      reqs.add(
        _Req(
          false,
          'Min. belanja ${promoIdr(p.minSubtotal)}. Belanja ${promoIdr(p.minSubtotal - subtotal)} lagi',
        ),
      );
    }
  }

  // 3. Produk / kategori yang berlaku
  final scope = p.scope;
  if (scope.isAllProducts) {
    reqs.add(const _Req(null, 'Berlaku untuk semua produk'));
  } else {
    final segments = <String>[];
    if (scope.productIds.isNotEmpty) {
      segments.add(_joinNames(scope.productIds, pNames, 'produk'));
    }
    if (scope.categoryIds.isNotEmpty) {
      segments.add(_joinNames(scope.categoryIds, categoryNames, 'kategori'));
    }

    final matched = p.eligibleItems(items);
    if (matched.isNotEmpty) {
      reqs.add(_Req(true, 'Berlaku untuk ${segments.join(' & ')}'));
    } else {
      reqs.add(_Req(false, 'Berlaku untuk ${segments.join(' & ')}'));
    }
  }

  // 4. Syarat kombinasi (semua produk harus ada)
  if (scope.requireAllProducts && scope.productIds.isNotEmpty) {
    final cartIds = items.map((i) => i.product.id).toSet();
    final missing = scope.productIds.where((id) => !cartIds.contains(id)).toList();
    if (missing.isEmpty) {
      reqs.add(const _Req(true, 'Kombinasi produk promo lengkap'));
    } else {
      reqs.add(
        _Req(
          false,
          'Harus beli semua produk promo. Belum ada di keranjang: ${_joinNames(missing, pNames, 'produk')}',
        ),
      );
    }
  }

  // 5. Info tambahan
  if (p.maxDiscount != null) {
    reqs.add(_Req(null, 'Maks. diskon ${promoIdr(p.maxDiscount!)}'));
  }
  final validity = p.validityText;
  if (validity != null) {
    reqs.add(_Req(null, validity));
  }

  // 6. Jaga-jaga: kalau ada alasan dari model yang belum tercakup di atas
  if (ineligibleReason != null && !reqs.any((r) => r.ok == false)) {
    reqs.insert(0, _Req(false, ineligibleReason));
  }

  return reqs;
}

// ─── Promo Card ───────────────────────────────────────────────────────────────

class _PromoCard extends StatelessWidget {
  final Promo promo;
  final List<CartItem> items;
  final double subtotal;
  final Map<String, String> productNames;
  final Map<String, String> categoryNames;
  final double saving;
  final String? reason;
  final bool expired;
  final bool selected;
  final VoidCallback? onTap;

  const _PromoCard({
    required this.promo,
    required this.items,
    required this.subtotal,
    required this.productNames,
    required this.categoryNames,
    required this.saving,
    required this.reason,
    required this.expired,
    required this.selected,
    this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final eligible = reason == null;
    final green = Colors.green.shade700;
    // Hanya tampilkan syarat yang BELUM terpenuhi
    final reqs = expired
        ? const <_Req>[]
        : _promoRequirements(
            promo,
            items,
            subtotal,
            reason,
            productNames,
            categoryNames,
          ).where((r) => r.ok == false).toList();

    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: AppColors.card,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(
          color: selected ? Colors.green.shade400 : AppColors.border,
          width: selected ? 1.5 : 1,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // ── Header promo ──────────────────────────────────────────────
          Row(
            children: [
              Container(
                width: 40,
                height: 40,
                decoration: BoxDecoration(
                  color: eligible ? Colors.green.shade50 : AppColors.background,
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Icon(
                  promo.discountType == PromoDiscountType.percent
                      ? Icons.percent_rounded
                      : Icons.payments_outlined,
                  size: 20,
                  color: eligible ? green : AppColors.subtle,
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      promo.name,
                      style: TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w600,
                        color: expired ? AppColors.subtle : null,
                      ),
                      overflow: TextOverflow.ellipsis,
                    ),
                    if (eligible) ...[
                      const SizedBox(height: 2),
                      Text(
                        'Hemat ${promoIdr(saving)}',
                        style: TextStyle(fontSize: 12, color: green, fontWeight: FontWeight.w600),
                      ),
                    ],
                  ],
                ),
              ),
              if (eligible)
                GestureDetector(
                  onTap: onTap,
                  child: AnimatedContainer(
                    duration: const Duration(milliseconds: 150),
                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                    decoration: BoxDecoration(
                      color: selected ? Colors.transparent : AppColors.primary,
                      borderRadius: BorderRadius.circular(8),
                      border: selected ? Border.all(color: AppColors.border) : null,
                    ),
                    child: Text(
                      selected ? 'Batalkan' : 'Pakai',
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                        color: selected ? AppColors.onBackground : Colors.white,
                      ),
                    ),
                  ),
                )
              else if (expired)
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                  decoration: BoxDecoration(
                    color: Colors.grey.shade200,
                    borderRadius: BorderRadius.circular(6),
                  ),
                  child: Text(
                    'Berakhir',
                    style: TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w600,
                      color: Colors.grey.shade700,
                    ),
                  ),
                ),
            ],
          ),

          // ── Promo berakhir ────────────────────────────────────────────
          if (expired) ...[
            const SizedBox(height: 10),
            _ReqBox(
              background: Colors.grey.shade200,
              children: [
                _ReqRow(
                  icon: Icons.event_busy_rounded,
                  color: Colors.grey.shade700,
                  text: reason ?? 'Promo sudah berakhir',
                ),
              ],
            ),
          ]
          // ── Syarat & ketentuan (checklist) ────────────────────────────
          else if (reqs.isNotEmpty) ...[
            const SizedBox(height: 10),
            _ReqBox(
              background: eligible ? Colors.green.shade50 : Colors.orange.shade50,
              children: [
                for (final r in reqs)
                  _ReqRow(
                    icon: r.ok == true
                        ? Icons.check_circle_rounded
                        : r.ok == false
                        ? Icons.cancel_rounded
                        : Icons.info_outline_rounded,
                    color: r.ok == true
                        ? Colors.green.shade700
                        : r.ok == false
                        ? Colors.orange.shade800
                        : AppColors.subtle,
                    text: r.text,
                    bold: r.ok == false,
                  ),
              ],
            ),
          ],
        ],
      ),
    );
  }
}

class _ReqBox extends StatelessWidget {
  final Color background;
  final List<Widget> children;

  const _ReqBox({required this.background, required this.children});

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
      decoration: BoxDecoration(color: background, borderRadius: BorderRadius.circular(8)),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          for (int i = 0; i < children.length; i++) ...[
            if (i > 0) const SizedBox(height: 6),
            children[i],
          ],
        ],
      ),
    );
  }
}

class _ReqRow extends StatelessWidget {
  final IconData icon;
  final Color color;
  final String text;
  final bool bold;

  const _ReqRow({required this.icon, required this.color, required this.text, this.bold = false});

  @override
  Widget build(BuildContext context) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.only(top: 1),
          child: Icon(icon, size: 15, color: color),
        ),
        const SizedBox(width: 8),
        Expanded(
          child: Text(
            text,
            style: TextStyle(
              fontSize: 12,
              height: 1.3,
              fontWeight: bold ? FontWeight.w600 : FontWeight.w500,
              color: bold ? Colors.orange.shade900 : AppColors.onBackground,
            ),
          ),
        ),
      ],
    );
  }
}

// ─── Qty Control ──────────────────────────────────────────────────────────────

class _QtyControl extends StatelessWidget {
  final int quantity;
  final VoidCallback onDecrement;
  final VoidCallback onIncrement;

  const _QtyControl({required this.quantity, required this.onDecrement, required this.onIncrement});

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        AppIconButton(
          icon: Icons.remove,
          variant: AppButtonVariant.outline,
          size: AppButtonSize.xs,
          onPressed: onDecrement,
        ),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 10),
          child: Text(
            '$quantity',
            style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w600),
          ),
        ),
        AppIconButton(
          icon: Icons.add,
          variant: AppButtonVariant.primary,
          size: AppButtonSize.xs,
          onPressed: onIncrement,
        ),
      ],
    );
  }
}

// ─── Price Row ────────────────────────────────────────────────────────────────

class _PriceRow extends StatelessWidget {
  final String label;
  final double value;
  final bool isDiscount;

  const _PriceRow({required this.label, required this.value, this.isDiscount = false});

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Flexible(
          child: Text(
            label,
            style: const TextStyle(fontSize: 13, color: AppColors.subtle),
            overflow: TextOverflow.ellipsis,
          ),
        ),
        const SizedBox(width: 8),
        Text(
          isDiscount ? '-${formatIdr(value.abs())}' : formatIdr(value),
          style: TextStyle(
            fontSize: 13,
            fontWeight: FontWeight.w500,
            color: isDiscount ? Colors.green[700] : AppColors.onBackground,
          ),
        ),
      ],
    );
  }
}
