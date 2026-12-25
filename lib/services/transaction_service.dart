import 'package:supabase_flutter/supabase_flutter.dart';

import '../helpers/date_helper.dart';
import '../models/cash.dart';
import '../models/transaction.dart';
import 'business_query.dart';

class TransactionService {
  TransactionService._();

  static final _sb = Supabase.instance.client;

  static Future<AppTransaction> create({
    required TransactionType type,
    required double amount,
    required String description,
    required CashAccount account,
    required String id,
    CashCategory? category,
    DateTime? transactionDate,
  }) async {
    final day = dateKey(transactionDate ?? todayBusinessDate());
    final data = await _sb
        .rpc(
          'post_cash_transaction',
          params: {
            'p_id': id,
            'p_type': type.value,
            'p_amount': amount,
            'p_description': description.trim(),
            'p_account': account.code,
            'p_date': day,
            'p_category': category?.label,
          },
        )
        .single();
    return AppTransaction.fromJson(data);
  }

  static Future<List<AppTransaction>> fetchByBusinessDate(DateTime day) =>
      fetchByDateRange(day, day);

  /// Termasuk pembatalan untuk riwayat. Laporan hanya menghitung transaksi aktif.
  static Future<List<AppTransaction>> fetchByDateRange(DateTime from, DateTime to) =>
      fetchBusinessRows(table: 'transactions', from: from, to: to, parse: AppTransaction.fromJson);

  static Future<DateTime?> previousMonthWithActivity(DateTime month) async {
    final dates = await Future.wait([
      previousActivity('pos_orders', month),
      previousActivity('transactions', month),
      previousActivity('cash_transfers', month),
    ]);
    return (dates.nonNulls.toList()..sort()).lastOrNull;
  }

  static Future<void> review(
    AppTransaction tx,
    String action, {
    required String reason,
    String? description,
    CashCategory? category,
    double? amount,
  }) async {
    await _sb.rpc(
      'review_cash_transaction',
      params: {
        'p_id': tx.id,
        'p_action': action,
        'p_reason': reason,
        'p_description': description,
        'p_category': category?.label,
        'p_amount': amount,
        'p_version': tx.updatedAt.toUtc().toIso8601String(),
      },
    );
  }

  static Future<List<Map<String, dynamic>>> reviews(String id) =>
      _sb.from('cash_reviews').select().eq('transaction_id', id).order('created_at');
}
