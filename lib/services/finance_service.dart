import 'package:supabase_flutter/supabase_flutter.dart';

import '../models/order.dart';
import '../models/transaction.dart';
import '../services/transaction_service.dart';

// =============================================================================
// Data classes
// =============================================================================

/// Statistik untuk satu periode custom (from–to berdasarkan business_date).
class PeriodStats {
  final DateTime from;
  final DateTime to;
  final List<Order> orders;
  final List<AppTransaction> transactions;

  const PeriodStats({
    required this.from,
    required this.to,
    required this.orders,
    required this.transactions,
  });

  // ── Penjualan ──────────────────────────────────────────────────────────────

  List<Order> get completedOrders =>
      orders.where((o) => o.status == OrderStatus.completed).toList();

  double get revenue =>
      completedOrders.fold(0, (s, o) => s + o.total);

  int get orderCount => completedOrders.length;

  int get itemsSold => completedOrders.fold(
      0, (s, o) => s + o.items.fold(0, (si, i) => si + i.quantity));

  double get totalCost =>
      completedOrders.fold(0, (s, o) => s + o.totalCost);

  double get grossProfit => revenue - totalCost;

  double get grossMargin =>
      revenue > 0 ? (grossProfit / revenue) * 100 : 0;

  // ── Transaksi ──────────────────────────────────────────────────────────────

  List<AppTransaction> get activeTransactions =>
      transactions.where((t) => t.isActive).toList();

  double get totalExpenses => activeTransactions
      .where((t) => t.type == TransactionType.expense)
      .fold(0, (s, t) => s + t.amount);

  double get totalIncome => activeTransactions
      .where((t) => t.type == TransactionType.income)
      .fold(0, (s, t) => s + t.amount);

  double get totalWithdrawal => activeTransactions
      .where((t) => t.type == TransactionType.ownerWithdrawal)
      .fold(0, (s, t) => s + t.amount);

  /// Laba bersih = laba kotor - pengeluaran + pemasukan non-sales
  double get netProfit => grossProfit - totalExpenses + totalIncome;

  // ── Penjualan per produk ───────────────────────────────────────────────────

  List<ProductSalesSummary> get salesByProduct {
    final map = <String, ProductSalesSummary>{};
    for (final o in completedOrders) {
      for (final item in o.items) {
        final key = item.productName;
        final existing = map[key];
        if (existing != null) {
          map[key] = existing.merge(item);
        } else {
          map[key] = ProductSalesSummary.fromItem(item);
        }
      }
    }
    return map.values.toList()
      ..sort((a, b) => b.omzet.compareTo(a.omzet));
  }

  // ── Penjualan per minggu ───────────────────────────────────────────────────

