import '../models/daily_cash_record.dart';
import '../models/order.dart';
import '../models/transaction.dart';
import 'business_query.dart';
import 'order_service.dart';
import 'transaction_service.dart';

// =============================================================================
// Data classes
// =============================================================================

/// Statistik penjualan dan mutasi berdasarkan tanggal bisnis.
class PeriodStats {
  final DateTime from;
  final DateTime to;
  final List<Order> orders;
  final List<AppTransaction> transactions;

  PeriodStats({
    required this.from,
    required this.to,
    required this.orders,
    required this.transactions,
  });

  // ── Penjualan ──────────────────────────────────────────────────────────────

  late final List<Order> completedOrders = orders
      .where((o) => o.status == OrderStatus.completed)
      .toList();

  double sales(PaymentMethodType method) => completedOrders
      .where((order) => order.paymentMethod == method)
      .fold(0.0, (sum, order) => sum + order.total);

  double get subtotal => completedOrders.fold(0, (s, o) => s + o.subtotal);
  double get revenue => completedOrders.fold(0, (s, o) => s + o.total);
  double get discount => completedOrders.fold(0, (s, o) => s + o.discountAmount);

  int get orderCount => completedOrders.length;

  int countFor(PaymentMethodType method) =>
      completedOrders.where((order) => order.paymentMethod == method).length;

  double? get averageOrder => orderCount == 0 ? null : revenue / orderCount;

  int get itemsSold =>
      completedOrders.fold(0, (s, o) => s + o.items.fold(0, (si, i) => si + i.quantity));

  double get totalCost => completedOrders.fold(0, (s, o) => s + o.totalCost);

  double get grossProfit => revenue - totalCost;

  double get grossMargin => revenue > 0 ? (grossProfit / revenue) * 100 : 0;

  // ── Transaksi ──────────────────────────────────────────────────────────────

  late final List<AppTransaction> activeTransactions = transactions
      .where((t) => t.isActive)
      .toList();

  bool get isEmpty => orders.isEmpty && transactions.isEmpty;

  double amountFor(TransactionType type, {PaymentMethodTx? method}) => activeTransactions
      .where((tx) => tx.type == type && (method == null || tx.paymentMethod == method))
      .fold(0.0, (sum, tx) => sum + tx.amount);

  late final flow = BalanceFlow(this, 0);

  List<({String description, int count, double total})> get expensesByDescription {
    final totals = <String, ({int count, double total})>{};
    for (final tx in activeTransactions) {
      if (tx.type != TransactionType.expense) continue;
      final previous = totals[tx.description];
      totals[tx.description] = (
        count: (previous?.count ?? 0) + 1,
        total: (previous?.total ?? 0) + tx.amount,
      );
    }
    return [
      for (final entry in totals.entries)
        (description: entry.key, count: entry.value.count, total: entry.value.total),
    ]..sort((a, b) => b.total.compareTo(a.total));
  }

  List<PeriodStats> get byDay {
    final days = <DateTime, PeriodStats>{};
    PeriodStats day(DateTime d) =>
        days.putIfAbsent(d, () => PeriodStats(from: d, to: d, orders: [], transactions: []));
    for (final order in orders) {
      day(order.salesDate).orders.add(order);
    }
    for (final tx in transactions) {
      day(tx.businessDate).transactions.add(tx);
    }
    return days.values.toList()..sort((a, b) => a.from.compareTo(b.from));
  }

  // ── Penjualan per produk ───────────────────────────────────────────────────

  Iterable<({Order order, OrderItem item, double omzet})> get soldItems sync* {
    for (final o in completedOrders.reversed) {
      // Bagi diskon pesanan secara proporsional agar jumlah baris sama dengan omzet.
      final base = o.items.fold(0.0, (sum, item) => sum + item.subtotal);
      var cumulative = 0.0;
      var allocated = 0.0;
      for (final (index, item) in o.items.indexed) {
        cumulative += item.subtotal;
        final throughItem = index == o.items.length - 1
            ? o.total
            : base == 0
            ? 0.0
            : (o.total * cumulative / base).roundToDouble();
        final amount = throughItem - allocated;
        allocated = throughItem;
        yield (order: o, item: item, omzet: amount);
      }
    }
  }

