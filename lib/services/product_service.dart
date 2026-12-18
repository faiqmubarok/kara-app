import 'dart:typed_data';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../models/product.dart';
import 'product_badge_service.dart';

/// CRUD produk via Supabase.
///
/// Table schema:
/// products (
///   id uuid pk,
///   name text not null,
///   description text,
///   price numeric not null,
///   cost_price numeric default 0,
///   image_url text,
///   category_id uuid references categories(id),
///   variant_groups jsonb default '[]',
///   add_ons jsonb default '[]',
///   deleted_at timestamptz,
///   created_at timestamptz default now()
/// )
class ProductService {
  ProductService._();

  static final _sb = Supabase.instance.client;

  static const _select =
      'id, name, description, price, cost_price, image_url, category_id, variant_groups, add_ons, created_at, deleted_at';

  // ── Fetch ─────────────────────────────────────────────────────────────────

  static Future<List<Product>> fetchAll({String? categoryId}) async {
    var query = _sb
        .from('products')
        .select(_select)
        .filter('deleted_at', 'is', null)
        .order('created_at', ascending: false);

    final data = await query;
    final products = (data as List).map((e) => _fromRow(e)).toList();

    if (categoryId != null && categoryId != 'all') {
      return products.where((p) => p.categoryId == categoryId).toList();
    }
    return products;
  }

  // ── Create ────────────────────────────────────────────────────────────────

  static Future<Product> create(Product product) async {
    final data = await _sb
        .from('products')
        .insert(_toRow(product))
        .select(_select)
        .single();
    return _fromRow(data);
  }

  // ── Update ────────────────────────────────────────────────────────────────

  static Future<Product> update(Product product) async {
    final data = await _sb
        .from('products')
        .update(_toRow(product))
        .eq('id', product.id)
        .select(_select)
        .single();
    return _fromRow(data);
  }

  // ── Soft delete ───────────────────────────────────────────────────────────

  static Future<void> softDelete(String id) async {
    await _sb
        .from('products')
        .update({'deleted_at': DateTime.now().toIso8601String()})
        .eq('id', id);
    ProductBadgeService.invalidate();
  }

  // ── Upload image ──────────────────────────────────────────────────────────

  /// Upload gambar produk ke bucket "product-images", return public URL.
  static Future<String> uploadImage(
      Uint8List bytes, String productId, String ext) async {
    final contentType = ext == 'png' ? 'image/png' : 'image/jpeg';
    final path = '$productId.$ext';

    await _sb.storage.from('product-images').uploadBinary(
          path,
          bytes,
          fileOptions: FileOptions(contentType: contentType, upsert: true),
        );

    final url = _sb.storage.from('product-images').getPublicUrl(path);
    return '$url?t=${DateTime.now().millisecondsSinceEpoch}';
  }

  // ── Mappers ───────────────────────────────────────────────────────────────

  static Product _fromRow(Map<String, dynamic> row) {
    return Product(
      id: row['id'] as String,
      createdAt: DateTime.tryParse(row['created_at'] as String? ?? '')?.toUtc(),
      name: row['name'] as String,
      description: row['description'] as String? ?? '',
      price: (row['price'] as num).toDouble(),
      costPrice: (row['cost_price'] as num?)?.toDouble() ?? 0,
      imageUrl: row['image_url'] as String?,
      categoryId: row['category_id'] as String?,
      variantGroups: _parseVariantGroups(row['variant_groups']),
      addOns: _parseAddOns(row['add_ons']),
    );
  }

  static Map<String, dynamic> _toRow(Product p) => {
        'name': p.name,
        'description': p.description,
        'price': p.price,
        'cost_price': p.costPrice,
        'image_url': p.imageUrl,
        'category_id': p.categoryId,
        'variant_groups':
            p.variantGroups.map((g) => g.toJson()).toList(),
        'add_ons': p.addOns.map((a) => a.toJson()).toList(),
      };

  static List<VariantGroup> _parseVariantGroups(dynamic raw) {
    if (raw == null) return [];
    return (raw as List).map((e) => VariantGroup.fromJson(e)).toList();
  }

  static List<AddOn> _parseAddOns(dynamic raw) {
    if (raw == null) return [];
    return (raw as List).map((e) => AddOn.fromJson(e)).toList();
  }
}
