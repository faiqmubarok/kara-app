import '../helpers/date_helper.dart';
import 'product.dart';

enum ProductBadge { bestSeller, newest }

class ProductRanking {
  const ProductRanking({required this.asOf, required this.bestSellerId});

  final DateTime asOf;
  final String? bestSellerId;

  static const lifetime = Duration(days: 30);
  static const cacheDuration = Duration(minutes: 5);

  bool isFresh(DateTime now) =>
      !now.isBefore(asOf) &&
      now.isBefore(asOf.add(cacheDuration)) &&
      now.isBefore(businessDayEnd(getBusinessDate(asOf.toUtc())));

  List<ProductBadge> badgesFor(Product product, DateTime now) {
    final created = product.createdAt;
    return [
      if (product.id == bestSellerId && isFresh(now)) ProductBadge.bestSeller,
      if (created != null && !now.isBefore(created) && now.isBefore(created.add(lifetime)))
        ProductBadge.newest,
    ];
  }

  Duration nextRefresh(Iterable<Product> products, DateTime now) {
    var next = asOf.add(cacheDuration);
    final cutoff = businessDayEnd(getBusinessDate(asOf.toUtc()));
    if (cutoff.isBefore(next)) next = cutoff;
    for (final product in products) {
      final expiry = product.createdAt?.add(lifetime);
      if (expiry != null && expiry.isAfter(now) && expiry.isBefore(next)) next = expiry;
    }
    return next.difference(now);
  }
}
