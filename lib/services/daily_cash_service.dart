import 'package:supabase_flutter/supabase_flutter.dart';

import '../models/daily_cash_record.dart';

/// Service untuk CRUD tabel `daily_cash_records`.
///
/// Aturan penting:
/// - 1 record per business_date (UNIQUE constraint di DB).
/// - Setelah is_finalized = true, semua kolom TIDAK bisa diubah lagi.
/// - float_cash dari hari ini menjadi opening_cash hari besok.
class DailyCashService {
  DailyCashService._();

  static final _sb = Supabase.instance.client;

  static const _select =
      'id, business_date, opening_cash, closing_cash_actual, '
      'closing_cash_expected, cash_variance, cash_deposited, '
      'float_cash, is_finalized, finalized_at, finalized_by, '
      'notes, created_at, updated_at';

  // ── Get or create ──────────────────────────────────────────────────────────

  /// Ambil record untuk [businessDate]. Kalau belum ada, buat baru dengan
  /// opening_cash dihitung dari akumulasi semua transaksi cash sebelum hari ini.
  /// Pendekatan ini aman untuk hari libur / tutup kas tidak berurutan.
  static Future<DailyCashRecord> getOrCreate(DateTime businessDate) async {
    final dateStr = _dateOnly(businessDate);

    // Kalau sudah ada, return langsung
    final existing = await _sb
        .from('daily_cash_records')
        .select(_select)
        .eq('business_date', dateStr)
        .maybeSingle();

    if (existing != null) {
      return DailyCashRecord.fromJson(existing);
    }

    // Hitung opening_cash = akumulasi semua cash masuk - cash keluar
    // dari SEMUA transaksi sebelum businessDate (tidak peduli hari libur)
    final openingCash = await _calcOpeningCash(businessDate);

    // Buat record baru
    final inserted = await _sb
        .from('daily_cash_records')
        .insert({
          'business_date': dateStr,
          'opening_cash': openingCash,
          'float_cash': 200000, // default, owner bisa ubah sebelum finalisasi
        })
        .select(_select)
        .single();

    return DailyCashRecord.fromJson(inserted);
  }

  /// Hitung kas awal hari [businessDate] dari akumulasi semua transaksi
  /// cash sebelum tanggal tersebut (all-time, tidak tergantung chain harian).
  static Future<double> _calcOpeningCash(DateTime businessDate) async {
    final dateStr = _dateOnly(businessDate);

    // Sum penjualan cash sebelum businessDate
    final ordersData = await _sb
        .from('orders')
        .select('total')
        .eq('payment_method', 'cash')
        .eq('status', 'completed')
        .lt('business_date', dateStr);

    final salesCash = (ordersData as List).fold(
      0.0,
      (s, row) => s + (row['total'] as num).toDouble(),
    );

    // Sum transaksi cash (income, expense, withdrawal) sebelum businessDate
    final txData = await _sb
        .from('transactions')
        .select('transaction_type, amount')
        .eq('payment_method', 'cash')
        .filter('deleted_at', 'is', null)
        .lt('business_date', dateStr);

    double incomeCash = 0;
    double expenseCash = 0;
    double withdrawalCash = 0;

    for (final row in (txData as List)) {
      final amount = (row['amount'] as num).toDouble();
      switch (row['transaction_type'] as String) {
        case 'income':
          incomeCash += amount;
        case 'expense':
          expenseCash += amount;
        case 'owner_withdrawal':
          withdrawalCash += amount;
      }
    }

    return salesCash + incomeCash - expenseCash - withdrawalCash;
  }

  // ── Fetch by date ──────────────────────────────────────────────────────────

  static Future<DailyCashRecord?> fetchByDate(DateTime businessDate) async {
    final data = await _sb
        .from('daily_cash_records')
        .select(_select)
        .eq('business_date', _dateOnly(businessDate))
        .maybeSingle();
    if (data == null) return null;
    return DailyCashRecord.fromJson(data);
  }

  // ── Update (sebelum finalisasi) ────────────────────────────────────────────

