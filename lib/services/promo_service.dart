import 'package:supabase_flutter/supabase_flutter.dart';

import '../models/promo.dart';

/// CRUD promo via Supabase.
///
/// Table schema:
/// promos (
///   id uuid pk default gen_random_uuid(),
///   name text not null,
///   description text default '',
///   discount_type text not null check (discount_type in ('percent','fixed')),
///   discount_value numeric not null,
///   max_discount numeric,
///   min_subtotal numeric default 0,
///   scope jsonb default '{"product_ids":[],"category_ids":[],"require_all_products":false}',
///   valid_from timestamptz,
///   valid_until timestamptz,
///   max_usage int,
///   usage_count int default 0,
///   deleted_at timestamptz,
///   created_at timestamptz default now()
/// )
class PromoService {
  PromoService._();

  static final _sb = Supabase.instance.client;

  static const _select =
      'id, name, description, discount_type, discount_value, max_discount, '
      'min_subtotal, scope, valid_from, valid_until, '
      'max_usage, usage_count, deleted_at';

  // ── Fetch ─────────────────────────────────────────────────────────────────

  /// Semua promo aktif (tidak soft-deleted), terbaru dulu.
  static Future<List<Promo>> fetchAll() async {
    final data = await _sb
        .from('promos')
        .select(_select)
        .filter('deleted_at', 'is', null)
        .order('created_at', ascending: false);
    return (data as List).map((e) => Promo.fromJson(e)).toList();
  }

  /// Semua promo aktif, untuk ditampilkan di keranjang.
  static Future<List<Promo>> fetchForCart() async => fetchAll();

  // ── Create ────────────────────────────────────────────────────────────────

  static Future<Promo> create(Promo promo) async {
    final data = await _sb.from('promos').insert(promo.toJson()).select(_select).single();
    return Promo.fromJson(data);
  }

  // ── Update ────────────────────────────────────────────────────────────────

  static Future<Promo> update(Promo promo) async {
    final data = await _sb
        .from('promos')
        .update(promo.toJson())
        .eq('id', promo.id)
        .select(_select)
        .single();
    return Promo.fromJson(data);
  }

  // ── Soft delete ───────────────────────────────────────────────────────────

  static Future<void> softDelete(String id) async {
    await _sb.from('promos').update({'deleted_at': DateTime.now().toIso8601String()}).eq('id', id);
  }

  static Future<void> restore(String id) async {
    await _sb.from('promos').update({'deleted_at': null}).eq('id', id);
  }

  // ── Increment usage ───────────────────────────────────────────────────────

  /// Dipanggil saat transaksi berhasil dan promo dipakai.
  static Future<void> incrementUsage(String id) async {
    await _sb.rpc('increment_promo_usage', params: {'promo_id': id});
  }
}
