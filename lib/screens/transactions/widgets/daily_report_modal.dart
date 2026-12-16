import 'package:flutter/material.dart';

import '../../../helpers/date_helper.dart';
import '../../../models/daily_cash_record.dart';
import '../../../models/order.dart';
import '../../../models/transaction.dart';
import '../../../services/daily_cash_service.dart';
import '../../../services/order_service.dart';
import '../../../services/transaction_service.dart';
import '../../../theme/app_theme.dart';
import '../../../widgets/app_button.dart';
import '../../../widgets/app_sheet_frame.dart';
import 'product_sales_row.dart';
import 'report_section_card.dart';
import 'tutup_kas_sheet.dart';

/// Data agregat untuk 1 hari bisnis. Dipakai oleh DailyReportModal.
/// (Logika hitungan tidak diubah — hanya tampilan & istilah.)
class DailyReportData {
  final List<Order> orders;
  final List<AppTransaction> transactions;
  final double openingCash;
  final DailyCashRecord? cashRecord;

  DailyReportData({
    required this.orders,
    required this.transactions,
    this.openingCash = 0,
    this.cashRecord,
  });

  // ── RINGKASAN ──────────────────────────────────────────────────────────────

  List<Order> get completedOrders =>
      orders.where((o) => o.status == OrderStatus.completed).toList();

  List<AppTransaction> get activeTransactions => transactions.where((t) => t.isActive).toList();

  double get revenue => completedOrders.fold(0, (s, o) => s + o.total);

  int get transactionCount => completedOrders.length;

  int get itemsSold =>
      completedOrders.fold(0, (s, o) => s + o.items.fold(0, (si, i) => si + i.quantity));

  double get totalCost => completedOrders.fold(0, (s, o) => s + o.totalCost);

  double get grossProfit => revenue - totalCost;

  double get expenses => activeTransactions
      .where((t) => t.type == TransactionType.expense)
      .fold(0, (s, t) => s + t.amount);

  double get netProfit => grossProfit - expenses;

  // ── REKONSILIASI KAS ───────────────────────────────────────────────────────

  double get salesCash => completedOrders
      .where((o) => o.paymentMethod == PaymentMethodType.cash)
      .fold(0, (s, o) => s + o.total);

  double get incomeCash => activeTransactions
      .where((t) => t.type == TransactionType.income && t.paymentMethod == PaymentMethodTx.cash)
      .fold(0, (s, t) => s + t.amount);

  double get expenseCash => activeTransactions
      .where((t) => t.type == TransactionType.expense && t.paymentMethod == PaymentMethodTx.cash)
      .fold(0, (s, t) => s + t.amount);

  double get closingCashExpected => openingCash + salesCash + incomeCash - expenseCash;

  // ── SALDO QRIS ─────────────────────────────────────────────────────────────

  double get salesQris => completedOrders
      .where((o) => o.paymentMethod == PaymentMethodType.qris)
      .fold(0, (s, o) => s + o.total);

  double get incomeQris => activeTransactions
      .where((t) => t.type == TransactionType.income && t.paymentMethod == PaymentMethodTx.qris)
      .fold(0, (s, t) => s + t.amount);

  double get expenseQris => activeTransactions
      .where((t) => t.type == TransactionType.expense && t.paymentMethod == PaymentMethodTx.qris)
      .fold(0, (s, t) => s + t.amount);

  double get qrisBalance => salesQris + incomeQris - expenseQris;

  // ── PENJUALAN PER PRODUK ───────────────────────────────────────────────────

  List<({String name, int qty, double omzet, double hpp, double profit})> get salesByProduct {
    final map = <String, ({String name, int qty, double omzet, double hpp, double profit})>{};
    for (final o in completedOrders) {
      for (final item in o.items) {
        final key = item.productName;
        final existing = map[key];
        if (existing != null) {
          map[key] = (
            name: existing.name,
            qty: existing.qty + item.quantity,
            omzet: existing.omzet + item.subtotal,
            hpp: existing.hpp + item.costTotal,
            profit: existing.profit + (item.subtotal - item.costTotal),
          );
        } else {
          map[key] = (
            name: item.productName,
            qty: item.quantity,
            omzet: item.subtotal,
            hpp: item.costTotal,
            profit: item.subtotal - item.costTotal,
          );
        }
      }
    }
    final list = map.values.toList()..sort((a, b) => b.omzet.compareTo(a.omzet));
    return list;
  }
}

