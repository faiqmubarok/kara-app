import 'package:excel/excel.dart';
import 'package:flutter/foundation.dart';
import 'package:share_plus/share_plus.dart';

import '../helpers/date_helper.dart';
import '../models/cashier_daily_summary.dart';
import '../models/daily_cash_record.dart';
import '../models/order.dart';
import '../models/transaction.dart';
import 'business_query.dart';
import 'daily_cash_service.dart';
import 'finance_service.dart';

class ExcelExportService {
  ExcelExportService._();

  static Future<void> export(FinancialReport report, {CashierDailySummary? drawer}) async {
    final stats = report.stats;
    final records = await DailyCashService.finalizedForPeriod(stats.from, stats.to, drawer: drawer);
    final workbook = buildWorkbook(report, records, drawer: drawer);
    final name = drawer == null
        ? 'Kara_Keuangan_${dateKey(stats.from)}_${dateKey(stats.to)}.xlsx'
        : 'Kara_Harian_${dateKey(stats.from)}.xlsx';
    // save mengunduh langsung di browser dan mengembalikan byte di perangkat.
    final bytes = workbook.save(fileName: name);
    if (bytes == null || bytes.isEmpty) {
      throw StateError('File Excel tidak terbentuk.');
    }
    if (!kIsWeb) {
      await Share.shareXFiles(
        [
          XFile.fromData(
            Uint8List.fromList(bytes),
            name: name,
            mimeType: 'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet',
          ),
        ],
        fileNameOverrides: [name],
        subject: name,
      );
    }
  }

