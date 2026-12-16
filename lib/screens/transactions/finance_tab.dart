import 'package:flutter/material.dart';

import '../../helpers/date_helper.dart';
import '../../models/transaction.dart';
import '../../services/excel_export_service.dart';
import '../../services/finance_service.dart';
import '../../theme/app_theme.dart';
import '../../widgets/product_item_card.dart' show formatIdr;
import 'widgets/period_bar.dart';
import 'widgets/product_sales_row.dart';
import 'widgets/report_section_card.dart';

// =============================================================================
// Finance Tab — statistik periode + posisi uang real-time
// =============================================================================

class FinanceTab extends StatefulWidget {
  const FinanceTab({super.key});

  @override
  State<FinanceTab> createState() => _FinanceTabState();
}

class _FinanceTabState extends State<FinanceTab> {
  // Periode default: bulan ini
  late DateTime _from;
  late DateTime _to;

  PeriodStats? _stats;
  FinancialPosition? _position;
  bool _loadingStats = true;
  bool _loadingPosition = true;
  bool _exporting = false;

  // Expand/collapse sections
  bool _showAllProducts = false;
  bool _showAllExpenses = false;
  bool _showWeekly = false;

  @override
  void initState() {
    super.initState();
    final today = todayBusinessDate();
    _from = DateTime(today.year, today.month, 1);
    _to = today;
    _loadAll();
  }

  Future<void> _loadAll() async {
    await Future.wait([_loadStats(), _loadPosition()]);
  }

  Future<void> _loadStats() async {
    if (!mounted) return;
    setState(() => _loadingStats = true);
    try {
      final stats = await FinanceService.getPeriodStats(_from, _to);
      if (mounted) setState(() => _stats = stats);
    } catch (_) {
      if (mounted) setState(() => _stats = null);
    } finally {
      if (mounted) setState(() => _loadingStats = false);
    }
  }

  Future<void> _loadPosition() async {
    if (!mounted) return;
    setState(() => _loadingPosition = true);
    try {
      final pos = await FinanceService.getFinancialPosition();
      if (mounted) setState(() => _position = pos);
    } catch (_) {
      if (mounted) setState(() => _position = null);
    } finally {
      if (mounted) setState(() => _loadingPosition = false);
    }
  }

  Future<void> _pickDateRange() async {
    final range = await showDateRangePicker(
      context: context,
      firstDate: DateTime(2020),
      lastDate: todayBusinessDate().add(const Duration(days: 1)),
      initialDateRange: DateTimeRange(start: _from, end: _to),
      locale: const Locale('id', 'ID'),
    );
    if (range != null && mounted) {
      setState(() {
        _from = range.start;
        _to = range.end;
        _showAllProducts = false;
        _showAllExpenses = false;
      });
      _loadStats();
    }
  }

