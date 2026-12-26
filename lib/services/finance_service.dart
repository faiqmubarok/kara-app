import '../models/order.dart';
import '../models/transaction.dart';
import '../models/cash.dart';
import '../helpers/date_helper.dart';
import 'cash_service.dart';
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
  final List<CashTransfer> transfers;

  PeriodStats({
    required this.from,
    required this.to,
    required this.orders,
    required this.transactions,
    this.transfers = const [],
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

  bool get isEmpty => orders.isEmpty && transactions.isEmpty && transfers.isEmpty;

  Map<String, double> get withdrawalsByOwner {
    final result = <String, double>{};
    for (final tx in activeTransactions.where((tx) => tx.type == TransactionType.ownerWithdrawal)) {
      result.update(tx.creator, (v) => v + tx.amount, ifAbsent: () => tx.amount);
    }
    return result;
  }

  double amountFor(TransactionType type, {PaymentMethodTx? method}) => activeTransactions
      .where((tx) => tx.type == type && (method == null || tx.paymentMethod == method))
      .fold(0.0, (sum, tx) => sum + tx.amount);

  late final flow = BalanceFlow(this, 0);

  // Belanja stok sudah dibebankan melalui HPP saat produk terjual.
  late final profit = ProfitSummary(
    activeTransactions,
    grossProfit,
    missingCost: completedOrders.any(
      (o) => o.items.isEmpty || o.items.any((i) => i.costTotal <= 0),
    ),
  );
  double get netProfit => profit.net;
  double get netMargin => revenue > 0 ? netProfit / revenue * 100 : 0;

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
    PeriodStats day(DateTime d) => days.putIfAbsent(
      d,
      () => PeriodStats(from: d, to: d, orders: [], transactions: [], transfers: []),
    );
    for (final transfer in transfers) {
      day(transfer.businessDate).transfers.add(transfer);
    }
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
      if (o.hasItemDiscounts) {
        for (final item in o.items) {
          yield (order: o, item: item, omzet: item.subtotal - item.discountAmount!);
        }
        continue;
      }
      // Pesanan lama tidak menyimpan cakupan promo saat transaksi.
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
        discount: (existing?.discount ?? 0) + item.subtotal - sale.omzet,
        missingCost: (existing?.missingCost ?? false) || item.costTotal <= 0,
      );
    }
    return map.values.toList()..sort((a, b) => b.omzet.compareTo(a.omzet));
  }

  /// Interval 1–7, 8–14, dst. Gunakan tanggal bisnis, termasuk minggu tanpa penjualan.
  late final weeks = _groupWeeks();

  List<PeriodStats> _groupWeeks() {
    DateTime date(int offset) => DateTime(from.year, from.month, from.day + offset);
    final result = [
      for (var i = 0; !date(i).isAfter(to); i += 7)
        PeriodStats(
          from: date(i),
          to: date(i + 6).isAfter(to) ? to : date(i + 6),
          orders: [],
          transactions: [],
        ),
    ];
    final start = DateTime.utc(from.year, from.month, from.day);
    PeriodStats week(DateTime d) {
      final date = DateTime.utc(d.year, d.month, d.day);
      return result[date.difference(start).inDays ~/ 7];
    }

    for (final o in completedOrders) {
      week(o.salesDate).orders.add(o);
    }
    for (final tx in activeTransactions) {
      week(tx.businessDate).transactions.add(tx);
    }
    return result;
  }
}

/// Statistik penjualan satu produk dalam periode.
class ProductSalesSummary {
  final String name;
  final int qty;
  final double omzet;
  final double hpp;
  final double discount;
  final bool missingCost;
  double get profit => omzet - hpp;

  const ProductSalesSummary({
    required this.name,
    required this.qty,
    required this.omzet,
    required this.hpp,
    this.discount = 0,
    this.missingCost = false,
  });

  double get margin => omzet > 0 ? profit / omzet * 100 : 0;
}

class ProfitSummary {
  final double gross;
  final bool missingCost;
  double operating = 0, otherIncome = 0, tax = 0, materials = 0, assets = 0, capital = 0;
  double pendingExpense = 0, pendingIncome = 0;
  int pendingCount = 0;

