import 'package:supabase_flutter/supabase_flutter.dart';

String dateKey(DateTime day) => day.toIso8601String().split('T').first;

/// Tanggal bisnis inklusif. Urutan stabil saat waktu pencatatan sama.
Future<List<T>> fetchBusinessRows<T>({
  required String table,
  required DateTime to,
  DateTime? from,
  String columns = '*',
  Map<String, Object> filters = const {},
  bool activeOnly = false,
  required T Function(Map<String, dynamic>) parse,
}) async {
  const size = 500;
  final rows = <T>[];
  while (true) {
    var query = Supabase.instance.client
        .from(table)
        .select(columns)
        .lte('business_date', dateKey(to));
    if (from != null) query = query.gte('business_date', dateKey(from));
    if (filters.isNotEmpty) query = query.match(filters);
    if (activeOnly) query = query.isFilter('deleted_at', null);
    final page = await query
        .order('created_at', ascending: true)
        .order('id', ascending: true)
        .range(rows.length, rows.length + size - 1);
    rows.addAll(page.map(parse));
    if (page.length < size) return rows.reversed.toList();
  }
}

Future<DateTime?> previousActivity(String table, DateTime before, {String? status}) async {
  var query = Supabase.instance.client
      .from(table)
      .select('business_date')
      .lt('business_date', dateKey(before));
  if (status != null) query = query.eq('status', status);
  final row = await query.order('business_date', ascending: false).limit(1).maybeSingle();
  return row == null ? null : DateTime.parse(row['business_date'] as String);
}