  Future<void> _export() async {
    if (_exporting) return;
    setState(() => _exporting = true);
    try {
      // Export dari bulan _from sampai bulan _to
      await ExcelExportService.exportAndShare(
        fromYear: _from.year,
        fromMonth: _from.month,
        toYear: _to.year,
        toMonth: _to.month,
      );
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Gagal mengekspor laporan: $e'),
            behavior: SnackBarBehavior.floating,
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _exporting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final stats = _stats;
    final position = _position;
    final months = DateUtils.isSameMonth(_from, _to)
        ? monthLabel(_from.year, _from.month)
        : '${monthLabel(_from.year, _from.month)} – ${monthLabel(_to.year, _to.month)}';
    final sections = <Widget>[
      if (_loadingStats)
        const ReportSectionCard(child: ReportLoadState('Memuat statistik…'))
      else if (stats == null)
        ReportSectionCard(child: ReportLoadState('Gagal memuat statistik', onRetry: _loadStats))
      else
        ..._statistics(stats),
      if (_loadingPosition)
        const ReportSectionCard(child: ReportLoadState('Memuat posisi uang…'))
      else if (position == null)
        ReportSectionCard(
          child: ReportLoadState('Gagal memuat posisi uang', onRetry: _loadPosition),
        )
      else
        _PositionCard(position: position),
    ];

    return RefreshIndicator(
      onRefresh: _loadAll,
      child: ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.fromLTRB(20, 0, 20, 24),
        children: [
          PeriodBar(
            exporting: _exporting,
            exportLabel: 'Ekspor Excel • $months',
            onExport: _export,
            filter: TransactionDateField(
              onTap: _pickDateRange,
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 8),
                child: Text(
                  _periodLabel,
                  style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w500),
                ),
              ),
            ),
          ),
          if (!_fullMonths) ...[
            const SizedBox(height: 8),
            Text(
              'Ekspor Excel mencakup bulan penuh: $months.',
              style: const TextStyle(fontSize: 12, color: AppColors.primaryLight),
            ),
          ],
          for (final section in sections) ...[const SizedBox(height: 16), section],
        ],
      ),
    );
  }

  bool get _fullMonths =>
      _from.day == 1 && _to.day == DateUtils.getDaysInMonth(_to.year, _to.month);

  String get _periodLabel {
    if (DateUtils.isSameDay(_from, _to)) return formatBusinessDateShort(_from);
    if (DateUtils.isSameMonth(_from, _to)) {
      if (_fullMonths) return monthLabel(_from.year, _from.month);
      return '${_from.day}–${formatBusinessDateShort(_to)}';
    }
    return '${formatBusinessDateShort(_from)} – ${formatBusinessDateShort(_to)}';
  }

  List<Widget> _statistics(PeriodStats stats) {
    final weeks = stats.salesByWeek;
    final products = stats.salesByProduct;
    final expenses = stats.expensesByDescription;
    return [
      _StatsCard(stats: stats),
      if (weeks.isNotEmpty)
        _WeeklySection(
          weeks: weeks,
          expanded: _showWeekly,
          onToggle: () => setState(() => _showWeekly = !_showWeekly),
        ),
      if (products.isNotEmpty)
        ReportSectionCard(
          icon: Icons.shopping_bag_outlined,
          title: 'Penjualan per Produk',
          child: Column(
            children: [
              for (final (i, p)
                  in products.take(_showAllProducts ? products.length : 5).indexed) ...[
                if (i > 0) const Divider(height: 24),
                ProductSalesRow(
                  rank: i + 1,
                  name: p.name,
                  qty: p.qty,
                  omzet: p.omzet,
                  hpp: p.hpp,
                  profit: p.profit,
                  margin: p.margin,
                ),
              ],
              if (products.length > 5) ...[
                const Divider(height: 16),
                ReportListToggle(
                  expanded: _showAllProducts,
                  label: '${products.length} produk',
                  onPressed: () => setState(() => _showAllProducts = !_showAllProducts),
                ),
              ],
            ],
          ),
        ),
      ReportSectionCard(
        icon: Icons.arrow_upward_rounded,
        title: 'Pengeluaran Terbesar',
        subtitle: expenses.isEmpty ? null : 'Total ${reportIdr(stats.totalExpenses)}',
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
                details: ['${ex.count}×', '${ex.percentage.toStringAsFixed(1)}% dari total'],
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
    final net = stats.netProfit;
    return ReportSectionCard(
      icon: Icons.insights_outlined,
      title: 'Statistik Periode',
      child: Column(
        children: [
          LayoutBuilder(
            builder: (context, constraints) {
              final width = constraints.maxWidth;
              final twoColumns = width >= MediaQuery.textScalerOf(context).scale(15) * 20;
              final metrics = [
                _Metric('Omzet', stats.revenue, '${stats.orderCount} transaksi'),
                _Metric(
                  'Laba Kotor',
                  stats.grossProfit,
                  'Margin ${stats.grossMargin.toStringAsFixed(1)}%',
                ),
                _Metric('Pengeluaran', stats.totalExpenses, 'Operasional', color: AppColors.danger),
                _Metric(
                  'Laba Bersih',
                  net,
                  'Sebelum pajak',
                  color: net < 0 ? AppColors.danger : AppColors.primary,
                ),
              ];
              return Wrap(
                spacing: 12,
                runSpacing: 16,
                children: [
                  for (final metric in metrics)
                    SizedBox(width: twoColumns ? (width - 12) / 2 : width, child: metric),
                ],
              );
            },
          ),
          const Divider(height: 24),
          ReportInfoRow('HPP terjual', reportIdr(stats.totalCost)),
          ReportInfoRow('Item terjual', '${stats.itemsSold} item'),
          ReportInfoRow('Pemasukan lain', '+${reportIdr(stats.totalIncome)}'),
          ReportInfoRow('Penarikan owner', '-${reportIdr(stats.totalWithdrawal)}'),
        ],
      ),
    );
  }
}

class _Metric extends StatelessWidget {
  final String label;
  final double value;
  final String subtitle;
  final Color color;
  const _Metric(this.label, this.value, this.subtitle, {this.color = AppColors.primary});

  @override
  Widget build(BuildContext context) {
    const caption = TextStyle(fontSize: 12, color: AppColors.primaryLight);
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
        Text(subtitle, style: caption),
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
                  for (final w in weeks.take(4))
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
  final FinancialPosition position;
  const _PositionCard({required this.position});

  @override
  Widget build(BuildContext context) {
    return ReportSectionCard(
      icon: Icons.account_balance_wallet_outlined,
      title: 'Posisi Uang Saat Ini',
      subtitle: 'Dihitung dari seluruh transaksi, di luar filter periode.',
      child: Column(
        children: [
          _balance('Tunai di tangan', PaymentMethodTx.cash, position.cashOnHand),
          const Divider(height: 16),
          _balance('Saldo QRIS (GoPay)', PaymentMethodTx.qris, position.qrisBalance),
          if (position.bankBalance != 0) ...[
            const Divider(height: 16),
            _balance('Rekening bank', PaymentMethodTx.bank, position.bankBalance),
          ],
          const Divider(height: 20),
          ReportInfoRow('Total uang', reportIdr(position.total), highlight: true),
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

  Widget _balance(String label, PaymentMethodTx method, double value) => ReportInfoRow(
    label,
    reportIdr(value),
    icon: method.icon,
    color: value < 0 ? AppColors.danger : null,
  );
}