  List<ProductSalesSummary> get salesByProduct {
    final map = <String, ProductSalesSummary>{};
    for (final sale in soldItems) {
      final item = sale.item;
      final existing = map[item.productId];
      map[item.productId] = ProductSalesSummary(
        name: item.productName,
        qty: (existing?.qty ?? 0) + item.quantity,
        omzet: (existing?.omzet ?? 0) + sale.omzet,
        hpp: (existing?.hpp ?? 0) + item.costTotal,
      );
    }
    return map.values.toList()..sort((a, b) => b.omzet.compareTo(a.omzet));
  }

  // ── Penjualan per minggu ───────────────────────────────────────────────────

  List<WeeklySales> get salesByWeek {
    if (completedOrders.isEmpty) return [];

    final map = <int, WeeklySales>{}; // key = week number within period
    for (final o in completedOrders) {
      final d = o.salesDate;
      final diff = d.difference(from).inDays;
      final weekNum = (diff / 7).floor();
      final weekStart = from.add(Duration(days: weekNum * 7));
      final weekEnd = weekStart.add(const Duration(days: 6));

      final existing = map[weekNum];
      if (existing != null) {
        map[weekNum] = existing.copyWith(revenue: existing.revenue + o.total);
      } else {
        map[weekNum] = WeeklySales(
          weekNum: weekNum + 1,
          from: weekStart,
          to: weekEnd.isAfter(to) ? to : weekEnd,
          revenue: o.total,
        );
      }
    }
    return map.values.toList()..sort((a, b) => a.weekNum.compareTo(b.weekNum));
  }
}

/// Statistik penjualan satu produk dalam periode.
class ProductSalesSummary {
  final String name;
  final int qty;
  final double omzet;
  final double hpp;
  double get profit => omzet - hpp;

  const ProductSalesSummary({
    required this.name,
    required this.qty,
    required this.omzet,
    required this.hpp,
  });

  double get margin => omzet > 0 ? profit / omzet * 100 : 0;
}

/// Penjualan satu minggu dalam periode.
class WeeklySales {
  final int weekNum;
  final DateTime from;
  final DateTime to;
  final double revenue;

  const WeeklySales({
    required this.weekNum,
    required this.from,
    required this.to,
    required this.revenue,
  });

  WeeklySales copyWith({double? revenue}) =>
      WeeklySales(weekNum: weekNum, from: from, to: to, revenue: revenue ?? this.revenue);
}

/// Uang usaha, termasuk tunai yang sudah diserahkan ke owner saat tutup kas.
class BalanceFlow {
  final double opening;
  final double sales;
  final double income;
  final double expenses;
  final double withdrawals;

  BalanceFlow(PeriodStats stats, this.opening, [PaymentMethodTx? method])
    : sales = switch (method) {
        PaymentMethodTx.cash => stats.sales(PaymentMethodType.cash),
        PaymentMethodTx.qris => stats.sales(PaymentMethodType.qris),
        PaymentMethodTx.bank => 0,
        null => stats.revenue,
      },
      income = stats.amountFor(TransactionType.income, method: method),
      expenses = stats.amountFor(TransactionType.expense, method: method),
      withdrawals = stats.amountFor(TransactionType.ownerWithdrawal, method: method);

  double get change => sales + income - expenses - withdrawals;
  double get closing => opening + change;
}

class FinancialReport {
  final PeriodStats stats;
  final Map<PaymentMethodTx, double> opening;

  FinancialReport(this.stats, this.opening);

