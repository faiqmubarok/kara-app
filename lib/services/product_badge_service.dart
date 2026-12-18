import 'package:supabase_flutter/supabase_flutter.dart';

import '../models/product_badge.dart';

class ProductBadgeService {
  ProductBadgeService._();

  static ProductRanking? _cache;
  static final _elapsed = Stopwatch();
  static int _generation = 0;

  static DateTime get now => _cache?.asOf.add(_elapsed.elapsed) ?? DateTime.now().toUtc();

  static void invalidate() {
    _generation++;
    _cache = null;
  }

  static Future<ProductRanking> fetch({bool force = false}) async {
    final cached = _cache;
    if (!force && cached != null && cached.isFresh(now)) return cached;
    final generation = ++_generation;
    final data = await Supabase.instance.client
        .rpc<Map<String, dynamic>>('get_product_badges')
        .timeout(const Duration(seconds: 10));
    final result = ProductRanking(
      asOf: DateTime.parse(data['as_of'] as String).toUtc(),
      bestSellerId: data['best_seller_id'] as String?,
    );
    if (generation == _generation) {
      _cache = result;
      _elapsed
        ..reset()
        ..start();
    }
    return result;
  }
}
