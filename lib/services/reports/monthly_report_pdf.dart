import 'package:pdf/widgets.dart' as pw;

import '../../helpers/date_helper.dart';
import '../finance_service.dart';
import 'report_pdf_components.dart';

List<pw.Widget> monthlyReportPdf(FinancialReport report) {
  final stats = report.stats;
  final flow = report.total;
  return [
    profitMetrics(stats),
    ...section(
      '01    Perhitungan laba',
      profitTable(stats, monthly: true),
      caption: stats.profit.estimated ? stats.profit.note : null,
    ),
    ...section('02    Penjualan dan arus kas per minggu', _weeklyPerformance(stats)),
    ...section('03    Penerimaan pembayaran', paymentsTable(stats, monthly: true)),
    ...section('04    Penjualan per produk', productTable(stats, monthly: true), split: true),
    ...section(
      '05    Rekap pengeluaran',
      reportTable(
        ['Keterangan', 'Frekuensi', 'Nominal'],
        [
          for (final expense in stats.expensesByDescription)
            for (final (i, description) in textChunks(expense.description).indexed)
              [description, i == 0 ? '${expense.count}×' : '', i == 0 ? money(expense.total) : ''],
        ],
        widths: [55, 15, 30],
        total: ['Total pengeluaran', '', money(flow.expenses)],
        empty: 'Tidak ada pengeluaran tercatat.',
      ),
      split: true,
    ),
    pw.NewPage(freeSpace: 470),
    ...section(
      '06    Pergerakan dan saldo akhir usaha',
      balanceTable(report, monthly: true),
      caption:
          'Saldo mengikuti transaksi tercatat hingga akhir periode. Cocokkan QRIS dan bank '
          'dengan dana yang sudah masuk. Pengeluaran bisa mencakup belanja stok atau peralatan.',
    ),
    ...cashDetails(report),
  ];
}

pw.Widget _weeklyPerformance(PeriodStats stats) {
  return reportTable(
    ['Periode', 'Omzet', 'Masuk', 'Keluar', 'Arus kas bersih'],
    [
      for (final week in stats.weeks)
        [
          week.from == week.to
              ? formatBusinessDateShort(week.from)
              : '${week.from.day}–${formatBusinessDateShort(week.to)}',
          money(week.flow.sales),
          money(week.flow.incoming),
          money(week.flow.outgoing),
          money(week.flow.change),
        ],
    ],
    widths: [21, 19, 19, 19, 22],
    total: [
      'Total',
      money(stats.revenue),
      money(stats.flow.incoming),
      money(stats.flow.outgoing),
      money(stats.flow.change),
    ],
  );
}