  late final total = BalanceFlow(stats, opening.values.fold(0.0, (sum, v) => sum + v));
  late final balances = {
    for (final method in PaymentMethodTx.values)
      if (method != PaymentMethodTx.bank ||
          (opening[method] ?? 0) != 0 ||
          stats.activeTransactions.any((tx) => tx.paymentMethod == method))
        method: BalanceFlow(stats, opening[method] ?? 0, method),
  };
  Map<PaymentMethodTx, double> get closing =>
      balances.map((method, flow) => MapEntry(method, flow.closing));

  /// Hari tanpa aktivitas tidak mereset saldo yang dibawa ke hari berikutnya.
  Iterable<FinancialReport> get byDay sync* {
    var previous = opening;
    for (final day in stats.byDay) {
      final report = FinancialReport(day, previous);
      yield report;
      previous = report.closing;
    }
  }
}

/// Jumlah hari aktif memakai tanggal pesanan, sedangkan setoran dan selisih
/// mengikuti seluruh hasil tutup kas resmi, termasuk hari tanpa pesanan.
class CashClosingSummary {
  final Set<DateTime> activeDays;
  final List<DailyCashRecord> records;

  CashClosingSummary(PeriodStats stats, List<DailyCashRecord> records)
    : activeDays = stats.orders.map((order) => order.salesDate).toSet(),
      records = records.where((record) => record.isFinalized).toList();

  late final unclosedDays = activeDays.difference(records.map((r) => r.businessDate).toSet());
  late final discrepancies = records.where((r) => r.hasVariance).toList();

  double? get variance => _sum((r) => r.cashVariance ?? r.signedVariance);
  double? get deposits => _sum((r) => r.cashDeposited);

  double? _sum(double? Function(DailyCashRecord) amount) {
    if (records.isEmpty) return null;
    var total = 0.0;
    for (final record in records) {
      final value = amount(record);
      if (value == null) return null;
      total += value;
    }
    return total;
  }
}

// =============================================================================
// Service
// =============================================================================

class FinanceService {
  FinanceService._();

  /// Ambil semua data dalam rentang [from]–[to] berdasarkan business_date.
  static Future<PeriodStats> getPeriodStats(DateTime from, DateTime to) async {
    final (orders, transactions) = await (
      OrderService.fetchByDateRange(from, to),
      TransactionService.fetchByDateRange(from, to),
    ).wait;

    return PeriodStats(from: from, to: to, orders: orders, transactions: transactions);
  }

  static Future<FinancialReport> reportFor(PeriodStats stats) async {
    final from = stats.from;
    final previous = DateTime(from.year, from.month, from.day - 1);
    return FinancialReport(stats, await balancesThrough(previous));
  }

  /// Saldo usaha sampai akhir tanggal bisnis, termasuk hari tanpa transaksi.
  static Future<Map<PaymentMethodTx, double>> balancesThrough(DateTime date) async {
    final (sales, movements) = await (
      fetchBusinessRows(
        table: 'orders',
        to: date,
        columns: 'payment_method,total',
        filters: {'status': 'completed'},
        parse: (row) => (
          PaymentMethodTx.fromValue(row['payment_method'] as String? ?? 'cash'),
          (row['total'] as num).toDouble(),
        ),
      ),
      fetchBusinessRows(
        table: 'transactions',
        to: date,
        columns: 'payment_method,transaction_type,amount',
        activeOnly: true,
        parse: (row) {
          final type = TransactionType.fromValue(row['transaction_type'] as String);
          final amount = (row['amount'] as num).toDouble();
          return (
            PaymentMethodTx.fromValue(row['payment_method'] as String),
            type.isCredit ? amount : -amount,
          );
        },
      ),
    ).wait;
    final balances = <PaymentMethodTx, double>{};
    for (final (method, amount) in sales.followedBy(movements)) {
      balances[method] = (balances[method] ?? 0) + amount;
    }
    return balances;
  }
}