  /// Update closing_cash_actual dan/atau float_cash.
  /// Hanya boleh kalau is_finalized = false.
  /// [closingCashExpected] dihitung dan disimpan sekalian.
  static Future<DailyCashRecord> updateClosing({
    required String id,
    required double closingCashActual,
    required double closingCashExpected,
    required double floatCash,
    String? notes,
  }) async {
    final variance = closingCashActual - closingCashExpected;
    final deposited = closingCashActual - floatCash;

    final data = await _sb
        .from('daily_cash_records')
        .update({
          'closing_cash_actual': closingCashActual,
          'closing_cash_expected': closingCashExpected,
          'cash_variance': variance,
          'cash_deposited': deposited,
          'float_cash': floatCash,
          if (notes != null) 'notes': notes,
        })
        .eq('id', id)
        .eq('is_finalized', false) // guard: tidak bisa update kalau sudah final
        .select(_select)
        .maybeSingle();

    if (data == null) {
      throw Exception('Gagal update: record mungkin sudah difinalisasi atau tidak ditemukan.');
    }
    return DailyCashRecord.fromJson(data);
  }

  /// Update hanya float_cash (kas kembalian besok) sebelum finalisasi.
  static Future<DailyCashRecord> updateFloatCash({
    required String id,
    required double floatCash,
  }) async {
    final data = await _sb
        .from('daily_cash_records')
        .update({'float_cash': floatCash})
        .eq('id', id)
        .eq('is_finalized', false)
        .select(_select)
        .maybeSingle();

    if (data == null) {
      throw Exception('Gagal update float cash: sudah difinalisasi atau tidak ditemukan.');
    }
    return DailyCashRecord.fromJson(data);
  }

  // ── Finalisasi ─────────────────────────────────────────────────────────────

  /// Finalisasi tutup kas harian. Setelah ini data LOCKED.
  /// Juga otomatis membuat record untuk hari berikutnya dengan
  /// opening_cash = float_cash hari ini.
  static Future<DailyCashRecord> finalize({
    required String id,
    required String finalizedBy,
    required double closingCashActual,
    required double closingCashExpected,
    required double floatCash,
    String? notes,
  }) async {
    final now = DateTime.now().toIso8601String();
    final variance = closingCashActual - closingCashExpected;
    final deposited = closingCashActual - floatCash;

    final data = await _sb
        .from('daily_cash_records')
        .update({
          'closing_cash_actual': closingCashActual,
          'closing_cash_expected': closingCashExpected,
          'cash_variance': variance,
          'cash_deposited': deposited,
          'float_cash': floatCash,
          'is_finalized': true,
          'finalized_at': now,
          'finalized_by': finalizedBy,
          if (notes != null && notes.isNotEmpty) 'notes': notes,
        })
        .eq('id', id)
        .eq('is_finalized', false) // idempotency guard
        .select(_select)
        .maybeSingle();

    if (data == null) {
      throw Exception('Gagal finalisasi: sudah difinalisasi atau record tidak ditemukan.');
    }

    return DailyCashRecord.fromJson(data);
  }

  // ── Fetch range (untuk laporan) ────────────────────────────────────────────

  static Future<List<DailyCashRecord>> fetchByMonth(int year, int month) async {
    final from = '$year-${month.toString().padLeft(2, '0')}-01';
    final lastDay = DateTime(year, month + 1, 0).day;
    final to = '$year-${month.toString().padLeft(2, '0')}-${lastDay.toString().padLeft(2, '0')}';

    final data = await _sb
        .from('daily_cash_records')
        .select(_select)
        .gte('business_date', from)
        .lte('business_date', to)
        .order('business_date', ascending: false);

    return (data as List).map((e) => DailyCashRecord.fromJson(e)).toList();
  }

  // ── Helpers ────────────────────────────────────────────────────────────────

  static String _dateOnly(DateTime dt) =>
      '${dt.year}-${dt.month.toString().padLeft(2, '0')}-${dt.day.toString().padLeft(2, '0')}';
}
