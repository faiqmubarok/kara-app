import '../../models/cash.dart';
import '../finance_service.dart';
import 'report_data.dart';

class MonthlyReportData extends ReportData {
  final bool running;
  final transfers = <(CashAccount, CashAccount), ({int count, double amount, double fee})>{};
  final categories = <String, ({int count, double amount})>{};
  double transferTotal = 0, transferFees = 0;
  int get promoCount => promos.values.fold(0, (sum, p) => sum + p.count);
  late final owners = stats.withdrawalsByOwner;
  late final descriptions = stats.expensesByDescription;
  late final days = _calendar();
  late final sellingDays = days.where((d) => d.orderCount > 0).toList();
  late final byExpense = categories.entries.toList()
    ..sort((a, b) => b.value.amount.compareTo(a.value.amount));
  late final compared = _comparisonPeriod();
  double? get averageDaily => sellingDays.isEmpty ? null : stats.revenue / sellingDays.length;
  PeriodStats? bestWeek, bestDay, lowestDay;
  ProductSalesSummary? mostProfitable, lowestMargin;

  MonthlyReportData(super.report, {required this.running}) {
    for (final tx in expenses) {
      final key = tx.classification?.label ?? tx.category ?? 'Belum berkategori';
      final previous = categories[key];
      categories[key] = (
        count: (previous?.count ?? 0) + 1,
        amount: (previous?.amount ?? 0) + tx.amount,
      );
    }
    for (final t in stats.transfers) {
      final key = (t.source, t.destination);
      final previous = transfers[key];
      transfers[key] = (
        count: (previous?.count ?? 0) + 1,
        amount: (previous?.amount ?? 0) + t.amount,
        fee: (previous?.fee ?? 0) + t.fee,
      );
      transferTotal += t.amount;
      transferFees += t.fee;
    }
    for (final week in stats.weeks) {
      if (week.orderCount == 0) continue;
      if (bestWeek == null || week.revenue > bestWeek!.revenue) bestWeek = week;
    }
    for (final day in sellingDays) {
      if (bestDay == null || day.revenue > bestDay!.revenue) bestDay = day;
      if (lowestDay == null || day.revenue < lowestDay!.revenue) lowestDay = day;
    }
    for (final p in productSales) {
      if (p.missingCost) continue;
      if (mostProfitable == null || p.profit > mostProfitable!.profit) mostProfitable = p;
      if (p.omzet > 0 && (lowestMargin == null || p.margin < lowestMargin!.margin)) {
        lowestMargin = p;
      }
    }
  }

  List<PeriodStats> _calendar() {
    final activity = {for (final day in stats.byDay) day.from: day};
    return [
      for (
        var date = stats.from;
        !date.isAfter(stats.to);
        date = DateTime(date.year, date.month, date.day + 1)
      )
        activity[date] ?? PeriodStats(from: date, to: date, orders: [], transactions: []),
    ];
  }

  // Contoh: 30 Maret berjalan dibandingkan dengan 1–28 Februari, bukan 30 hari.
  PeriodStats _comparisonPeriod() {
    final previous = report.previousMonth;
    if (!running || previous == null || previous.to.day >= stats.to.day) return stats;
    final end = DateTime(stats.to.year, stats.to.month, previous.to.day);
    return PeriodStats(
      from: stats.from,
      to: end,
      orders: stats.completedOrders.where((o) => !o.salesDate.isAfter(end)).toList(),
      transactions: stats.activeTransactions.where((t) => !t.businessDate.isAfter(end)).toList(),
    );
  }

  static double? change(num previous, num current) =>
      previous <= 0 ? null : (current - previous) * 100 / previous;
}
