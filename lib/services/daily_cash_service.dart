import 'package:supabase_flutter/supabase_flutter.dart';

import '../models/cashier_daily_summary.dart';
import '../models/daily_cash_record.dart';
import 'business_query.dart';

class DailyCashService {
  DailyCashService._();

  static final _sb = Supabase.instance.client;

  static String _dateOnly(DateTime day) => day.toIso8601String().split('T').first;

  static Future<CashierDailySummary> summary(DateTime day) async {
    final data = await _sb.rpc<Map<String, dynamic>>(
      'get_cashier_daily_summary',
      params: {'p_date': _dateOnly(day)},
    );
    return CashierDailySummary.fromJson(data);
  }

  /// Khusus admin. Membuka laporan tidak membuat catatan kas.
  static Future<DailyCashRecord?> fetchByDate(DateTime day) async {
    final data = await _sb
        .from('daily_cash_records')
        .select()
        .eq('business_date', _dateOnly(day))
        .maybeSingle();
    return data == null ? null : DailyCashRecord.fromJson(data);
  }

  static Future<List<DailyCashRecord>> finalizedForPeriod(
    DateTime from,
    DateTime to, {
    CashierDailySummary? drawer,
  }) async {
    final records = await fetchBusinessRows(
      table: 'daily_cash_records',
      from: from,
      to: to,
      filters: {'is_finalized': true},
      parse: DailyCashRecord.fromJson,
    );
    if (drawer != null && drawer.isFinalized != records.isNotEmpty) {
      throw StateError('Status tutup kas berubah. Buka ulang laporan.');
    }
    return records..sort((a, b) => a.businessDate.compareTo(b.businessDate));
  }

  static Future<void> finalize({
    required CashierDailySummary summary,
    required double closingCashActual,
    required double floatCash,
    required String notes,
  }) async {
    await _sb.rpc(
      'finalize_daily_cash',
      params: {
        'p_date': _dateOnly(summary.date),
        'p_actual': closingCashActual,
        'p_float': floatCash,
        'p_expected': summary.expectedCash,
        'p_notes': notes,
      },
    );
  }
}
