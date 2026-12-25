import 'package:supabase_flutter/supabase_flutter.dart';

import '../models/cash.dart';
import '../models/cash_statement.dart';
import 'business_query.dart';

class CashService {
  CashService._();
  static final _sb = Supabase.instance.client;

  static Future<Map<CashAccount, double>> balances(DateTime day) async => CashAccount.balances(
    await _sb.rpc<Map<String, dynamic>>('cash_balances', params: {'p_date': dateKey(day)}),
  );

  static Future<MonthlyMovements> movements(DateTime month) async => MonthlyMovements.fromJson(
    await _sb.rpc<Map<String, dynamic>>(
      'monthly_cash_movements',
      params: {'p_month': dateKey(DateTime(month.year, month.month))},
    ),
  );

  static Future<void> transfer({
    required String id,
    required CashAccount from,
    required CashAccount to,
    required double amount,
    required double fee,
    required String notes,
  }) async {
    await _sb.rpc(
      'transfer_cash',
      params: {
        'p_id': id,
        'p_source': from.code,
        'p_destination': to.code,
        'p_amount': amount,
        'p_fee': fee,
        'p_notes': notes,
      },
    );
  }

  static Future<List<CashTransfer>> transfers(DateTime from, DateTime to) => fetchBusinessRows(
    table: 'cash_transfers',
    from: from,
    to: to,
    filters: const {'kind': 'transfer', 'status': 'confirmed'},
    parse: CashTransfer.fromJson,
  );

  static String message(Object error) => switch (error) {
    PostgrestException(:final message) => switch (message) {
      'insufficient_cash' => 'Saldo sumber tidak mencukupi.',
      'reason_required' => 'Isi alasan perubahan.',
      'refresh_required' => 'Data berubah. Muat ulang sebelum melanjutkan.',
      _ => 'Periksa riwayat sebelum mencoba lagi.',
    },
    _ => 'Periksa koneksi dan muat ulang riwayat.',
  };
}
