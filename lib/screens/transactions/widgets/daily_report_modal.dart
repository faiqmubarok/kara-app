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
      minChildSize: MediaQuery.sizeOf(context).height < 500 ? 0.92 : 0.5,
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
                    _DailySummary(stats: stats, drawer: drawer),
                    const SizedBox(height: 16),
                    ReportSectionCard(
                      child: Column(
                        children: [
                          _ProfitDetails(stats: stats),
                          const Divider(height: 1),
                          ReportDetails(
                            'Mutasi Kas Kasir',
                            icon: Icons.point_of_sale_outlined,
                            children: [
                              ReportInfoRow('Kas awal', reportIdr(drawer.openingCash)),
                              ReportInfoRow(
                                'Penjualan tunai',
                                reportIdr(drawer.cash, signed: true),
                              ),
                              for (final entry in drawer.movements.entries)
                                ReportInfoRow(
                                  CashierDailySummary.movementLabel(entry.key),
                                  reportIdr(entry.value, signed: true),
                                ),
                            ],
                          ),
                          if (products.isNotEmpty) ...[
                            const Divider(height: 1),
                            ProductSalesSection(products: products, daily: true),
                          ],
                        ],
                      ),
                    ),
                  ],
                ],
              ),
            ),
            if (!_loading && stats != null && drawer != null)
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 4, 20, 16),
                child: AppButton(
                  label: 'Ekspor PDF',
                  prefixIcon: Icons.download_rounded,
                  isLoading: _exporting,
                  onPressed: () => _export(stats, drawer),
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
  final CashierDailySummary drawer;
  const _DailySummary({required this.stats, required this.drawer});

  @override
  Widget build(BuildContext context) {
    return ReportSectionCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          ReportInfoRow('Omzet Bersih', reportIdr(stats.revenue), highlight: true),
          ReportInfoRow(
            'Laba Kotor',
            reportIdr(stats.grossProfit),
            highlight: true,
            color: stats.grossProfit < 0 ? AppColors.dangerText : AppColors.successText,
          ),
          const SizedBox(height: 4),
          Text(
            '${stats.orderCount} pesanan selesai, ${stats.itemsSold} item terjual',
            style: const TextStyle(fontSize: 13, color: AppColors.primaryLight),
          ),
          const Divider(height: 24),
          ReportInfoRow('Tunai', reportIdr(drawer.cash), icon: PaymentMethodTx.cash.icon),
          ReportInfoRow('QRIS ke GoPay', reportIdr(drawer.qris), icon: PaymentMethodTx.qris.icon),
          const Divider(height: 20),
          ReportInfoRow('Kas kasir seharusnya', reportIdr(drawer.expectedCash), highlight: true),
          ReportInfoRow(
            'Total pengeluaran',
            reportIdr(stats.flow.expenses),
            color: AppColors.dangerText,
          ),
          if (stats.profit.estimated) ProfitNotice('Laba masih estimasi. ${stats.profit.note}'),
          if (drawer.processing > 0)
            ProfitNotice('${drawer.processing} pesanan masih diproses dan belum masuk saldo.'),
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
    return ReportDetails(
      'Rincian Laba',
      icon: Icons.calculate_outlined,
      children: [
        const Text(
          'Belanja bahan baku diperhitungkan melalui HPP.',
          style: TextStyle(fontSize: 12, color: AppColors.primaryLight),
        ),
        ReportInfoRow('Modal bahan (HPP)', '-${reportIdr(stats.totalCost)}'),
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
      ],
    );
  }
}