  ProfitSummary(List<AppTransaction> transactions, this.gross, {required this.missingCost}) {
    for (final tx in transactions) {
      if (tx.type == TransactionType.ownerWithdrawal) continue;
      switch (tx.classification) {
        case null:
          pendingCount++;
          if (tx.type.isCredit) {
            pendingIncome += tx.amount;
          } else {
            pendingExpense += tx.amount;
          }
        case CashCategory.materials:
          materials += tx.amount;
        case CashCategory.asset:
          assets += tx.amount;
        case CashCategory.tax:
          tax += tx.amount;
        case CashCategory.capital:
          capital += tx.amount;
        case CashCategory.sponsorship || CashCategory.partnership || CashCategory.otherIncome:
          otherIncome += tx.amount;
        default:
          operating += tx.amount;
      }
    }
  }

  // Estimasi konservatif: bebankan belanja sementara, jangan akui modal sebagai laba.
  double get net => gross + otherIncome - operating - tax - pendingExpense;
  bool get estimated => pendingCount > 0 || missingCost;
  String get note => [
    if (pendingCount > 0) '$pendingCount transaksi perlu kategori.',
    if (pendingExpense > 0) 'Belanja tanpa kategori sementara mengurangi laba.',
    if (pendingIncome > 0) 'Pemasukan tanpa kategori belum masuk laba.',
    if (missingCost) 'Ada produk terjual dengan HPP kosong atau nol.',
  ].join(' ');
}

/// Perpindahan hanya mengubah posisi per metode; biaya masuk pengeluaran.
class BalanceFlow {
  final double opening;
  final double sales;
  final double income;
  final double expenses;
  final double withdrawals;
  final double netTransfer;

  BalanceFlow(PeriodStats stats, this.opening, [PaymentMethodTx? method])
    : sales = switch (method) {
        PaymentMethodTx.cash => stats.sales(PaymentMethodType.cash),
        PaymentMethodTx.qris => stats.sales(PaymentMethodType.qris),
        PaymentMethodTx.bank => 0,
        null => stats.revenue,
      },
      income = stats.amountFor(TransactionType.income, method: method),
      expenses = stats.amountFor(TransactionType.expense, method: method),
      withdrawals = stats.amountFor(TransactionType.ownerWithdrawal, method: method),
      netTransfer = stats.transfers.fold(0.0, (sum, t) => sum + t.effect(method));

  double get incoming => sales + income;
  double get outgoing => expenses + withdrawals;
  double get change => incoming - outgoing + netTransfer;
  double get closing => opening + change;
}

/// Kas Kasir dan Kas Tunai memakai metode yang sama, tetapi saldonya terpisah.
class PocketFlow {
  final double opening;
  final double sales;
  double income = 0, expenses = 0, withdrawals = 0, transferIn = 0, transferOut = 0;

  PocketFlow(PeriodStats stats, CashAccount account, this.opening)
    : sales = switch (account) {
        CashAccount.cashier => stats.sales(PaymentMethodType.cash),
        CashAccount.gopay => stats.sales(PaymentMethodType.qris),
        _ => 0,
      } {
    for (final tx in stats.activeTransactions) {
      if (CashAccount.forTransaction(tx) != account) continue;
      switch (tx.type) {
        case TransactionType.income:
          income += tx.amount;
        case TransactionType.expense:
          expenses += tx.amount;
        case TransactionType.ownerWithdrawal:
          withdrawals += tx.amount;
      }
    }
    // Biaya transfer sudah tercatat sebagai transaksi pengeluaran.
    for (final transfer in stats.transfers) {
      if (transfer.source == account) transferOut += transfer.amount;
      if (transfer.destination == account) transferIn += transfer.amount;
    }
  }

  double get closing =>
      opening + sales + income - expenses - withdrawals + transferIn - transferOut;
  bool get hasActivity =>
      opening != 0 || sales + income + expenses + withdrawals + transferIn + transferOut > 0;
}

