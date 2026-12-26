import '../../models/cash.dart';
import '../../models/transaction.dart';
import '../finance_service.dart';

/// Angka yang dipakai bersama oleh laporan harian dan bulanan.
class ReportData {
  final FinancialReport report;
  PeriodStats get stats => report.stats;
  final promos = <String, ({int count, double total})>{};
  final expenses = <AppTransaction>[];
  final incomes = <AppTransaction>[];
  int unverified = 0, needsCorrection = 0;
  bool estimatedDiscount = false;
  ProductSalesSummary? bestSeller;
  late final productSales = stats.salesByProduct;

  ReportData(this.report) {
    for (final tx in stats.activeTransactions.reversed) {
      if (tx.type == TransactionType.expense) {
        expenses.add(tx);
        if (tx.reviewStatus == 'pending_verification') unverified++;
        if (tx.reviewStatus == 'needs_correction') needsCorrection++;
      } else if (tx.type == TransactionType.income) {
        incomes.add(tx);
      }
    }
    for (final order in stats.completedOrders) {
      if (order.discountAmount <= 0) continue;
      if (!order.hasItemDiscounts && order.items.length > 1) estimatedDiscount = true;
      final name = order.promoName ?? 'Diskon tanpa nama';
      final previous = promos[name];
      promos[name] = (
        count: (previous?.count ?? 0) + 1,
        total: (previous?.total ?? 0) + order.discountAmount,
      );
    }
    for (final product in productSales) {
      if (bestSeller == null || product.qty > bestSeller!.qty) bestSeller = product;
    }
  }

  late final accounts = [
    for (final entry in report.pocketFlows.entries)
      if (entry.key != CashAccount.bank || entry.value.hasActivity) entry.key,
  ];
  double get cash =>
      report.pocketFlows[CashAccount.cashier]!.closing +
      report.pocketFlows[CashAccount.business]!.closing;
  double get digital =>
      report.pocketFlows[CashAccount.gopay]!.closing +
      report.pocketFlows[CashAccount.bank]!.closing;
}