  // Gunakan data yang sedang dilihat owner, tanpa mengambil ulang bulan penuh.
  static Excel buildWorkbook(
    FinancialReport report,
    List<DailyCashRecord> records, {
    CashierDailySummary? drawer,
  }) {
    final stats = report.stats;
    final book = Excel.createExcel();
    book.rename('Sheet1', 'Ringkasan');
    final summary = _Table(book['Ringkasan'], [38, 32, 22, 22, 22]);
    final period = stats.from == stats.to
        ? formatBusinessDate(stats.from)
        : '${formatBusinessDateShort(stats.from)} – ${formatBusinessDateShort(stats.to)}';
    summary
      ..header(['KARA COFFEE', drawer == null ? 'Laporan Keuangan' : 'Laporan Harian'])
      ..row(['Periode bisnis • WIB', period])
      ..header(['Penjualan', 'Nilai'])
      ..row(['Pesanan selesai', IntCellValue(stats.orderCount)])
      ..row(['Item terjual', IntCellValue(stats.itemsSold)])
      ..row(['Tunai', stats.sales(PaymentMethodType.cash)])
      ..row(['QRIS / GoPay', stats.sales(PaymentMethodType.qris)])
      ..row(['Diskon', stats.discount])
      ..row(['Omzet setelah diskon', stats.revenue])
      ..row(['HPP terjual', stats.totalCost])
      ..row(['Laba kotor', stats.grossProfit], highlight: true);
    final flows = [...report.balances.values, report.total];
    summary
      ..header([
        'Rekapitulasi saldo',
        for (final method in report.balances.keys) method.label,
        'Total',
      ])
      ..row([
        drawer == null ? 'Saldo akhir bulan sebelumnya' : 'Saldo akhir hari sebelumnya',
        for (final flow in flows) flow.opening,
      ])
      ..row(['Penjualan', for (final flow in flows) flow.sales])
      ..row(['Pemasukan', for (final flow in flows) flow.income])
      ..row(['Pengeluaran', for (final flow in flows) -flow.expenses])
      ..row(['Penarikan owner', for (final flow in flows) -flow.withdrawals])
      ..row(['Perubahan saldo', for (final flow in flows) flow.change])
      ..row(['Saldo akhir', for (final flow in flows) flow.closing], highlight: true);

    final daily =
        _Table(book['Rekap Harian'], [17, 12, 12, 19, 19, 19, 19, 19, 20, 20, 20, 20, 20, 20, 20])
          ..header([
            'Tanggal bisnis',
            'Pesanan',
            'Item',
            'Penjualan tunai',
            'Penjualan QRIS',
            'Diskon',
            'Omzet',
            'HPP',
            'Laba kotor',
            'Saldo sebelumnya',
            'Pemasukan',
            'Pengeluaran',
            'Penarikan owner',
            'Perubahan saldo',
            'Saldo akhir',
          ]);
    final days = report.byDay.toList();
    for (final entry in days) {
      final day = entry.stats;
      daily.row([
        day.from,
        IntCellValue(day.orderCount),
        IntCellValue(day.itemsSold),
        day.sales(PaymentMethodType.cash),
        day.sales(PaymentMethodType.qris),
        day.discount,
        day.revenue,
        day.totalCost,
        day.grossProfit,
        entry.total.opening,
        entry.total.income,
        -entry.total.expenses,
        -entry.total.withdrawals,
        entry.total.change,
        entry.total.closing,
      ]);
    }

    final detail =
        _Table(book['Detail Pesanan'], [17, 13, 24, 18, 22, 52, 18, 18, 22, 18, 16, 18, 18])
          ..header([
            'Tanggal bisnis',
            'Jam WIB',
            'No. pesanan',
            'Kasir',
            'Pelanggan',
            'Item',
            'Subtotal',
            'Diskon',
            'Promo',
            'Total',
            'Pembayaran',
            'HPP',
            'Laba kotor',
          ]);
    for (final order in stats.completedOrders.reversed) {
      detail.row([
        order.salesDate,
        formatTimeWib(order.createdAt),
        order.orderNumber,
        order.cashierName,
        order.customerName,
        order.items.map((item) => '${item.quantity}× ${item.productName}').join(', '),
        order.subtotal,
        order.discountAmount,
        order.promoName,
        order.total,
        order.paymentMethod.label,
        order.totalCost,
        order.grossProfit,
      ]);
    }

    final products = _Table(book['Penjualan Produk'], [36, 15, 22, 20, 20, 16])
      ..header(['Produk', 'Terjual', 'Omzet neto', 'HPP', 'Laba kotor', 'Margin (%)']);
    for (final p in stats.salesByProduct) {
      products.row([p.name, IntCellValue(p.qty), p.omzet, p.hpp, p.profit, _Percent(p.margin)]);
    }

    final items =
        _Table(book['Detail Produk'], [17, 24, 20, 34, 28, 28, 12, 19, 19, 21, 19, 19, 19])
          ..header([
            'Tanggal bisnis',
            'No. pesanan',
            'Pembayaran',
            'Produk',
            'Varian',
            'Tambahan',
            'Jumlah',
            'Harga satuan',
            'Subtotal',
            'Alokasi diskon',
            'Omzet neto',
            'HPP',
            'Laba kotor',
          ]);
    for (final sale in stats.soldItems) {
      final item = sale.item;
      items.row([
        sale.order.salesDate,
        sale.order.orderNumber,
        sale.order.paymentMethod.label,
        item.productName,
        item.variantSummary,
        item.addonSummary,
        IntCellValue(item.quantity),
        item.unitPrice,
        item.subtotal,
        item.subtotal - sale.omzet,
        sale.omzet,
        item.costTotal,
        sale.omzet - item.costTotal,
      ]);
    }

    for (final type in TransactionType.values) {
      final movements = _Table(book[type.label], [18, 24, 44, 21, 20, 21])
        ..header([
          'Tanggal bisnis',
          'Dicatat (WIB)',
          'Deskripsi',
          type.isCredit ? 'Masuk ke' : 'Sumber dana',
          'Nominal',
          'Dampak saldo',
        ]);
      for (final tx in stats.activeTransactions.reversed.where((tx) => tx.type == type)) {
        movements.row([
          tx.businessDate,
          formatDateTimeWib(tx.createdAt),
          tx.description,
          tx.paymentMethod.label,
          tx.amount,
          tx.signedAmount,
        ]);
      }
      final amount = stats.amountFor(type);
      movements.row([
        'Total',
        null,
        null,
        null,
        amount,
        type.isCredit ? amount : -amount,
      ], highlight: true);
    }

    final cash = _Table(book['Tutup Kas'], [17, 21, 18, 19, 18, 18, 20, 20, 40])
      ..header([
        'Tanggal bisnis',
        'Status',
        'Kas awal',
        'Kas sistem',
        'Kas aktual',
        'Selisih',
        'Kembalian',
        'Setoran bersih',
        'Catatan',
      ]);
    final closed = {for (final r in records) r.businessDate: r};
    final dates = {...closed.keys, ...days.map((day) => day.stats.from)}.toList()..sort();
    for (final date in dates) {
      final r = closed[date];
      cash.row([
        date,
        r == null ? 'Belum ditutup' : 'Sudah ditutup',
        r?.openingCash ?? drawer?.openingCash,
        r?.closingCashExpected ?? drawer?.expectedCash,
        r?.closingCashActual,
        r?.cashVariance,
        r?.floatCash,
        r?.cashDeposited,
        r?.notes,
      ]);
    }

    final balances = _Table(book['Saldo per Metode'], [17, 20, 21, 19, 19, 19, 21, 21, 21])
      ..header([
        'Tanggal bisnis',
        'Metode',
        'Saldo sebelumnya',
        'Penjualan',
        'Pemasukan',
        'Pengeluaran',
        'Penarikan owner',
        'Perubahan saldo',
        'Saldo akhir',
      ]);
    for (final day in days) {
      for (final entry in day.balances.entries) {
        final flow = entry.value;
        balances.row([
          day.stats.from,
          entry.key.label,
          flow.opening,
          flow.sales,
          flow.income,
          -flow.expenses,
          -flow.withdrawals,
          flow.change,
          flow.closing,
        ]);
      }
    }
    final total = report.total;
    balances.row([
      'Total periode',
      'Semua metode',
      total.opening,
      total.sales,
      total.income,
      -total.expenses,
      -total.withdrawals,
      total.change,
      total.closing,
    ], highlight: true);
    return book;
  }
}

