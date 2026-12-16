import 'package:supabase_flutter/supabase_flutter.dart';

import '../helpers/date_helper.dart';
import '../models/transaction.dart';

/// Service untuk CRUD tabel `transactions`.
///
/// Aturan penting:
/// - Tidak ada hard delete — semua pembatalan pakai soft delete (deleted_at).
/// - business_date dihitung otomatis dari timestamp WIB dengan cut-off 06:00.
/// - Semua query pakai business_date bukan created_at untuk grouping laporan.
class TransactionService {
  TransactionService._();

  static final _sb = Supabase.instance.client;

  static const _select =
      'id, transaction_type, amount, description, payment_method, '
      'transaction_date, business_date, created_by, '
      'deleted_at, cancelled_reason, created_at, updated_at';

  // ── Create ──────────────────────────────────────────────────────────────────

  /// Simpan transaksi baru. [businessDate] dihitung dari waktu sekarang
  /// kecuali owner memilih tanggal berbeda — dalam hal itu [transactionDate]
  /// dipakai juga sebagai [businessDate].
  static Future<AppTransaction> create({
    required TransactionType type,
    required double amount,
    required String description,
    required PaymentMethodTx paymentMethod,
    DateTime? transactionDate, // default: hari ini
  }) async {
    final user = _sb.auth.currentUser;
    final now = DateTime.now().toUtc();
    final txDate = transactionDate ?? now;

    // business_date ikut transactionDate kalau owner memilih tanggal manual,
    // supaya transaksi muncul di report tanggal yang dipilih.
    final bDate = transactionDate != null
        ? DateTime(txDate.year, txDate.month, txDate.day)
        : getBusinessDate(now);

    final payload = {
      'transaction_type': type.value,
      'amount': amount,
      'description': description.trim(),
      'payment_method': paymentMethod.value,
      'transaction_date': _dateOnly(txDate),
      'business_date': _dateOnly(bDate),
      'created_by': user?.id,
    };

    final data = await _sb
        .from('transactions')
        .insert(payload)
        .select(_select)
        .single();

    return AppTransaction.fromJson(data);
  }

  // ── Fetch by business date ───────────────────────────────────────────────────

  /// Ambil semua transaksi (aktif + cancelled) untuk 1 hari bisnis.
  /// Caller bisa filter aktif saja dengan `.where((t) => t.isActive)`.
  static Future<List<AppTransaction>> fetchByBusinessDate(
      DateTime businessDate) async {
    final dateStr = _dateOnly(businessDate);
    final data = await _sb
        .from('transactions')
        .select(_select)
        .eq('business_date', dateStr)
        .order('created_at', ascending: false);

    return (data as List).map((e) => AppTransaction.fromJson(e)).toList();
  }

  // ── Fetch by business month ──────────────────────────────────────────────────

  /// Ambil semua transaksi dalam 1 bulan berdasarkan business_date.
  /// [year] dan [month] mengacu ke tahun/bulan kalender WIB.
  static Future<List<AppTransaction>> fetchByBusinessMonth(
      int year, int month) async {
    // Rentang business_date: 1 bulan penuh
    final from = '$year-${month.toString().padLeft(2, '0')}-01';
    // Hitung hari terakhir bulan
    final lastDay = DateTime(year, month + 1, 0).day;
    final to = '$year-${month.toString().padLeft(2, '0')}-$lastDay';

    final data = await _sb
        .from('transactions')
        .select(_select)
        .gte('business_date', from)
        .lte('business_date', to)
        .order('created_at', ascending: false);

    return (data as List).map((e) => AppTransaction.fromJson(e)).toList();
  }

  // ── Fetch by business date range ─────────────────────────────────────────────

  /// Ambil semua transaksi antara [from] dan [to] (inklusif, berdasarkan business_date).
  static Future<List<AppTransaction>> fetchByDateRange(
      DateTime from, DateTime to) async {
    final data = await _sb
        .from('transactions')
        .select(_select)
        .gte('business_date', _dateOnly(from))
        .lte('business_date', _dateOnly(to))
        .order('created_at', ascending: false);

    return (data as List).map((e) => AppTransaction.fromJson(e)).toList();
  }

  // ── Fetch all (untuk posisi uang real-time) ──────────────────────────────────

  /// Ambil SEMUA transaksi aktif (tidak soft-deleted) untuk kalkulasi
  /// posisi uang real-time. Hanya fetch kolom yang diperlukan.
  static Future<List<AppTransaction>> fetchAllActive() async {
    final data = await _sb
        .from('transactions')
        .select(_select)
        .filter('deleted_at', 'is', null)
        .order('created_at', ascending: false);

    return (data as List).map((e) => AppTransaction.fromJson(e)).toList();
  }

  // ── Autocomplete descriptions ────────────────────────────────────────────────

  /// Ambil daftar deskripsi unik untuk autocomplete form input.
  /// Filter per [type] supaya saran relevan (expense → saran pengeluaran saja).
  /// Return: list of (description, count) sorted by count desc.
  static Future<List<(String description, int count)>> fetchDescriptionSuggestions(
      TransactionType type) async {
    // Fetch recent 200 aktif, group di Dart (lebih fleksibel dari GROUP BY di Supabase)
    final data = await _sb
        .from('transactions')
        .select('description')
        .eq('transaction_type', type.value)
        .filter('deleted_at', 'is', null)
        .order('created_at', ascending: false)
        .limit(200);

    final counts = <String, int>{};
    for (final row in (data as List)) {
      final desc = (row['description'] as String).trim();
      counts[desc] = (counts[desc] ?? 0) + 1;
    }

    final sorted = counts.entries.toList()
      ..sort((a, b) => b.value.compareTo(a.value));

    return sorted.map((e) => (e.key, e.value)).toList();
  }

  // ── Soft delete (batalkan) ───────────────────────────────────────────────────

  /// Batalkan transaksi. Data tetap ada di DB dengan deleted_at terisi.
  /// Transaksi yang dibatalkan tidak dihitung di laporan tapi tetap terlihat.
  static Future<AppTransaction> cancel(String id,
      {required String reason}) async {
    final now = DateTime.now().toIso8601String();
    final data = await _sb
        .from('transactions')
        .update({
          'deleted_at': now,
          'cancelled_reason': reason.trim(),
        })
        .eq('id', id)
        .select(_select)
        .single();

    return AppTransaction.fromJson(data);
  }

  // ── Fetch available months ───────────────────────────────────────────────────

  /// Bulan-bulan yang punya data transaksi, untuk dropdown pilih bulan.
  static Future<List<(int year, int month)>> fetchAvailableMonths() async {
    final data = await _sb
        .from('transactions')
        .select('business_date')
        .filter('deleted_at', 'is', null)
        .order('business_date', ascending: false);

    final seen = <String>{};
    final months = <(int, int)>[];

    // Selalu masukkan bulan ini
    final now = todayBusinessDate();
    final thisKey = '${now.year}-${now.month}';
    seen.add(thisKey);
    months.add((now.year, now.month));

    for (final row in (data as List)) {
      final d = DateTime.parse(row['business_date'] as String);
      final key = '${d.year}-${d.month}';
      if (seen.add(key)) months.add((d.year, d.month));
    }

    return months;
  }

  // ── Helpers ──────────────────────────────────────────────────────────────────

  static String _dateOnly(DateTime dt) =>
      '${dt.year}-${dt.month.toString().padLeft(2, '0')}-${dt.day.toString().padLeft(2, '0')}';
}
