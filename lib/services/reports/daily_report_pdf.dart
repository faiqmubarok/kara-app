import 'package:pdf/widgets.dart' as pw;

import '../../helpers/date_helper.dart';
import '../../models/cash.dart';
import '../../models/cashier_daily_summary.dart';
import '../../models/order.dart';
import '../finance_service.dart';
import 'report_pdf_components.dart';

List<pw.Widget> dailyReportPdf(FinancialReport report, CashierDailySummary drawer) {
  final stats = report.stats;
  final flow = report.total;
  return [
    profitMetrics(stats),
    ...section(
      '01    Perhitungan laba',
      profitTable(stats),
      caption: stats.profit.estimated ? stats.profit.note : null,
    ),
    ...section('02    Penerimaan pembayaran', paymentsTable(stats)),
    ...section('03    Penjualan per produk', productTable(stats), split: true),
    ...section(
      '04    Transaksi di luar penjualan',
      reportTable(
        ['Keterangan', 'Jenis', 'Kantong', 'Nominal'],
        [
          for (final tx in stats.activeTransactions.reversed)
            for (final (i, description) in textChunks(tx.description).indexed)
              [
                description,
                i == 0 ? tx.classification?.label ?? tx.type.label : '',
                i == 0 ? CashAccount.forTransaction(tx).label : '',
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
      '06    Mutasi Kas Kasir',
      reportTable(
        ['Keterangan', 'Nominal'],
        [
          ['Kas awal', money(drawer.openingCash)],
          ['Penjualan tunai', money(drawer.cash)],
          for (final e in drawer.movements.entries)
            [CashierDailySummary.movementLabel(e.key), money(e.value)],
        ],
        total: ['Saldo akhir Kas Kasir', money(drawer.expectedCash)],
      ),
    ),
    ...cashDetails(report),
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