// =============================================================================
// MODAL WIDGET
// =============================================================================

class DailyReportModal extends StatefulWidget {
  final DateTime businessDate;

  const DailyReportModal({super.key, required this.businessDate});

  @override
  State<DailyReportModal> createState() => _DailyReportModalState();
}

class _DailyReportModalState extends State<DailyReportModal> {
  DailyReportData? _data;
  bool _loading = true;
  bool _showAllProducts = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  // Spinner hanya di load pertama; reload setelah tutup kas berjalan senyap.
  Future<void> _load() async {
    if (_data == null && !_loading) setState(() => _loading = true);
    try {
      final results = await Future.wait([
        OrderService.fetchByBusinessDate(widget.businessDate),
        TransactionService.fetchByBusinessDate(widget.businessDate),
        DailyCashService.fetchByDate(widget.businessDate),
      ]);
      if (!mounted) return;
      final cashRecord = results[2] as DailyCashRecord?;
      setState(() {
        _data = DailyReportData(
          orders: results[0] as List<Order>,
          transactions: results[1] as List<AppTransaction>,
          openingCash: cashRecord?.openingCash ?? 0,
          cashRecord: cashRecord,
        );
        _loading = false;
      });
    } catch (_) {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final data = _data;
    final finalized = data?.cashRecord?.isFinalized == true;
    final today = DateUtils.isSameDay(widget.businessDate, todayBusinessDate());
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
              subtitle: Wrap(
                spacing: 8,
                runSpacing: 4,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  Text(
                    formatBusinessDate(widget.businessDate),
                    style: const TextStyle(fontSize: 13, color: AppColors.primaryLight),
                  ),
                  if (finalized)
                    const Text(
                      'Sudah ditutup',
                      style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600),
                    ),
                ],
              ),
            ),
            Expanded(
              child: ListView(
                controller: controller,
                padding: const EdgeInsets.fromLTRB(20, 4, 20, 20),
                children: [
                  if (_loading)
                    const ReportSectionCard(child: ReportLoadState('Memuat laporan…'))
                  else if (data == null)
                    ReportSectionCard(
                      child: ReportLoadState('Gagal memuat laporan', onRetry: _load),
                    )
                  else ...[
                    _DailySummary(data: data),
                    const SizedBox(height: 16),
                    _ProfitDetails(data: data),
                    const SizedBox(height: 16),
                    _PaymentDetails(data: data),
                    const SizedBox(height: 16),
                    _CashDetails(data: data),
                    const SizedBox(height: 16),
                    _QrisDetails(data: data),
                    ..._productSection(data),
                    const SizedBox(height: 20),
                    AppButton(
                      label: finalized
                          ? 'Lihat Hasil Tutup Kas'
                          : today
                          ? 'Tutup Kas Hari Ini'
                          : 'Tutup Kas',
                      prefixIcon: finalized
                          ? Icons.receipt_long_outlined
                          : Icons.lock_outline_rounded,
                      onPressed: _openTutupKas,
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

  List<Widget> _productSection(DailyReportData data) {
    final products = data.salesByProduct;
    if (products.isEmpty) return const [];
    final shown = _showAllProducts ? products : products.take(5);
    return [
      const SizedBox(height: 16),
      ReportSectionCard(
        icon: Icons.shopping_bag_outlined,
        title: 'Produk Terlaris',
        subtitle: 'Diurutkan dari penjualan terbesar',
        child: Column(
          children: [
            for (final (i, p) in shown.indexed) ...[
              if (i > 0) const Divider(height: 24),
              ProductSalesRow(
                rank: i + 1,
                name: p.name,
                qty: p.qty,
                omzet: p.omzet,
                hpp: p.hpp,
                profit: p.profit,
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
    ];
  }

  void _openTutupKas() {
    final d = _data;
    if (d == null) return;
    AppSheetFrame.show<void>(
      context,
      (_) => TutupKasSheet(
        businessDate: widget.businessDate,
        closingCashExpected: d.closingCashExpected,
        openingCash: d.openingCash,
        salesCash: d.salesCash,
        incomeCash: d.incomeCash,
        expenseCash: d.expenseCash,
        onFinalized: _load,
      ),
    );
  }
}

class _DailySummary extends StatelessWidget {
  final DailyReportData data;
  const _DailySummary({required this.data});

  @override
  Widget build(BuildContext context) {
    final net = data.netProfit;
    final profit = net >= 0;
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
                  profit ? 'Laba Bersih Harian' : 'Rugi Bersih Harian',
                  style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w600),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Text(
            reportIdr(net),
            style: TextStyle(fontSize: 24, fontWeight: FontWeight.w700, color: color),
          ),
          const Divider(height: 24),
          ReportInfoRow('Omzet', reportIdr(data.revenue)),
          ReportInfoRow('Pesanan', '${data.transactionCount}'),
          ReportInfoRow('Item terjual', '${data.itemsSold}'),
        ],
      ),
    );
  }
}

class _ProfitDetails extends StatelessWidget {
  final DailyReportData data;
  const _ProfitDetails({required this.data});

  @override
  Widget build(BuildContext context) {
    return ReportSectionCard(
      icon: Icons.calculate_outlined,
      title: 'Rincian Laba',
      subtitle: 'Penjualan dikurangi HPP dan biaya operasional.',
      child: Column(
        children: [
          ReportInfoRow('Total penjualan', reportIdr(data.revenue)),
          ReportInfoRow('Modal bahan (HPP)', '-${reportIdr(data.totalCost)}'),
          const Divider(height: 20),
          ReportInfoRow('Laba kotor', reportIdr(data.grossProfit)),
          ReportInfoRow(
            'Biaya operasional',
            '-${reportIdr(data.expenses)}',
            color: AppColors.danger,
          ),
          const Divider(height: 20),
          ReportInfoRow(
            'Laba bersih',
            reportIdr(data.netProfit),
            highlight: true,
            color: data.netProfit < 0 ? AppColors.danger : null,
          ),
        ],
      ),
    );
  }
}

class _PaymentDetails extends StatelessWidget {
  final DailyReportData data;
  const _PaymentDetails({required this.data});

  @override
  Widget build(BuildContext context) {
    return ReportSectionCard(
      icon: Icons.account_balance_wallet_outlined,
      title: 'Penjualan per Metode Pembayaran',
      child: Column(
        children: [
          ReportInfoRow('Tunai', reportIdr(data.salesCash), icon: PaymentMethodTx.cash.icon),
          ReportInfoRow('QRIS', reportIdr(data.salesQris), icon: PaymentMethodTx.qris.icon),
          const Divider(height: 20),
          ReportInfoRow('Total penjualan', reportIdr(data.revenue), highlight: true),
        ],
      ),
    );
  }
}

class _CashDetails extends StatelessWidget {
  final DailyReportData data;
  const _CashDetails({required this.data});

  @override
  Widget build(BuildContext context) {
    return CashSummaryCard(
      title: 'Rekonsiliasi Kas',
      subtitle: 'Cocokkan dengan uang tunai di laci.',
      openingCash: data.openingCash,
      salesCash: data.salesCash,
      incomeCash: data.incomeCash,
      expenseCash: data.expenseCash,
      closingCashExpected: data.closingCashExpected,
    );
  }
}

class _QrisDetails extends StatelessWidget {
  final DailyReportData data;
  const _QrisDetails({required this.data});

  @override
  Widget build(BuildContext context) {
    return ReportSectionCard(
      icon: PaymentMethodTx.qris.icon,
      title: 'Saldo QRIS Harian',
      child: Column(
        children: [
          ReportInfoRow('Penjualan QRIS', '+${reportIdr(data.salesQris)}'),
          ReportInfoRow('Pemasukan lain QRIS', '+${reportIdr(data.incomeQris)}'),
          ReportInfoRow('Pengeluaran QRIS', '-${reportIdr(data.expenseQris)}'),
          const Divider(height: 20),
          ReportInfoRow('Saldo QRIS', reportIdr(data.qrisBalance), highlight: true),
        ],
      ),
    );
  }
}
