import 'package:flutter/material.dart';

import '../../models/transaction.dart';
import '../../services/finance_service.dart';
import '../../theme/app_theme.dart';
import '../../widgets/app_skeleton.dart';
import '../../widgets/product_item_card.dart' show formatIdr;
import 'widgets/financial_report_sections.dart';
import 'widgets/product_sales_row.dart';
import 'widgets/report_section_card.dart';

class FinanceTab extends StatefulWidget {
  final PeriodStats? stats;
  final Map<PaymentMethodTx, double>? position;
  final bool loading;
  final bool loadingPosition;
  final RefreshCallback onRefresh;

  const FinanceTab({
    super.key,
    required this.stats,
    required this.position,
    required this.loading,
    required this.loadingPosition,
    required this.onRefresh,
  });

  @override
  State<FinanceTab> createState() => _FinanceTabState();
}

class _FinanceTabState extends State<FinanceTab> {
  bool _showAllExpenses = false;
  bool _showWeekly = false;

  @override
  Widget build(BuildContext context) {
    final stats = widget.stats;
    final position = widget.position;
    final sections = <Widget>[
      if (widget.loading)
        ReportSkeleton(
          'Memuat statistik',
          summary: _MetricGrid([
            for (var i = 0; i < 4; i++)
              const Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                spacing: 8,
                children: [
                  SkeletonLine(0.58),
                  SkeletonLine(0.82, height: 16),
                  SkeletonLine(0.64, height: 11),
                ],
              ),
          ]),
        )
      else if (stats == null)
        ReportSectionCard(
          child: ReportLoadState('Gagal memuat statistik', onRetry: widget.onRefresh),
        )
      else ...[
        ..._statistics(stats),
        if (widget.loadingPosition && position == null)
          const ReportSkeleton('Memuat posisi uang', sections: 1)
        else if (position == null)
          ReportSectionCard(
            child: ReportLoadState('Gagal memuat posisi uang', onRetry: widget.onRefresh),
          )
        else
          _PositionCard(position: position),
      ],
    ];

    return RefreshIndicator(
      onRefresh: widget.onRefresh,
      child: ListView.separated(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.fromLTRB(20, 8, 20, 24),
        itemCount: sections.length,
        itemBuilder: (_, i) => sections[i],
        separatorBuilder: (_, _) => const SizedBox(height: 16),
      ),
    );
  }

  List<Widget> _statistics(PeriodStats stats) {
    final weeks = stats.salesByWeek;
    final products = stats.salesByProduct;
    final expenses = stats.expensesByDescription;
    final total = stats.flow.expenses;
    return [
      _StatsCard(stats: stats),
      if (weeks.isNotEmpty)
        _WeeklySection(
          weeks: weeks,
          expanded: _showWeekly,
          onToggle: () => setState(() => _showWeekly = !_showWeekly),
        ),
      if (products.isNotEmpty) ProductSalesSection(products: products),
      ReportSectionCard(
        icon: Icons.arrow_upward_rounded,
        title: 'Pengeluaran Terbesar',
        subtitle: expenses.isEmpty ? null : 'Total ${reportIdr(total)}',
        child: Column(
          children: [
            if (expenses.isEmpty)
              const Center(
                child: Text(
                  'Belum ada pengeluaran',
                  style: TextStyle(fontSize: 13, color: AppColors.primaryLight),
                ),
              ),
            for (final (i, ex)
                in expenses.take(_showAllExpenses ? expenses.length : 5).indexed) ...[
              if (i > 0) const Divider(height: 24),
              RankedReportRow(
                rank: i + 1,
                title: ex.description,
                amount: reportIdr(ex.total),
                color: AppColors.danger,
                details: [
                  '${ex.count}×',
                  if (total > 0) '${(ex.total / total * 100).toStringAsFixed(1)}% dari total',
                ],
              ),
            ],
            if (expenses.length > 5) ...[
              const Divider(height: 16),
              ReportListToggle(
                expanded: _showAllExpenses,
                label: '${expenses.length} item',
                onPressed: () => setState(() => _showAllExpenses = !_showAllExpenses),
              ),
            ],
          ],
        ),
      ),
    ];
  }
}

class _StatsCard extends StatelessWidget {
  final PeriodStats stats;
  const _StatsCard({required this.stats});

  @override
  Widget build(BuildContext context) {
    final flow = stats.flow;
    return ReportSectionCard(
      icon: Icons.insights_outlined,
      title: 'Statistik Periode',
      child: Column(
        children: [
          _MetricGrid([
            _Metric('Omzet', stats.revenue, '${stats.orderCount} transaksi'),
            _Metric(
              'Laba Kotor',
              stats.grossProfit,
              'Margin ${stats.grossMargin.toStringAsFixed(1)}%',
            ),
            _Metric('Pengeluaran', flow.expenses, 'Di luar penarikan', color: AppColors.danger),
            _Metric(
              'Perubahan Saldo',
              flow.change,
              'Uang masuk − keluar',
              color: flow.change < 0 ? AppColors.danger : AppColors.primary,
            ),
          ]),
          const Divider(height: 24),
          ReportInfoRow('HPP terjual', reportIdr(stats.totalCost)),
          ReportInfoRow('Item terjual', '${stats.itemsSold} item'),
          ReportInfoRow('Pemasukan lain', '+${reportIdr(flow.income)}'),
          ReportInfoRow('Penarikan owner', '-${reportIdr(flow.withdrawals)}'),
        ],
      ),
    );
  }
}

