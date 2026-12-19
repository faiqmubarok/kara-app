import 'package:pdf/widgets.dart' as pw;

import '../../helpers/date_helper.dart';
import '../../models/cashier_daily_summary.dart';
import '../../models/daily_cash_record.dart';
import '../../models/order.dart';
import '../finance_service.dart';
import 'report_pdf_components.dart';

List<pw.Widget> dailyReportPdf(
  FinancialReport report,
  CashierDailySummary drawer,
  DailyCashRecord? closing,
) {
  final stats = report.stats;
  final flow = report.total;
  final notes = closing?.notes;
  return [
    metrics([
      ('Omzet', money(stats.revenue)),
      ('Pesanan selesai', '${stats.orderCount}'),
      ('Item terjual', '${stats.itemsSold}'),
      ('Laba kotor', money(stats.grossProfit)),
    ]),
    ...section('01    Perhitungan laba', profitTable(stats)),
    ...section('02    Penerimaan pembayaran', paymentsTable(stats)),
    ...section('03    Penjualan per produk', productTable(stats), split: true),
    ...section(
      '04    Transaksi di luar penjualan',
      reportTable(
        ['Keterangan', 'Jenis', 'Metode', 'Nominal'],
        [
          for (final tx in stats.activeTransactions.reversed)
            for (final (i, description) in textChunks(tx.description).indexed)
              [
                description,
                i == 0 ? tx.type.label : '',
                i == 0 ? tx.paymentMethod.label : '',
                i == 0 ? money(tx.signedAmount) : '',
              ],
        ],
        widths: [37, 22, 18, 23],
        numericFrom: 3,
        total: ['Mutasi bersih', '', '', money(flow.income - flow.expenses - flow.withdrawals)],
        empty: 'Tidak ada transaksi tambahan.',
      ),
      split: true,
    ),
    pw.NewPage(freeSpace: 440),
    ...section(
      '05    Perubahan saldo usaha',
      balanceTable(report),
      caption: 'HPP sudah masuk perhitungan laba dan tidak dipotong lagi dari saldo usaha.',
    ),
    ...section(
      '06    Rekonsiliasi kas laci',
      reportTable(
        ['Keterangan', 'Nominal'],
        [
          ['Kas awal', money(closing?.openingCash ?? drawer.openingCash)],
          ['Penjualan tunai', money(drawer.cash)],
          if (closing != null) ...[
            ['Kas seharusnya', money(closing.closingCashExpected)],
            ['Kas fisik aktual', money(closing.closingCashActual)],
            [
              closing.hasVariance ? 'Selisih kas · Perlu diperiksa' : 'Selisih kas',
              money(closing.cashVariance ?? closing.signedVariance),
            ],
            ['Kas kembalian besok', money(closing.floatCash)],
          ],
        ],
        total: closing == null
            ? ['Kas seharusnya', money(drawer.expectedCash)]
            : ['Setoran bersih ke owner', money(closing.cashDeposited)],
      ),
      caption: [
        if (closing == null) 'Kas belum ditutup. Pengeluaran owner tidak memotong kas laci.',
        if (closing != null &&
            (drawer.openingCash + drawer.cash - drawer.expectedCash).abs() > 0.005)
          'Kas seharusnya mengikuti nilai saat finalisasi lama.',
        if (closing != null) 'Setoran ke owner tetap uang usaha, berbeda dari penarikan pribadi.',
        if (drawer.previousUnclosed) 'Ada hari sebelumnya yang belum ditutup. Periksa kas awal.',
        if (drawer.processing > 0) '${drawer.processing} pesanan masih diproses.',
      ].join(' '),
    ),
    if (notes != null && notes.trim().isNotEmpty)
      for (final (i, line) in textChunks(notes, size: 500).indexed)
        note(i == 0 ? 'Catatan tutup kas: $line' : line),
    ...section(
      '07    Rincian pesanan selesai',
      reportTable(
        ['Jam WIB', 'Pelanggan', 'Produk', 'Bayar', 'Total'],
        [for (final order in stats.completedOrders.reversed) ..._orderRows(order)],
        widths: [11, 19, 39, 11, 20],
        numericFrom: 4,
        total: ['Total', '${stats.orderCount} pesanan', '', '', money(stats.revenue)],
        empty: 'Belum ada pesanan selesai.',
      ),
      split: true,
    ),
  ];
}

Iterable<List<String>> _orderRows(Order order) sync* {
  final customer = textChunks(order.customerName ?? '', size: 90).toList();
  final products = textChunks(
    order.items.map((item) => '${item.productName} ×${item.quantity}').join(', '),
  ).toList();
  for (var i = 0; i < products.length || i < customer.length; i++) {
    yield [
      i == 0 ? formatTimeWib(order.createdAt) : 'Lanj.',
      i < customer.length ? customer[i] : '',
      i < products.length ? products[i] : '',
      i == 0 ? order.paymentMethod.label : '',
      i == 0 ? money(order.total) : '',
    ];
  }
}
