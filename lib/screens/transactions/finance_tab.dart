import 'package:flutter/material.dart';

import '../../helpers/date_helper.dart';
import '../../models/cash.dart';
import '../../services/finance_service.dart';
import '../../theme/app_theme.dart';
import '../../widgets/app_skeleton.dart';
import '../../widgets/app_button.dart';
import '../../widgets/app_chip.dart';
import 'cash_movements_screen.dart';
import 'widgets/financial_report_sections.dart';
import 'widgets/product_sales_row.dart';
import 'widgets/report_section_card.dart';

class FinanceTab extends StatefulWidget {
  final PeriodStats? stats;
  final Map<CashAccount, double>? position;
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
  bool _showFlow = false;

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
        _StatsCard(stats: stats),
        if (widget.loadingPosition && position == null)
          const ReportSkeleton('Memuat posisi uang', sections: 1)
        else if (position == null)
          ReportSectionCard(
            child: ReportLoadState('Gagal memuat posisi uang', onRetry: widget.onRefresh),
          )
        else
          _PositionCard(position: position, month: stats.from, onRefresh: widget.onRefresh),
        ..._breakdown(stats),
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

  List<Widget> _breakdown(PeriodStats stats) {
    final products = stats.salesByProduct;
    final expenses = stats.expensesByDescription;
    final total = stats.flow.expenses;
    return [
      if (!stats.isEmpty)
        _WeeklySection(
          stats: stats,
          showFlow: _showFlow,
          onChanged: (value) => setState(() => _showFlow = value),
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
                in expenses.take(_showAllExpenses ? expenses.length : 3).indexed) ...[
              if (i > 0) const Divider(height: 8),
              RankedReportRow(
                key: ValueKey(ex.description),
                rank: i + 1,
                title: ex.description,
                amount: reportIdr(ex.total),
                color: AppColors.dangerText,
                details: [
                  '${ex.count} transaksi',
                  if (total > 0) '${(ex.total / total * 100).toStringAsFixed(1)}% dari total',
                ],
              ),
            ],
            if (expenses.length > 3) ...[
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
    final profit = stats.profit;
    String margin(double value) => stats.revenue == 0
        ? 'Margin —'
        : 'Margin ${value.toStringAsFixed(1).replaceAll('.', ',')}%';
    return ReportSectionCard(
      icon: Icons.insights_outlined,
      title: 'Statistik Periode',
      child: Column(
        children: [
          _MetricGrid([
            _Metric('Omzet Bersih', stats.revenue, '${stats.orderCount} pesanan selesai'),
            _Metric('Laba Kotor', stats.grossProfit, margin(stats.grossMargin)),
            _Metric(
              'Beban Operasional',
              profit.operating,
              'Di luar HPP dan pajak',
              color: AppColors.dangerText,
            ),
            _Metric(
              'Laba Bersih',
              stats.netProfit,
              profit.estimated ? 'Estimasi · ${margin(stats.netMargin)}' : margin(stats.netMargin),
              color: stats.netProfit < 0 ? AppColors.dangerText : AppColors.successText,
            ),
          ]),
          if (profit.estimated) ProfitNotice(profit.note),
          const Divider(height: 20),
          ReportDetails(
            'Rincian Keuangan',
            key: PageStorageKey(stats.from),
            children: [
              ReportInfoRow('HPP terjual', reportIdr(stats.totalCost)),
              ReportInfoRow('Item terjual', '${stats.itemsSold} item'),
              ReportInfoRow('Pendapatan lain', reportIdr(profit.otherIncome)),
              if (profit.tax > 0) ReportInfoRow('Pajak', reportIdr(profit.tax)),
              if (profit.pendingIncome > 0)
                ReportInfoRow('Pemasukan tanpa kategori', reportIdr(profit.pendingIncome)),
              if (profit.pendingExpense > 0)
                ReportInfoRow('Pengeluaran tanpa kategori', reportIdr(profit.pendingExpense)),
              if (profit.capital > 0) ReportInfoRow('Tambahan modal', reportIdr(profit.capital)),
              if (profit.materials > 0)
                ReportInfoRow('Belanja bahan baku', reportIdr(profit.materials)),
              if (profit.assets > 0) ReportInfoRow('Pembelian aset', reportIdr(profit.assets)),
              ReportInfoRow('Penarikan owner', reportIdr(flow.withdrawals)),
              for (final e in stats.withdrawalsByOwner.entries)
                Padding(
                  padding: const EdgeInsets.only(left: 16),
                  child: ReportInfoRow(e.key, reportIdr(e.value)),
                ),
            ],
          ),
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
      final twoColumns = width >= MediaQuery.textScalerOf(context).scale(13) * 20;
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
        FittedBox(
          fit: BoxFit.scaleDown,
          child: Text(
            reportIdr(value),
            style: TextStyle(fontSize: 18, fontWeight: FontWeight.w700, color: color),
          ),
        ),
        const SizedBox(height: 2),
        Text(subtitle, style: const TextStyle(fontSize: 12, color: AppColors.primaryLight)),
      ],
    );
  }
}

class _WeeklySection extends StatelessWidget {
  final PeriodStats stats;
  final bool showFlow;
  final ValueChanged<bool> onChanged;
  const _WeeklySection({required this.stats, required this.showFlow, required this.onChanged});

  @override
  Widget build(BuildContext context) {
    final weeks = stats.weeks;
    final peak = [
      for (final w in weeks)
        if (showFlow) ...[w.flow.incoming, w.flow.outgoing] else w.flow.sales,
    ].fold(0.0, (a, b) => a > b ? a : b);
    final total = stats.flow.change;
    return ReportSectionCard(
      icon: Icons.calendar_month_outlined,
      title: 'Performa Mingguan',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          AppChipRow(
            options: const [
              (label: 'Penjualan', icon: Icons.bar_chart_rounded),
              (label: 'Arus Kas', icon: Icons.swap_vert_rounded),
            ],
            selectedIndex: showFlow ? 1 : 0,
            onChanged: (i) => onChanged(i == 1),
          ),
          if (showFlow) ...[
            const SizedBox(height: 12),
            ReportInfoRow(
              'Arus kas bersih',
              reportIdr(total, signed: total != 0),
              highlight: true,
              color: total < 0 ? AppColors.dangerText : null,
            ),
          ],
          for (final (i, week) in weeks.indexed) ...[
            if (i == 0 || showFlow) const Divider(height: 24) else const SizedBox(height: 16),
            _WeekRow(week: week, showFlow: showFlow, peak: peak),
          ],
          if (showFlow) ...[
            const Divider(height: 24),
            const Text(
              'Termasuk modal dan penarikan owner. Untuk pindah kas, hanya biaya admin yang dihitung.',
              style: TextStyle(fontSize: 12, height: 1.4, color: AppColors.primaryLight),
            ),
          ],
        ],
      ),
    );
  }
}

class _WeekRow extends StatelessWidget {
  final PeriodStats week;
  final bool showFlow;
  final double peak;

