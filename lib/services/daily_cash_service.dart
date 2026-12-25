import 'package:supabase_flutter/supabase_flutter.dart';

import '../models/cashier_daily_summary.dart';
import 'business_query.dart';

class DailyCashService {
  DailyCashService._();

  static final _sb = Supabase.instance.client;

  static Future<CashierDailySummary> summary(DateTime day) async {
    final data = await _sb.rpc<Map<String, dynamic>>(
      'get_cashier_daily_summary',
      params: {'p_date': dateKey(day)},
    );
    return CashierDailySummary.fromJson(data);
  }
}
