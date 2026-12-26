import 'cart_item.dart';

// ─── Enums ────────────────────────────────────────────────────────────────────

enum PromoDiscountType {
  percent, // nilai = persentase, cth: 10 = 10%
  fixed, // nilai = nominal rupiah
}

// ─── Promo Scope ──────────────────────────────────────────────────────────────

class PromoScope {
  final List<String> productIds;
  final List<String> categoryIds;

  /// true = SEMUA productIds harus ada di cart (kombinasi)
  final bool requireAllProducts;

  const PromoScope({
    this.productIds = const [],
    this.categoryIds = const [],
    this.requireAllProducts = false,
  });

  bool get isAllProducts => productIds.isEmpty && categoryIds.isEmpty;

  factory PromoScope.fromJson(Map<String, dynamic> j) => PromoScope(
    productIds: List<String>.from(j['product_ids'] ?? []),
    categoryIds: List<String>.from(j['category_ids'] ?? []),
    requireAllProducts: j['require_all_products'] as bool? ?? false,
  );

  Map<String, dynamic> toJson() => {
    'product_ids': productIds,
    'category_ids': categoryIds,
    'require_all_products': requireAllProducts,
  };
}

// ─── Promo ────────────────────────────────────────────────────────────────────

class Promo {
  final String id;
  String name;
  String description;
  PromoDiscountType discountType;
  double discountValue;
  double? maxDiscount;
  double minSubtotal;
  PromoScope scope;
  DateTime? validFrom;
  DateTime? validUntil;
  int? maxUsage;
  int usageCount;
  final DateTime? deletedAt;

  Promo({
    required this.id,
    required this.name,
    this.description = '',
    required this.discountType,
    required this.discountValue,
    this.maxDiscount,
    this.minSubtotal = 0,
    PromoScope? scope,
    this.validFrom,
    this.validUntil,
    this.maxUsage,
    this.usageCount = 0,
    this.deletedAt,
  }) : scope = scope ?? const PromoScope();

  // ── Status ────────────────────────────────────────────────────────────────

  bool get isDeleted => deletedAt != null;

  bool get isExpired => validUntil != null && DateTime.now().isAfter(validUntil!);

  bool get isNotStarted => validFrom != null && DateTime.now().isBefore(validFrom!);

  bool get isUsageLimitReached => maxUsage != null && usageCount >= maxUsage!;

  bool get isActive => !isExpired && !isNotStarted && !isUsageLimitReached && !isDeleted;

  bool get endsToday {
    if (validUntil == null) return false;
    final now = DateTime.now();
    return validUntil!.year == now.year &&
        validUntil!.month == now.month &&
        validUntil!.day == now.day;
  }

  // ── Eligibility ───────────────────────────────────────────────────────────

  List<CartItem> eligibleItems(List<CartItem> cartItems) {
    if (scope.isAllProducts) return cartItems;
    return cartItems.where((item) {
      final inProduct = scope.productIds.contains(item.product.id);
      final inCategory =
          scope.categoryIds.isNotEmpty &&
          item.product.categoryId != null &&
          scope.categoryIds.contains(item.product.categoryId);
      return inProduct || inCategory;
    }).toList();
  }

  /// Bulatkan secara kumulatif supaya jumlah potongan tepat sampai rupiah terakhir.
  List<double> allocateDiscount(List<CartItem> items, double discount) {
    final eligible = eligibleItems(items);
    final base = eligible.fold(0.0, (sum, item) => sum + item.subtotal);
    final selected = eligible.toSet();
    if (discount < 0 || discount > base) {
      throw StateError('Diskon tidak sesuai dengan produk yang mendapat promo.');
    }
    if (discount == 0) return List.filled(items.length, 0.0);
    var cumulative = 0.0;
    var allocated = 0.0;
    return items.map((item) {
      if (!selected.contains(item)) return 0.0;
      cumulative += item.subtotal;
      final throughItem = (discount * cumulative / base).roundToDouble();
      final amount = throughItem - allocated;
      allocated = throughItem;
      return amount;
    }).toList();
  }

  bool _combinationMet(List<CartItem> cartItems) {
    if (!scope.requireAllProducts || scope.productIds.isEmpty) return true;
    final cartProductIds = cartItems.map((e) => e.product.id).toSet();
    return scope.productIds.every((id) => cartProductIds.contains(id));
  }

