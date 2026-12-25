import 'order.dart';
import 'cash.dart';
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
  DateTime get businessDate => order.salesDate;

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

final class TransferEntry extends TimelineEntry {
  final CashTransfer transfer;
  TransferEntry(this.transfer);
  @override
  DateTime get createdAt => transfer.createdAt;
  @override
  DateTime get businessDate => transfer.businessDate;
  @override
  String get paymentMethodLabel => 'Pindah Kas';
}

List<TimelineEntry> buildTimeline(
  List<Order> orders,
  List<AppTransaction> transactions, [
  List<CashTransfer> transfers = const [],
]) {
  final entries = <TimelineEntry>[
    ...orders.map(OrderEntry.new),
    ...transactions.map(TransactionEntry.new),
    ...transfers.map(TransferEntry.new),
  ];
  entries.sort((a, b) => b.createdAt.compareTo(a.createdAt));
  return entries;
}

/// Group timeline entries by business_date.
/// Return: list of (businessDate, entries) sorted terbaru dulu.
List<(DateTime date, List<TimelineEntry> entries)> groupByDate(List<TimelineEntry> entries) {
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
  final sorted = map.values.toList()..sort((a, b) => b.$1.compareTo(a.$1));
  return sorted;
}
