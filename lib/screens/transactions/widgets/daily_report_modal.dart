import 'package:flutter/material.dart';

import '../../../helpers/date_helper.dart';
import '../../../models/cashier_daily_summary.dart';
import '../../../models/order.dart';
import '../../../models/transaction.dart';
import '../../../services/daily_cash_service.dart';
import '../../../services/finance_service.dart';
import '../../../services/pdf_export_service.dart';
import '../../../theme/app_theme.dart';
import '../../../widgets/app_button.dart';
import '../../../widgets/app_sheet_frame.dart';
import 'financial_report_sections.dart';
import 'report_section_card.dart';
import 'cash_summary_card.dart';

class DailyReportModal extends StatefulWidget {
  final DateTime businessDate;

  const DailyReportModal({super.key, required this.businessDate});

  @override
  State<DailyReportModal> createState() => _DailyReportModalState();
}

class _DailyReportModalState extends State<DailyReportModal> {
  PeriodStats? _stats;
  CashierDailySummary? _drawer;
  bool _loading = true;
  bool _exporting = false;

  Future<void> _export(PeriodStats stats, CashierDailySummary drawer) async {
    if (_exporting) return;
    setState(() => _exporting = true);
    try {
      final origin = Offset.zero & MediaQuery.sizeOf(context);
      final report = await FinanceService.reportFor(stats);
      await PdfExportService.export(report, drawer: drawer, shareOrigin: origin);
    } catch (error) {
      if (mounted) {
        await showDialog<void>(
          context: context,
          builder: (ctx) => AlertDialog(
            title: const Text('Ekspor gagal'),
            content: Text(error is StateError ? error.message : 'Periksa koneksi dan coba lagi.'),
            actions: [TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Tutup'))],
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _exporting = false);
    }
  }

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    if (!mounted) return;
    if (!_loading) setState(() => _loading = true);
    final date = widget.businessDate;
    try {
      final (stats, drawer) = await (
        FinanceService.getPeriodStats(date, date),
        DailyCashService.summary(date),
      ).wait;
      // Hindari memadukan omzet terbaru dan HPP lama jika pesanan baru saja selesai.
      if (stats.orderCount != drawer.completed ||
          (stats.sales(PaymentMethodType.cash) - drawer.cash).abs() > 0.005 ||
          (stats.sales(PaymentMethodType.qris) - drawer.qris).abs() > 0.005) {
        throw StateError('Pesanan berubah saat memuat laporan');
      }
      if (!mounted) return;
      setState(() {
        _stats = stats;
        _drawer = drawer;
        _loading = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _stats = null;
        _drawer = null;
        _loading = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final stats = _stats;
    final products = stats?.salesByProduct ?? [];
    final drawer = _drawer;
    return DraggableScrollableSheet(
      expand: false,
      initialChildSize: 0.92,
      minChildSize: 0.5,
      maxChildSize: 0.95,
      builder: (context, controller) => SafeArea(
        top: false,
        child: Column(
          children: [
            AppSheetHeader(
              title: 'Laporan Harian',
              subtitle: Text(formatBusinessDate(widget.businessDate)),
            ),
            Expanded(
              child: ListView(
                controller: controller,
                padding: const EdgeInsets.fromLTRB(20, 4, 20, 20),
                children: [
                  if (_loading)
                    const ReportSkeleton('Memuat laporan harian', sections: 3)
                  else if (stats == null || drawer == null)
                    ReportSectionCard(
                      child: ReportLoadState('Gagal memuat laporan', onRetry: _load),
                    )
                  else ...[
                    _DailySummary(stats: stats),
                    const SizedBox(height: 16),
                    _ProfitDetails(stats: stats),
                    const SizedBox(height: 16),
                    _PaymentDetails(drawer: drawer),
                    const SizedBox(height: 16),
                    CashSummaryCard(title: 'Mutasi Kas Kasir', summary: drawer),
                    const SizedBox(height: 16),
                    _QrisDetails(flow: BalanceFlow(stats, 0, PaymentMethodTx.qris)),
                    if (products.isNotEmpty) ...[
                      const SizedBox(height: 16),
                      ProductSalesSection(products: products, daily: true),
                    ],
                    const SizedBox(height: 20),
                    AppButton(
                      label: 'Ekspor PDF',
                      prefixIcon: Icons.download_rounded,
                      variant: AppButtonVariant.outline,
                      isLoading: _exporting,
                      onPressed: () => _export(stats, drawer),
                    ),
                  ],
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _DailySummary extends StatelessWidget {
  final PeriodStats stats;
  const _DailySummary({required this.stats});

  @override
  Widget build(BuildContext context) {
    final profit = stats.grossProfit >= 0;
    final color = profit ? AppColors.success : AppColors.danger;
    return ReportSectionCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 44,
                height: 44,
                decoration: BoxDecoration(
                  color: profit ? AppColors.successSoft : AppColors.dangerSoft,
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Icon(
                  profit ? Icons.trending_up_rounded : Icons.trending_down_rounded,
                  color: color,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Text(
                  profit ? 'Laba Kotor Harian' : 'Rugi Kotor Harian',
                  style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w600),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Text(
            reportIdr(stats.grossProfit),
            style: TextStyle(fontSize: 24, fontWeight: FontWeight.w700, color: color),
          ),
          const Divider(height: 24),
          ReportInfoRow('Omzet', reportIdr(stats.revenue)),
          ReportInfoRow('Pesanan', '${stats.orderCount}'),
          ReportInfoRow('Item terjual', '${stats.itemsSold}'),
        ],
      ),
    );
  }
}

class _ProfitDetails extends StatelessWidget {
  final PeriodStats stats;
  const _ProfitDetails({required this.stats});

  @override
  Widget build(BuildContext context) {
    return ReportSectionCard(
      icon: Icons.calculate_outlined,
      title: 'Rincian Laba',
      subtitle: 'Belanja bahan baku diperhitungkan melalui HPP.',
      child: Column(
        children: [
          ReportInfoRow('Total penjualan', reportIdr(stats.revenue)),
          ReportInfoRow('Modal bahan (HPP)', '-${reportIdr(stats.totalCost)}'),
          const Divider(height: 20),
          ReportInfoRow(
            'Laba kotor',
            reportIdr(stats.grossProfit),
            highlight: true,
            color: stats.grossProfit < 0 ? AppColors.danger : null,
          ),
          ReportInfoRow('Pendapatan lain', reportIdr(stats.profit.otherIncome)),
          ReportInfoRow('Beban operasional', reportIdr(-stats.profit.operating)),
          if (stats.profit.tax > 0) ReportInfoRow('Pajak', reportIdr(-stats.profit.tax)),
          if (stats.profit.pendingExpense > 0)
            ReportInfoRow('Belum berkategori', reportIdr(-stats.profit.pendingExpense)),
          const Divider(height: 20),
          ReportInfoRow(
            stats.profit.estimated ? 'Laba bersih (estimasi)' : 'Laba bersih',
            reportIdr(stats.netProfit),
            highlight: true,
          ),
          if (stats.profit.estimated) ProfitNotice(stats.profit.note),
        ],
      ),
    );
  }
}

class _PaymentDetails extends StatelessWidget {
  final CashierDailySummary drawer;
  const _PaymentDetails({required this.drawer});

  @override
  Widget build(BuildContext context) {
    return ReportSectionCard(
      icon: Icons.account_balance_wallet_outlined,
      title: 'Penjualan per Metode Pembayaran',
      child: Column(
        children: [
          ReportInfoRow('Tunai', reportIdr(drawer.cash), icon: PaymentMethodTx.cash.icon),
          ReportInfoRow('QRIS', reportIdr(drawer.qris), icon: PaymentMethodTx.qris.icon),
          const Divider(height: 20),
          ReportInfoRow('Total penjualan', reportIdr(drawer.total), highlight: true),
        ],
      ),
    );
  }
}

class _QrisDetails extends StatelessWidget {
  final BalanceFlow flow;
  const _QrisDetails({required this.flow});

  @override
  Widget build(BuildContext context) {
    return ReportSectionCard(
      icon: PaymentMethodTx.qris.icon,
      title: 'Saldo QRIS Harian',
      child: Column(
        children: [
          ReportInfoRow('Penjualan QRIS', '+${reportIdr(flow.sales)}'),
          ReportInfoRow('Pemasukan lain QRIS', '+${reportIdr(flow.income)}'),
          ReportInfoRow('Pengeluaran QRIS', '-${reportIdr(flow.expenses)}'),
          if (flow.withdrawals > 0)
            ReportInfoRow('Penarikan owner', '-${reportIdr(flow.withdrawals)}'),
          if (flow.netTransfer != 0)
            ReportInfoRow('Transfer neto', reportIdr(flow.netTransfer, signed: true)),
          const Divider(height: 20),
          ReportInfoRow('Perubahan saldo', reportIdr(flow.change), highlight: true),
        ],
      ),
    );
  }
}