class FinancialReport {
  final PeriodStats stats;
  final PeriodStats? previousMonth;
  final Map<PaymentMethodTx, double> opening;

  final Map<CashAccount, double> pockets, openingPockets;
  FinancialReport(this.stats, this.opening, {this.pockets = const {}, this.previousMonth})
    : openingPockets = const {};

  FinancialReport.fromPockets(
    this.stats,
    this.openingPockets, {
    this.pockets = const {},
    this.previousMonth,
  }) : opening = {} {
    for (final entry in openingPockets.entries) {
      final method = entry.key.method;
      opening[method] = (opening[method] ?? 0) + entry.value;
    }
  }

  late final pocketFlows = {
    for (final account in CashAccount.values)
      account: PocketFlow(stats, account, openingPockets[account] ?? 0),
  };

  late final total = BalanceFlow(stats, opening.values.fold(0.0, (sum, v) => sum + v));
  late final balances = {
    for (final method in PaymentMethodTx.values)
      if (method != PaymentMethodTx.bank ||
          (opening[method] ?? 0) != 0 ||
          stats.activeTransactions.any((tx) => tx.paymentMethod == method) ||
          stats.transfers.any((t) => t.source.method == method || t.destination.method == method))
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

// =============================================================================
// Service
// =============================================================================

class FinanceService {
  FinanceService._();

  /// Ambil semua data dalam rentang [from]–[to] berdasarkan business_date.
  static Future<PeriodStats> getPeriodStats(DateTime from, DateTime to) async {
    final (orders, transactions, transfers) = await (
      OrderService.fetchByDateRange(from, to),
      TransactionService.fetchByDateRange(from, to),
      CashService.transfers(from, to),
    ).wait;

    return PeriodStats(
      from: from,
      to: to,
      orders: orders,
      transactions: transactions,
      transfers: transfers,
    );
  }

  static ({DateTime from, DateTime to}) previousMonthRange(DateTime end, DateTime today) {
    final last = DateTime(end.year, end.month, 0);
    final fullMonth = end.isBefore(today) && end.day == DateTime(end.year, end.month + 1, 0).day;
    final from = DateTime(last.year, last.month);
    final to = fullMonth || end.day >= last.day ? last : DateTime(last.year, last.month, end.day);
    return (from: from, to: to);
  }

  static Future<PeriodStats> _previousMonth(DateTime end) async {
    final range = previousMonthRange(end, todayBusinessDate());
    // Perbandingan laba dan omzet tidak memerlukan riwayat pindah kas.
    final (orders, transactions) = await (
      OrderService.fetchByDateRange(range.from, range.to, status: OrderStatus.completed),
      TransactionService.fetchByDateRange(range.from, range.to),
    ).wait;
    return PeriodStats(from: range.from, to: range.to, orders: orders, transactions: transactions);
  }

  static Future<FinancialReport> reportFor(PeriodStats stats, {bool compareMonth = false}) async {
    final from = stats.from;
    final previous = DateTime(from.year, from.month, from.day - 1);
    final (before, after, comparison) = await (
      CashService.balances(previous),
      CashService.balances(stats.to),
      compareMonth ? _previousMonth(stats.to) : Future<PeriodStats?>.value(),
    ).wait;
    final report = FinancialReport.fromPockets(
      stats,
      before,
      pockets: after,
      previousMonth: comparison,
    );
    if (stats.from == stats.to || compareMonth) {
      for (final entry in report.pocketFlows.entries) {
        if ((entry.value.closing - (after[entry.key] ?? 0)).abs() > 0.005) {
          throw StateError('Saldo ${entry.key.label} berubah. Muat ulang laporan.');
        }
      }
    }
    for (final method in PaymentMethodTx.values) {
      final actual = after.entries
          .where((e) => e.key.method == method)
          .fold(0.0, (sum, e) => sum + e.value);
      if (((report.closing[method] ?? 0) - actual).abs() > 0.005) {
        throw StateError('Saldo berubah. Muat ulang laporan.');
      }
    }
    return report;
  }
}
