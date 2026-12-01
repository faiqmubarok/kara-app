import 'package:supabase_flutter/supabase_flutter.dart';
import '../models/category.dart';

/// CRUD kategori via Supabase.
/// Table: categories (id uuid, name text, order int, deleted_at timestamptz)
class CategoryService {
  CategoryService._();

  static final _sb = Supabase.instance.client;

  // ── Fetch ─────────────────────────────────────────────────────────────────

  /// Ambil semua kategori yang belum dihapus, urut by order.
  static Future<List<Category>> fetchAll() async {
    final data = await _sb
        .from('categories')
        .select('id, name, order, deleted_at')
        .filter('deleted_at', 'is', null)
        .order('order', ascending: true);

    return (data as List).map((e) => Category.fromJson(e)).toList();
  }

  // ── Create ────────────────────────────────────────────────────────────────

  static Future<Category> create(String name, int order) async {
    final data = await _sb
        .from('categories')
        .insert({'name': name, 'order': order})
        .select('id, name, order, deleted_at')
        .single();

    return Category.fromJson(data);
  }

  // ── Update name ───────────────────────────────────────────────────────────

  static Future<void> updateName(String id, String name) async {
    await _sb
        .from('categories')
        .update({'name': name})
        .eq('id', id);
  }

  // ── Reorder ───────────────────────────────────────────────────────────────

  /// Simpan urutan baru untuk seluruh list setelah drag & drop.
  static Future<void> reorder(List<Category> categories) async {
    // Update order satu per satu secara paralel.
    // upsert tidak dipakai karena bisa trigger insert jika kolom NOT NULL
    // tidak semua disertakan.
    await Future.wait(
      categories.asMap().entries.map(
            (e) => _sb
                .from('categories')
                .update({'order': e.key})
                .eq('id', e.value.id),
          ),
    );
  }

  // ── Soft delete ───────────────────────────────────────────────────────────

  static Future<void> softDelete(String id) async {
    await _sb
        .from('categories')
        .update({'deleted_at': DateTime.now().toIso8601String()})
        .eq('id', id);
  }

  // ── Restore (undo soft delete) ────────────────────────────────────────────

  static Future<void> restore(String id) async {
    await _sb
        .from('categories')
        .update({'deleted_at': null})
        .eq('id', id);
  }
}
