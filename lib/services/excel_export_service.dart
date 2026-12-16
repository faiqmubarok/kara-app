import 'dart:io';

import 'package:excel/excel.dart';
import 'package:flutter/foundation.dart';
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';

import '../models/order.dart';
import '../models/transaction.dart';
import '../services/order_service.dart';
import '../services/transaction_service.dart';

class ExcelExportService {
  ExcelExportService._();

  static const _months = [
    '',
    'Jan',
    'Feb',
    'Mar',
    'Apr',
    'Mei',
    'Jun',
    'Jul',
    'Agu',
    'Sep',
    'Okt',
    'Nov',
    'Des',
  ];

  /// Export laporan range bulan ke file .xlsx lalu share.
  /// Sheet: Ringkasan, Detail Transaksi, Rekap Pengeluaran, Penarikan Owner.
  static Future<void> exportAndShare({
    required int fromYear,
    required int fromMonth,
    required int toYear,
    required int toMonth,
  }) async {
    // ── Kumpulkan orders per bulan ─────────────────────────────────────────
    final summaries = <FinancialSummary>[];
    var y = fromYear;
    var m = fromMonth;
    while (y < toYear || (y == toYear && m <= toMonth)) {
      summaries.add(await OrderService.getMonthSummary(y, m));
      m++;
      if (m > 12) {
        m = 1;
        y++;
      }
    }

    // ── Kumpulkan transactions untuk sheet rekap ───────────────────────────
    final allTransactions = <AppTransaction>[];
    y = fromYear;
    m = fromMonth;
    while (y < toYear || (y == toYear && m <= toMonth)) {
      final txs = await TransactionService.fetchByBusinessMonth(y, m);
      allTransactions.addAll(txs.where((t) => t.isActive));
      m++;
      if (m > 12) {
        m = 1;
        y++;
      }
    }

    final excel = Excel.createExcel();

    _buildSummarySheet(excel, summaries);
    _buildTransactionSheet(excel, summaries);
    _buildExpenseRecapSheet(excel, allTransactions);
    _buildWithdrawalSheet(excel, allTransactions);

    excel.delete('Sheet1');

    final bytes = excel.encode();
    if (bytes == null) return;

    final fileName =
        'laporan_${fromYear}_${_months[fromMonth].toLowerCase()}-${toYear}_${_months[toMonth].toLowerCase()}.xlsx';

    if (kIsWeb) return;

    final dir = await getTemporaryDirectory();
    final file = File('${dir.path}/$fileName');
    await file.writeAsBytes(bytes);

    await Share.shareXFiles([
      XFile(
        file.path,
        mimeType: 'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet',
      ),
    ], subject: 'Laporan Keuangan $fileName');
  }

  // ── Sheet builders ────────────────────────────────────────────────────────

  static void _buildSummarySheet(Excel excel, List<FinancialSummary> summaries) {
    final sheet = excel['Ringkasan'];
    _writeHeaders(sheet, [
      'Bulan',
      'Omzet',
      'HPP',
      'Laba Kotor',
      'Margin (%)',
      'Pengeluaran',
      'Pemasukan Lain',
      'Laba Bersih',
      'Jml Transaksi',
      'Avg Order',
    ]);
    for (final s in summaries) {
      sheet.appendRow([
        TextCellValue('${_months[s.month]} ${s.year}'),
        DoubleCellValue(s.revenue),
        DoubleCellValue(s.totalCost),
        DoubleCellValue(s.grossProfit),
        DoubleCellValue(double.parse(s.grossMargin.toStringAsFixed(2))),
        DoubleCellValue(s.totalExpenses),
        DoubleCellValue(s.totalOtherIncomes),
        DoubleCellValue(s.netProfit),
        IntCellValue(s.orderCount),
        DoubleCellValue(s.avgOrderValue),
      ]);
    }
  }