  List<WeeklySales> get salesByWeek {
    if (completedOrders.isEmpty) return [];

    final map = <int, WeeklySales>{}; // key = week number within period
    for (final o in completedOrders) {
      final d = o.businessDate ?? o.createdAt;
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

  // ── Pengeluaran per deskripsi ──────────────────────────────────────────────

  List<ExpenseSummary> get expensesByDescription {
    final map = <String, ExpenseSummary>{};
    final expenses = activeTransactions
        .where((t) => t.type == TransactionType.expense)
        .toList();

    for (final t in expenses) {
      final existing = map[t.description];
      if (existing != null) {
        map[t.description] = existing.copyWith(
          total: existing.total + t.amount,
          count: existing.count + 1,
        );
      } else {
        map[t.description] = ExpenseSummary(
          description: t.description,
          total: t.amount,
          count: 1,
        );
      }
    }

    final total = totalExpenses;
    return map.values
        .map((e) => e.copyWith(percentage: total > 0 ? e.total / total * 100 : 0))
        .toList()
      ..sort((a, b) => b.total.compareTo(a.total));
  }
}

/// Statistik penjualan satu produk dalam periode.
class ProductSalesSummary {
  final String name;
  final int qty;
  final double omzet;
  final double hpp;
  final double profit;

  const ProductSalesSummary({
    required this.name,
    required this.qty,
    required this.omzet,
    required this.hpp,
    required this.profit,
  });

  factory ProductSalesSummary.fromItem(OrderItem item) => ProductSalesSummary(
        name: item.productName,
        qty: item.quantity,
        omzet: item.subtotal,
        hpp: item.costTotal,
        profit: item.subtotal - item.costTotal,
      );

  ProductSalesSummary merge(OrderItem item) => ProductSalesSummary(
        name: name,
        qty: qty + item.quantity,
        omzet: omzet + item.subtotal,
        hpp: hpp + item.costTotal,
        profit: profit + (item.subtotal - item.costTotal),
      );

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

  WeeklySales copyWith({double? revenue}) => WeeklySales(
        weekNum: weekNum,
        from: from,
        to: to,
        revenue: revenue ?? this.revenue,
      );
}

/// Ringkasan satu deskripsi pengeluaran dalam periode.
class ExpenseSummary {
  final String description;
  final double total;
  final int count;
  final double percentage;

  const ExpenseSummary({
    required this.description,
    required this.total,
    required this.count,
    this.percentage = 0,
  });

  ExpenseSummary copyWith({double? total, int? count, double? percentage}) =>
      ExpenseSummary(
        description: description,
        total: total ?? this.total,
        count: count ?? this.count,
        percentage: percentage ?? this.percentage,
      );
}

/// Posisi uang real-time — dihitung dari SEMUA transaksi (all-time).
class FinancialPosition {
  final double cashOnHand;
  final double qrisBalance;
  final double bankBalance;

  const FinancialPosition({
    required this.cashOnHand,
    required this.qrisBalance,
    required this.bankBalance,
  });

  double get total => cashOnHand + qrisBalance + bankBalance;
}

// =============================================================================
// Service
// =============================================================================

class FinanceService {
  FinanceService._();

  static final _sb = Supabase.instance.client;

  // ── Statistik periode custom ───────────────────────────────────────────────

  /// Ambil semua data dalam rentang [from]–[to] berdasarkan business_date.
  static Future<PeriodStats> getPeriodStats(
      DateTime from, DateTime to) async {
    final results = await Future.wait([
      _fetchOrdersByRange(from, to),
      TransactionService.fetchByDateRange(from, to),
    ]);

    return PeriodStats(
      from: from,
      to: to,
      orders: results[0] as List<Order>,
      transactions: results[1] as List<AppTransaction>,
    );
  }

  static Future<List<Order>> _fetchOrdersByRange(
      DateTime from, DateTime to) async {
    final f = _dateOnly(from);
    final t = _dateOnly(to);
    final data = await _sb
        .from('orders')
        .select()
        .gte('business_date', f)
        .lte('business_date', t)
        .order('created_at', ascending: false);
    return (data as List).map((e) => Order.fromJson(e)).toList();
  }

  // ── Posisi uang real-time (all-time) ─────────────────────────────────────

  /// Hitung posisi uang dari SEMUA transaksi (order + transactions).
  /// Ini bukan laporan periodik — ini saldo aktual sekarang.
  static Future<FinancialPosition> getFinancialPosition() async {
    final results = await Future.wait([
      _fetchAllCompletedOrders(),
      TransactionService.fetchAllActive(),
    ]);

    final orders = results[0] as List<Order>;
    final txs = results[1] as List<AppTransaction>;

    double cashIn = 0, cashOut = 0;
    double qrisIn = 0, qrisOut = 0;
    double bankIn = 0, bankOut = 0;

    // Order penjualan (cash in)
    for (final o in orders) {
      if (o.status != OrderStatus.completed) continue;
      switch (o.paymentMethod) {
        case PaymentMethodType.cash:
          cashIn += o.total;
        case PaymentMethodType.qris:
          qrisIn += o.total;
      }
    }

    // Transaksi (income = in, expense & withdrawal = out)
    for (final t in txs) {
      final isIn = t.type == TransactionType.income;
      switch (t.paymentMethod) {
        case PaymentMethodTx.cash:
          isIn ? cashIn += t.amount : cashOut += t.amount;
        case PaymentMethodTx.qris:
          isIn ? qrisIn += t.amount : qrisOut += t.amount;
        case PaymentMethodTx.bank:
          isIn ? bankIn += t.amount : bankOut += t.amount;
      }
    }

    return FinancialPosition(
      cashOnHand: cashIn - cashOut,
      qrisBalance: qrisIn - qrisOut,
      bankBalance: bankIn - bankOut,
    );
  }

  static Future<List<Order>> _fetchAllCompletedOrders() async {
    final data = await _sb
        .from('orders')
        .select()
        .eq('status', 'completed')
        .order('created_at', ascending: false);
    return (data as List).map((e) => Order.fromJson(e)).toList();
  }

  static String _dateOnly(DateTime dt) =>
      '${dt.year}-${dt.month.toString().padLeft(2, '0')}-${dt.day.toString().padLeft(2, '0')}';
}