class _Percent {
  final double value;
  const _Percent(this.value);
}

/// Nominal tetap numerik dan tanggal tetap bisa difilter di spreadsheet.
class _Table {
  final Sheet sheet;
  _Table(this.sheet, List<double> widths) {
    for (final (i, width) in widths.indexed) {
      sheet.setColumnWidth(i, width);
    }
  }

  static final _heading = CellStyle(
    bold: true,
    fontColorHex: ExcelColor.white,
    backgroundColorHex: ExcelColor.fromHexString('FF1C1C1E'),
    verticalAlign: VerticalAlign.Center,
  );
  static final _total = CellStyle(
    bold: true,
    backgroundColorHex: ExcelColor.fromHexString('FFE4F4E9'),
  );
  static final _money = CellStyle(
    horizontalAlign: HorizontalAlign.Right,
    numberFormat: const CustomNumericNumFormat(formatCode: '"Rp" #,##0;[Red]-"Rp" #,##0'),
  );
  static final _date = CellStyle(
    numberFormat: const CustomDateTimeNumFormat(formatCode: 'dd/mm/yyyy'),
  );
  static final _percent = CellStyle(
    horizontalAlign: HorizontalAlign.Right,
    numberFormat: NumFormat.standard_10,
  );

  void header(List<String> labels) {
    sheet.setRowHeight(sheet.maxRows, 24);
    row(labels, heading: true);
  }

  void row(List<Object?> cells, {bool heading = false, bool highlight = false}) {
    final index = sheet.maxRows;
    for (final (i, value) in cells.indexed) {
      if (value == null) continue;
      final (cell, style) = switch (value) {
        DateTime d => (DateCellValue.fromDateTime(d), _date),
        // Di Chrome nominal bulat juga lolos pengecekan `is int`.
        IntCellValue count => (count, null),
        num n => (
          DoubleCellValue(n.toDouble()),
          highlight
              ? _total.copyWith(
                  numberFormat: _money.numberFormat,
                  horizontalAlignVal: HorizontalAlign.Right,
                )
              : _money,
        ),
        _Percent p => (DoubleCellValue(p.value / 100), _percent),
        _ => (
          TextCellValue(value.toString()),
          heading
              ? _heading
              : highlight
              ? _total
              : null,
        ),
      };
      sheet.updateCell(
        CellIndex.indexByColumnRow(columnIndex: i, rowIndex: index),
        cell,
        cellStyle: style,
      );
    }
  }
}