  static void _buildTransactionSheet(Excel excel, List<FinancialSummary> summaries) {
    final sheet = excel['Detail Transaksi'];
    _writeHeaders(sheet, [
      'Tanggal',
      'No. Pesanan',
      'Kasir',
      'Pelanggan',
      'Item',
      'Subtotal',
      'Diskon',
      'Promo',
      'Total',
      'Metode Bayar',
      'HPP',
      'Laba Kotor',
    ]);
    for (final s in summaries) {
      for (final o in s.orders) {
        final itemsSummary = o.items.map((i) => '${i.quantity}× ${i.productName}').join(', ');
        sheet.appendRow([
          TextCellValue(_formatDate(o.createdAt)),
          TextCellValue(o.orderNumber),
          TextCellValue(o.cashierName ?? '-'),
          TextCellValue(o.customerName ?? '-'),
          TextCellValue(itemsSummary),
          DoubleCellValue(o.subtotal),
          DoubleCellValue(o.discountAmount),
          TextCellValue(o.promoName ?? '-'),
          DoubleCellValue(o.total),
          TextCellValue(o.paymentMethod.label),
          DoubleCellValue(o.totalCost),
          DoubleCellValue(o.grossProfit),
        ]);
      }
    }
  }

  /// Sheet rekap pengeluaran: group by description, sort by total DESC.
  /// Include kolom frekuensi dan persentase dari total.
  static void _buildExpenseRecapSheet(Excel excel, List<AppTransaction> transactions) {
    final expenses = transactions.where((t) => t.type == TransactionType.expense).toList();

    final totalAll = expenses.fold(0.0, (s, t) => s + t.amount);

    // Group by description
    final map = <String, ({double total, int count})>{};
    for (final t in expenses) {
      final existing = map[t.description];
      if (existing != null) {
        map[t.description] = (total: existing.total + t.amount, count: existing.count + 1);
      } else {
        map[t.description] = (total: t.amount, count: 1);
      }
    }

    // Sort by total DESC
    final sorted = map.entries.toList()..sort((a, b) => b.value.total.compareTo(a.value.total));

    final sheet = excel['Rekap Pengeluaran'];
    _writeHeaders(sheet, ['Deskripsi', 'Total', 'Jumlah Pembelian', '% dari Total']);

    for (final e in sorted) {
      final pct = totalAll > 0
          ? double.parse((e.value.total / totalAll * 100).toStringAsFixed(2))
          : 0.0;
      sheet.appendRow([
        TextCellValue(e.key),
        DoubleCellValue(e.value.total),
        IntCellValue(e.value.count),
        DoubleCellValue(pct),
      ]);
    }

    // Baris total
    if (sorted.isNotEmpty) {
      sheet.appendRow([
        TextCellValue('TOTAL'),
        DoubleCellValue(totalAll),
        IntCellValue(expenses.length),
        DoubleCellValue(100.0),
      ]);
    }
  }

  static void _buildWithdrawalSheet(Excel excel, List<AppTransaction> transactions) {
    final withdrawals = transactions
        .where((t) => t.type == TransactionType.ownerWithdrawal)
        .toList();

    final sheet = excel['Penarikan Owner'];
    _writeHeaders(sheet, ['Tanggal', 'Keterangan', 'Metode', 'Nominal']);

    for (final t in withdrawals) {
      sheet.appendRow([
        TextCellValue(_formatDate(t.transactionDate)),
        TextCellValue(t.description),
        TextCellValue(t.paymentMethod.label),
        DoubleCellValue(t.amount),
      ]);
    }

    if (withdrawals.isNotEmpty) {
      final total = withdrawals.fold(0.0, (s, t) => s + t.amount);
      sheet.appendRow([
        TextCellValue('TOTAL'),
        TextCellValue(''),
        TextCellValue(''),
        DoubleCellValue(total),
      ]);
    }
  }

  // ── Helpers ───────────────────────────────────────────────────────────────

  static void _writeHeaders(Sheet sheet, List<String> headers) {
    sheet.appendRow(headers.map((h) => TextCellValue(h)).toList());
  }

  static String _formatDate(DateTime d) =>
      '${d.day.toString().padLeft(2, '0')}/${d.month.toString().padLeft(2, '0')}/${d.year}';
}