  /// null = bisa dipakai. String = alasan kenapa tidak bisa.
  String? ineligibleReason(List<CartItem> cartItems, double subtotal) {
    if (isExpired) return 'Promo sudah berakhir';
    if (isNotStarted) return 'Promo belum dimulai';
    if (isUsageLimitReached) return 'Kuota promo habis';
    if (!_combinationMet(cartItems)) {
      return 'Produk syarat kombinasi belum lengkap';
    }
    final eligible = eligibleItems(cartItems);
    if (eligible.isEmpty) return 'Tidak ada produk yang sesuai di keranjang';
    if (subtotal < minSubtotal) {
      return 'Belanja ${promoIdr(minSubtotal - subtotal)} lagi';
    }
    return null;
  }

  /// Hitung besar diskon. 0 jika tidak eligible.
  double calculate(List<CartItem> cartItems, double subtotal) {
    if (ineligibleReason(cartItems, subtotal) != null) return 0;
    final eligible = eligibleItems(cartItems);
    final base = eligible.fold<double>(0, (s, e) => s + e.subtotal);
    double discount;
    switch (discountType) {
      case PromoDiscountType.percent:
        discount = base * discountValue / 100;
        if (maxDiscount != null && discount > maxDiscount!) {
          discount = maxDiscount!;
        }
        break;
      case PromoDiscountType.fixed:
        discount = discountValue;
        break;
    }
    return discount.clamp(0, base).floorToDouble();
  }

  // ── Display helpers ───────────────────────────────────────────────────────

  String get discountLabel {
    switch (discountType) {
      case PromoDiscountType.percent:
        final cap = maxDiscount != null ? ' (maks. ${promoIdr(maxDiscount!)})' : '';
        return 'Diskon ${discountValue.toStringAsFixed(0)}%$cap';
      case PromoDiscountType.fixed:
        return 'Potongan ${promoIdr(discountValue)}';
    }
  }

  String get conditionText {
    final parts = <String>[];
    if (minSubtotal > 0) parts.add('Min. ${promoIdr(minSubtotal)}');
    if (maxUsage != null) {
      parts.add('Kuota ${maxUsage! - usageCount}/$maxUsage');
    }
    if (scope.requireAllProducts && scope.productIds.isNotEmpty) {
      parts.add('Kombinasi ${scope.productIds.length} produk');
    }
    return parts.join(' · ');
  }

  String? get validityText {
    if (validUntil == null) return null;
    if (endsToday) return 'Berakhir hari ini';
    final d = validUntil!;
    return 'Berlaku s/d ${d.day} ${_monthName(d.month)} ${d.year}';
  }

  // ── Serialization ─────────────────────────────────────────────────────────

  factory Promo.fromJson(Map<String, dynamic> j) => Promo(
    id: j['id'] as String,
    name: j['name'] as String,
    description: j['description'] as String? ?? '',
    discountType: (j['discount_type'] as String?) == 'percent'
        ? PromoDiscountType.percent
        : PromoDiscountType.fixed,
    discountValue: (j['discount_value'] as num).toDouble(),
    maxDiscount: (j['max_discount'] as num?)?.toDouble(),
    minSubtotal: (j['min_subtotal'] as num?)?.toDouble() ?? 0,
    scope: j['scope'] != null
        ? PromoScope.fromJson(j['scope'] as Map<String, dynamic>)
        : const PromoScope(),
    validFrom: j['valid_from'] != null ? DateTime.parse(j['valid_from'] as String) : null,
    validUntil: j['valid_until'] != null ? DateTime.parse(j['valid_until'] as String) : null,
    maxUsage: j['max_usage'] as int?,
    usageCount: j['usage_count'] as int? ?? 0,
    deletedAt: j['deleted_at'] != null ? DateTime.parse(j['deleted_at'] as String) : null,
  );

  Map<String, dynamic> toJson() => {
    'name': name,
    'description': description,
    'discount_type': discountType == PromoDiscountType.percent ? 'percent' : 'fixed',
    'discount_value': discountValue,
    'max_discount': maxDiscount,
    'min_subtotal': minSubtotal,
    'scope': scope.toJson(),
    'valid_from': validFrom?.toIso8601String(),
    'valid_until': validUntil?.toIso8601String(),
    'max_usage': maxUsage,
  };
}

// ─── Shared helpers (public) ──────────────────────────────────────────────────

String promoIdr(double amount) {
  final parts = amount.toStringAsFixed(0).split('');
  final buf = StringBuffer();
  for (var i = 0; i < parts.length; i++) {
    if (i > 0 && (parts.length - i) % 3 == 0) buf.write('.');
    buf.write(parts[i]);
  }
  return 'Rp ${buf.toString()}';
}

String _monthName(int m) => const [
  '',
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
][m];