  const _WeekRow({required this.week, required this.showFlow, required this.peak});

  @override
  Widget build(BuildContext context) {
    final flow = week.flow;
    final value = showFlow ? flow.change : flow.sales;
    final end = week.to;
    final days = week.from == end ? '${end.day}' : '${week.from.day}–${end.day}';
    final range = '$days ${monthLabel(end.year, end.month).substring(0, 3)}';
    final color = !showFlow || value == 0
        ? AppColors.primary
        : value < 0
        ? AppColors.dangerText
        : AppColors.successText;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Wrap(
          alignment: WrapAlignment.spaceBetween,
          spacing: 8,
          runSpacing: 4,
          children: [
            Text(range, style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600)),
            Text(
              reportIdr(value, signed: showFlow && value != 0),
              style: TextStyle(
                fontSize: 14,
                fontWeight: FontWeight.w700,
                color: color,
                fontFeatures: const [FontFeature.tabularFigures()],
              ),
            ),
          ],
        ),
        const SizedBox(height: 8),
        if (showFlow) ...[
          _flowLine('Masuk', flow.incoming, AppColors.successText),
          const SizedBox(height: 6),
          _flowLine('Keluar', flow.outgoing, AppColors.dangerText),
        ] else
          _bar(value, AppColors.primary),
      ],
    );
  }

  Widget _flowLine(String label, double amount, Color color) => LayoutBuilder(
    builder: (context, constraints) {
      final scaler = MediaQuery.textScalerOf(context);
      final compact = constraints.maxWidth < scaler.scale(13) * 21 || reportIdr(peak).length > 15;
      if (compact) {
        return Column(
          children: [
            ReportInfoRow(label, reportIdr(amount), color: color),
            _bar(amount, color),
          ],
        );
      }
      return Row(
        children: [
          SizedBox(
            width: scaler.scale(56),
            child: Text(label, style: const TextStyle(fontSize: 13)),
          ),
          Expanded(child: _bar(amount, color)),
          const SizedBox(width: 12),
          SizedBox(
            width: scaler.scale(118),
            child: FittedBox(
              alignment: Alignment.centerRight,
              fit: BoxFit.scaleDown,
              child: Text(
                reportIdr(amount),
                style: TextStyle(
                  color: color,
                  fontSize: 13,
                  fontWeight: FontWeight.w500,
                  fontFeatures: const [FontFeature.tabularFigures()],
                ),
              ),
            ),
          ),
        ],
      );
    },
  );

  Widget _bar(double value, Color color) => ExcludeSemantics(
    child: LinearProgressIndicator(
      value: peak == 0 ? 0 : value / peak,
      minHeight: 6,
      borderRadius: BorderRadius.circular(4),
      color: color,
      backgroundColor: AppColors.surface,
    ),
  );
}

class _PositionCard extends StatelessWidget {
  final Map<CashAccount, double> position;
  final DateTime month;
  final RefreshCallback onRefresh;
  const _PositionCard({required this.position, required this.month, required this.onRefresh});

  @override
  Widget build(BuildContext context) {
    final total = position.values.fold(0.0, (sum, amount) => sum + amount);
    return ReportSectionCard(
      icon: Icons.account_balance_wallet_outlined,
      title: 'Posisi Uang Saat Ini',
      subtitle: 'Saldo terkini semua kantong, terlepas dari bulan yang dipilih.',
      child: Column(
        children: [
          for (final a in CashAccount.values)
            if (a != CashAccount.bank || (position[a] ?? 0) != 0) _balance(a.label, a),
          const Divider(height: 20),
          ReportInfoRow('Total uang', reportIdr(total), highlight: true),
          const SizedBox(height: 12),
          AppButton(
            label: 'Lihat Mutasi Kas',
            prefixIcon: Icons.receipt_long_outlined,
            onPressed: () => Navigator.push(
              context,
              MaterialPageRoute<void>(
                builder: (_) => CashMovementsScreen(date: month, onChanged: onRefresh),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _balance(String label, CashAccount method) {
    final value = position[method] ?? 0;
    return ReportInfoRow(
      label,
      reportIdr(value),
      icon: method.method.icon,
      color: value < 0 ? AppColors.danger : null,
    );
  }
}