class _MetricGrid extends StatelessWidget {
  const _MetricGrid(this.metrics);
  final List<Widget> metrics;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) {
      final width = constraints.maxWidth;
      final twoColumns = width >= MediaQuery.textScalerOf(context).scale(15) * 20;
      return Wrap(
        spacing: 12,
        runSpacing: 16,
        children: [
          for (final metric in metrics)
            SizedBox(width: twoColumns ? (width - 12) / 2 : width, child: metric),
        ],
      );
    },
  );
}

class _Metric extends StatelessWidget {
  final String label;
  final double value;
  final String subtitle;
  final Color color;
  const _Metric(this.label, this.value, this.subtitle, {this.color = AppColors.primary});

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(label, style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w500)),
        const SizedBox(height: 4),
        Text(
          reportIdr(value),
          style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700, color: color),
        ),
        const SizedBox(height: 2),
        Text(subtitle, style: const TextStyle(fontSize: 12, color: AppColors.primaryLight)),
      ],
    );
  }
}

class _WeeklySection extends StatelessWidget {
  final List<WeeklySales> weeks;
  final bool expanded;
  final VoidCallback onToggle;
  const _WeeklySection({required this.weeks, required this.expanded, required this.onToggle});

  @override
  Widget build(BuildContext context) {
    final maxRevenue = weeks.map((w) => w.revenue).fold(0.0, (a, b) => a > b ? a : b);
    return ReportSectionCard(
      icon: Icons.calendar_month_outlined,
      title: 'Penjualan per Minggu',
      trailing: Semantics(
        expanded: expanded,
        child: IconButton(
          tooltip: expanded ? 'Sembunyikan rincian mingguan' : 'Lihat rincian mingguan',
          onPressed: onToggle,
          icon: Icon(expanded ? Icons.expand_less_rounded : Icons.expand_more_rounded),
        ),
      ),
      child: expanded
          ? Column(
              children: [
                for (final (i, w) in weeks.indexed) ...[
                  if (i > 0) const SizedBox(height: 12),
                  ReportInfoRow('Minggu ${w.weekNum}', reportIdr(w.revenue)),
                  LinearProgressIndicator(
                    semanticsLabel: 'Minggu ${w.weekNum}',
                    value: maxRevenue > 0 ? w.revenue / maxRevenue : 0.0,
                    minHeight: 6,
                    borderRadius: BorderRadius.circular(4),
                    backgroundColor: AppColors.border,
                    color: AppColors.primary,
                  ),
                ],
              ],
            )
          : SizedBox(
              width: double.infinity,
              child: Wrap(
                alignment: WrapAlignment.spaceBetween,
                spacing: 8,
                runSpacing: 12,
                children: [
                  for (final w in weeks)
                    Semantics(
                      label: 'Minggu ${w.weekNum}, ${reportIdr(w.revenue)}',
                      excludeSemantics: true,
                      child: Column(
                        children: [
                          Text(
                            'M${w.weekNum}',
                            style: const TextStyle(fontSize: 12, color: AppColors.primaryLight),
                          ),
                          const SizedBox(height: 4),
                          Text(
                            _shortIdr(w.revenue),
                            style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
                          ),
                        ],
                      ),
                    ),
                ],
              ),
            ),
    );
  }

  String _shortIdr(double v) {
    if (v >= 1000000) return '${(v / 1000000).toStringAsFixed(1)}jt';
    if (v >= 1000) return '${(v / 1000).toStringAsFixed(0)}rb';
    return formatIdr(v);
  }
}

class _PositionCard extends StatelessWidget {
  final Map<PaymentMethodTx, double> position;
  const _PositionCard({required this.position});

  @override
  Widget build(BuildContext context) {
    final total = position.values.fold(0.0, (sum, amount) => sum + amount);
    return ReportSectionCard(
      icon: Icons.account_balance_wallet_outlined,
      title: 'Posisi Uang Saat Ini',
      subtitle: 'Dihitung dari seluruh transaksi, di luar filter periode.',
      child: Column(
        children: [
          _balance('Tunai di tangan', PaymentMethodTx.cash),
          const Divider(height: 16),
          _balance('Saldo QRIS (GoPay)', PaymentMethodTx.qris),
          if ((position[PaymentMethodTx.bank] ?? 0) != 0) ...[
            const Divider(height: 16),
            _balance('Rekening bank', PaymentMethodTx.bank),
          ],
          const Divider(height: 20),
          ReportInfoRow('Total uang', reportIdr(total), highlight: true),
          const SizedBox(height: 12),
          const Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Icon(Icons.info_outline_rounded, size: 16, color: AppColors.primaryLight),
              SizedBox(width: 8),
              Expanded(
                child: Text(
                  'Cocokkan dengan saldo aktual secara berkala.',
                  style: TextStyle(fontSize: 12, color: AppColors.primaryLight),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _balance(String label, PaymentMethodTx method) {
    final value = position[method] ?? 0;
    return ReportInfoRow(
      label,
      reportIdr(value),
      icon: method.icon,
      color: value < 0 ? AppColors.danger : null,
    );
  }
}
