import 'package:pdf/widgets.dart' as pw;

import '../../helpers/date_helper.dart';
import '../../models/daily_cash_record.dart';
import '../finance_service.dart';
import 'report_pdf_components.dart';

List<pw.Widget> monthlyReportPdf(FinancialReport report, List<DailyCashRecord> records) {
  final stats = report.stats;
  final flow = report.total;
  final cash = CashClosingSummary(stats, records);
  final unclosed = cash.unclosedDays.toList()..sort();
  return [
    metrics([
      ('Omzet', money(stats.revenue)),
      ('Laba kotor', money(stats.grossProfit)),
      ('Pengeluaran', money(flow.expenses)),
      ('Perubahan saldo', money(flow.change)),
    ]),
    ...section('01    Statistik penjualan', profitTable(stats, monthly: true)),
    ...section('02    Penjualan per minggu', _weeklySales(stats)),
    ...section('03    Penerimaan pembayaran', paymentsTable(stats, monthly: true)),
    pw.NewPage(),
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
    ...section(
      '07    Rekap tutup kas',
      reportTable(
        ['Keterangan', 'Hasil'],
        [
          ['Hari dengan aktivitas pesanan', '${cash.activeDays.length} hari'],
          ['Hari aktif sudah tutup kas', '${cash.activeDays.length - unclosed.length} hari'],
          ['Hari aktif belum tutup kas', '${unclosed.length} hari'],
          if (cash.records.isNotEmpty) ...[
            ['Hari dengan selisih kas', '${cash.discrepancies.length} hari'],
            ['Total selisih kas bersih', money(cash.variance)],
          ],
        ],
        total: cash.records.isEmpty ? null : ['Total setoran bersih', money(cash.deposits)],
      ),
      caption: [
        if (cash.records.isEmpty) 'Belum ada tutup kas pada periode ini.',
        if (unclosed.isNotEmpty) 'Tanggal belum ditutup: ${unclosed.map((d) => d.day).join(', ')}.',
        if (cash.records.isNotEmpty) 'Setoran ke owner tetap termasuk dalam saldo usaha.',
      ].join(' '),
    ),
    if (cash.discrepancies.isNotEmpty)
      ...section(
        '08    Selisih kas yang perlu diperiksa',
        reportTable(
          ['Tanggal', 'Kas sistem', 'Kas aktual', 'Selisih'],
          [
            for (final r in cash.discrepancies)
              [
                formatBusinessDateShort(r.businessDate),
                money(r.closingCashExpected),
                money(r.closingCashActual),
                money(r.cashVariance ?? r.signedVariance),
              ],
          ],
          widths: [25, 25, 25, 25],
        ),
        split: true,
      ),
  ];
}

pw.Widget _weeklySales(PeriodStats stats) {
  final weeks = stats.salesByWeek;
  final peak = weeks.fold(0.0, (max, w) => w.revenue > max ? w.revenue : max);
  return reportTable(
    ['Periode', 'Perbandingan omzet', 'Omzet'],
    [
      for (final week in weeks)
        [
          week.from == week.to
              ? formatBusinessDateShort(week.from)
              : '${week.from.day}–${formatBusinessDateShort(week.to)}',
          pw.LinearProgressIndicator(
            value: peak == 0 ? 0 : week.revenue / peak,
            valueColor: ink,
            backgroundColor: shaded,
            minHeight: 6,
          ),
          money(week.revenue),
        ],
    ],
    widths: [26, 47, 27],
    numericFrom: 2,
    total: ['Total', '', money(stats.revenue)],
    empty: 'Belum ada penjualan pada periode ini.',
  );
}
