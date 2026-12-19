import 'package:supabase_flutter/supabase_flutter.dart';

import '../helpers/date_helper.dart';
import '../models/transaction.dart';
import 'business_query.dart';

class TransactionService {
  TransactionService._();

  static final _sb = Supabase.instance.client;

  static Future<AppTransaction> create({
    required TransactionType type,
    required double amount,
    required String description,
    required PaymentMethodTx paymentMethod,
    DateTime? transactionDate,
  }) async {
    final day = dateKey(transactionDate ?? todayBusinessDate());
    final data = await _sb
        .from('transactions')
        .insert({
          'transaction_type': type.value,
          'amount': amount,
          'description': description.trim(),
          'payment_method': paymentMethod.value,
          'transaction_date': day,
          'business_date': day,
          'created_by': _sb.auth.currentUser?.id,
        })
        .select()
        .single();
    return AppTransaction.fromJson(data);
  }

  static Future<List<AppTransaction>> fetchByBusinessDate(DateTime day) =>
      fetchByDateRange(day, day);

  /// Termasuk pembatalan untuk riwayat. Laporan hanya menghitung transaksi aktif.
  static Future<List<AppTransaction>> fetchByDateRange(DateTime from, DateTime to) =>
      fetchBusinessRows(table: 'transactions', from: from, to: to, parse: AppTransaction.fromJson);

  static Future<DateTime?> previousMonthWithActivity(DateTime month) async {
    final (order, tx) = await (
      previousActivity('orders', month),
      previousActivity('transactions', month),
    ).wait;
    if (order == null) return tx;
    return tx != null && tx.isAfter(order) ? tx : order;
  }

  static Future<AppTransaction> cancel(String id, {required String reason}) async {
    final data = await _sb
        .from('transactions')
        .update({
          'deleted_at': DateTime.now().toUtc().toIso8601String(),
          'cancelled_reason': reason.trim(),
        })
        .eq('id', id)
        .isFilter('deleted_at', null)
        .select()
        .single();
    return AppTransaction.fromJson(data);
  }
}
