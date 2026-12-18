import '../helpers/date_helper.dart';
import 'order.dart';
import 'transaction.dart';

/// Sealed class untuk item di timeline gabungan (order + transaksi).
/// Dipakai di TransactionsScreen untuk merge & sort dua sumber data.
sealed class TimelineEntry {
  DateTime get createdAt;
  DateTime get businessDate;
  String get paymentMethodLabel;
}

final class OrderEntry extends TimelineEntry {
  final Order order;
  OrderEntry(this.order);

  @override
  DateTime get createdAt => order.createdAt;

  @override
  DateTime get businessDate =>
      order.businessDate ?? getBusinessDate(order.createdAt.toUtc());

  @override
  String get paymentMethodLabel => order.paymentMethod.label;
}

final class TransactionEntry extends TimelineEntry {
  final AppTransaction tx;
  TransactionEntry(this.tx);

  @override
  DateTime get createdAt => tx.createdAt;

  @override
  DateTime get businessDate => tx.businessDate;

  @override
  String get paymentMethodLabel => tx.paymentMethod.label;
}

/// Merge + sort dua list ke timeline gabungan, terbaru di atas.
List<TimelineEntry> buildTimeline(
  List<Order> orders,
  List<AppTransaction> transactions,
) {
  final entries = <TimelineEntry>[
    ...orders.map(OrderEntry.new),
    ...transactions.map(TransactionEntry.new),
  ];
  entries.sort((a, b) => b.createdAt.compareTo(a.createdAt));
  return entries;
}

/// Group timeline entries by business_date.
/// Return: list of (businessDate, entries) sorted terbaru dulu.
List<(DateTime date, List<TimelineEntry> entries)> groupByDate(
    List<TimelineEntry> entries) {
  final map = <String, (DateTime, List<TimelineEntry>)>{};
  for (final e in entries) {
    final d = e.businessDate;
    final key = '${d.year}-${d.month}-${d.day}';
    if (map.containsKey(key)) {
      map[key]!.$2.add(e);
    } else {
      map[key] = (d, [e]);
    }
  }
  final sorted = map.values.toList()
    ..sort((a, b) => b.$1.compareTo(a.$1));
  return sorted;
}
