import 'package:pdf/widgets.dart' as pw;

import '../../helpers/date_helper.dart';
import '../../models/cash.dart';
import '../../models/order.dart';
import '../finance_service.dart';
import 'monthly_report_data.dart';
import 'report_pdf_components.dart';

List<pw.Widget> monthlyReportPdf(FinancialReport report, {required bool running}) {
  final data = MonthlyReportData(report, running: running);
  final stats = report.stats;
  return [
    ...section('01    Ringkasan Kinerja Bulanan', _summary(data)),
    ...section(
      '02    Perbandingan dengan Bulan Sebelumnya',
      _comparison(data),
      caption: _comparisonNote(data),
    ),
    ...section(
      '03    Perhitungan Laba Kotor dan Bersih',
      _profit(stats),
      caption: stats.profit.estimated ? stats.profit.note : null,
    ),
    ...section(
      '04    Performa Penjualan Mingguan',
      _weeklyPerformance(stats),
      caption: _salesHighlights(data),
    ),
    ...section(
      '05    Produk Terjual dan Profitabilitas',
      _products(data),
      split: true,
      caption: _productHighlights(data),
    ),
    ...section(
      '06    Penerimaan Pembayaran dan Penggunaan Promo',
      _payments(stats),
      caption: data.promos.isEmpty ? 'Tidak ada diskon atau promo pada periode ini.' : null,
    ),
    if (data.promos.isNotEmpty) ...[
      pw.NewPage(freeSpace: 70),
      pw.SizedBox(height: 9),
      reportTable(
        ['Nama promo', 'Penggunaan', 'Total potongan'],
        [
          for (final entry in data.promos.entries)
            for (final (i, name) in textChunks(entry.key).indexed)
              [name, i == 0 ? '${entry.value.count}×' : '', i == 0 ? money(entry.value.total) : ''],
        ],
        widths: [50, 20, 30],
        verticalPadding: 3.5,
        total: ['Total', '${data.promoCount}×', money(stats.discount)],
      ),
    ],
    ..._expenses(data),
    ..._reconciliation(data),
    ...section('09    Evaluasi dan Catatan Manajemen', _evaluation(data)),
    pw.NewPage(),
    ...section('Lampiran    Rekap Harian', _dailyTable(data), split: true),
  ];
}

String _range(PeriodStats s) => s.from == s.to
    ? formatBusinessDateShort(s.to)
    : '${s.from.day}–${formatBusinessDateShort(s.to)}';

String _share(double amount, double base) => base > 0 ? percent(amount / base * 100) : '—';
String _netLabel(PeriodStats s) => s.profit.estimated ? 'Laba bersih (estimasi)' : 'Laba bersih';

pw.Widget _summary(MonthlyReportData data) {
  final s = data.stats;
  return reportTable(
    ['Indikator', 'Hasil'],
    [
      ['Penjualan kotor', money(s.subtotal)],
      ['Diskon dan promo', money(s.discount)],
      ['Omzet bersih', money(s.revenue)],
      ['Jumlah transaksi selesai', '${s.orderCount} transaksi'],
      ['Jumlah produk terjual', '${s.itemsSold} item'],
      ['Hari dengan penjualan', '${data.sellingDays.length} dari ${data.days.length} hari'],
      ['Rata-rata omzet per hari dengan penjualan', money(data.averageDaily)],
      ['Rata-rata nilai transaksi', money(s.averageOrder)],
      ['HPP produk terjual', money(s.totalCost)],
      [s.profit.missingCost ? 'Laba kotor (estimasi)' : 'Laba kotor', money(s.grossProfit)],
      ['Margin laba kotor', _share(s.grossProfit, s.revenue)],
      [_netLabel(s), money(s.netProfit)],
      ['Margin laba bersih', _share(s.netProfit, s.revenue)],
    ],
    verticalPadding: s.profit.estimated ? 2.5 : 3,
  );
}

pw.Widget _comparison(MonthlyReportData data) {
  final before = data.report.previousMonth;
  final now = data.compared;
  if (before == null) return note('Data bulan sebelumnya tidak tersedia.');
  List<String> row(String label, num a, num b, {bool count = false}) {
    final change = MonthlyReportData.change(a, b);
    return [
      label,
      count ? '$a' : money(a.toDouble()),
      count ? '$b' : money(b.toDouble()),
      change == null ? '—' : '${change > 0 ? '+' : ''}${percent(change)}',
    ];
  }

  return reportTable(
    ['Indikator', _range(before), _range(now), 'Perubahan'],
    [
      row('Omzet bersih', before.revenue, now.revenue),
      row('Transaksi selesai', before.orderCount, now.orderCount, count: true),
      row('Laba kotor', before.grossProfit, now.grossProfit),
      row('Laba bersih', before.netProfit, now.netProfit),
      row('Pengeluaran', before.flow.expenses, now.flow.expenses),
    ],
    widths: [29, 26, 26, 19],
    verticalPadding: now.profit.estimated ? 2.5 : 3,
  );
}

String? _comparisonNote(MonthlyReportData data) {
  final previous = data.report.previousMonth;
  if (previous == null) return null;
  final notes = [
    if (data.running) 'Kedua periode dibandingkan sampai tanggal ${data.compared.to.day}.',
    if (previous.orderCount == 0 && previous.activeTransactions.isEmpty)
      'Tidak ada transaksi pada periode pembanding.',
    if (previous.profit.estimated || data.compared.profit.estimated)
      'Perbandingan laba memuat estimasi.',
    if (previous.revenue <= 0 ||
        previous.grossProfit <= 0 ||
        previous.netProfit <= 0 ||
        previous.flow.expenses <= 0)
      'Persentase tidak dihitung jika nilai awal nol atau negatif.',
  ];
  return notes.isEmpty ? null : notes.join(' ');
}

pw.Widget _profit(PeriodStats s) {
  final p = s.profit;
  return reportTable(
    ['Komponen', 'Perhitungan', 'Nominal'],
    [
      ['Penjualan kotor', 'Harga jual sebelum potongan', money(s.subtotal)],
      ['Diskon dan promo', 'Total potongan penjualan', money(s.discount)],
      ['Omzet bersih', '${money(s.subtotal)} − ${money(s.discount)}', money(s.revenue)],
      ['HPP produk terjual', 'Total HPP ${s.itemsSold} item terjual', money(s.totalCost)],
      ['Laba kotor', '${money(s.revenue)} − ${money(s.totalCost)}', money(s.grossProfit)],
      ['Pendapatan lain', 'Di luar tambahan modal', money(p.otherIncome)],
      ['Beban operasional', 'Termasuk biaya admin, di luar HPP', money(p.operating)],
      ['Pajak', 'Pajak tercatat', money(p.tax)],
      if (p.pendingExpense > 0) ['Belum berkategori', 'Beban sementara', money(p.pendingExpense)],
    ],
    widths: [27, 51, 22],
    numericFrom: 2,
    verticalPadding: p.estimated ? 2.5 : 3,
    total: [
      _netLabel(s),
      'Laba kotor + pendapatan lain − beban − pajak${p.pendingExpense > 0 ? ' − beban sementara' : ''}',
      money(s.netProfit),
    ],
  );
}

pw.Widget _weeklyPerformance(PeriodStats stats) {
  List<String> line(String label, PeriodStats s) => [
    label,
    '${s.orderCount}',
    '${s.itemsSold}',
    money(s.revenue),
    money(s.grossProfit),
    _share(s.grossProfit, s.revenue),
  ];
  return reportTable(
    ['Periode', 'Transaksi', 'Item', 'Omzet bersih', 'Laba kotor', 'Margin'],
    [for (final week in stats.weeks) line(_range(week), week)],
    widths: [20, 12, 9, 23, 23, 13],
    verticalPadding: 3.5,
    total: line('Total', stats),
  );
}

String _salesHighlights(MonthlyReportData data) {
  final best = data.bestDay;
  if (best == null) return 'Tidak ada penjualan pada periode ini.';
  return [
    'Omzet mingguan tertinggi: ${_range(data.bestWeek!)} (${money(data.bestWeek!.revenue)}).',
    'Hari tertinggi: ${_range(best)} (${money(best.revenue)}).',
    if (data.lowestDay!.revenue < best.revenue)
      'Terendah di antara hari penjualan: ${_range(data.lowestDay!)} (${money(data.lowestDay!.revenue)}).',
  ].join(' ');
}

pw.Widget _products(MonthlyReportData data) {
  final s = data.stats;
  final missing = s.completedOrders.where((o) => o.items.isEmpty);
  final unknownRevenue = missing.fold(0.0, (sum, o) => sum + o.total);
  return reportTable(
    ['Produk', 'Qty', 'Diskon', 'Omzet bersih', 'HPP', 'Laba kotor', 'Margin'],
    [
      for (final p in data.productSales)
        for (final (i, name) in textChunks(p.name, size: 100).indexed)
          [
            name,
            i == 0 ? p.qty : '',
            i == 0 ? money(p.discount) : '',
            i == 0 ? money(p.omzet) : '',
            i == 0 ? money(p.hpp) : '',
            i == 0 ? money(p.profit) : '',
            i == 0 ? (p.missingCost ? '—' : _share(p.profit, p.omzet)) : '',
          ],
      if (missing.isNotEmpty)
        [
          'Produk tidak tercatat',
          '—',
          money(missing.fold<double>(0.0, (sum, o) => sum + o.discountAmount)),
          money(unknownRevenue),
          '—',
          '—',
          '—',
        ],
    ],
    widths: [25, 6, 12, 16, 15, 16, 10],
    total: [
      'Total',
      '${s.itemsSold}',
      money(s.discount),
      money(s.revenue),
      money(s.totalCost),
      money(s.grossProfit),
      _share(s.grossProfit, s.revenue),
    ],
    verticalPadding: 3.5,
    empty: 'Belum ada produk terjual.',
  );
}

String _short(String name) {
  final parts = textChunks(name, size: 60);
  return parts.length > 1 ? '${parts.first}…' : parts.first;
}

String? _productHighlights(MonthlyReportData data) {
  final notes = [
    if (data.bestSeller case final p?) 'Terlaris: ${_short(p.name)} (${p.qty} item).',
    if (data.productSales.firstOrNull case final p?)
      'Omzet tertinggi: ${_short(p.name)} (${money(p.omzet)}).',
    if (data.mostProfitable case final p?)
      'Laba kotor tertinggi: ${_short(p.name)} (${money(p.profit)}).',
    if (data.lowestMargin case final p?)
      'Margin terendah: ${_short(p.name)} (${percent(p.margin)}).',
    if (data.stats.profit.missingCost)
      'Peringkat laba dan margin hanya mencakup produk dengan HPP lengkap.',
    if (data.estimatedDiscount)
      'Diskon per produk pada pesanan lama diestimasi secara proporsional.',
  ];
  return notes.isEmpty ? null : notes.join(' ');
}

pw.Widget _payments(PeriodStats stats) => reportTable(
  ['Metode', 'Transaksi', 'Penerimaan', 'Kontribusi'],
  [
    for (final method in PaymentMethodType.values)
      [
        method.label,
        stats.countFor(method),
        money(stats.sales(method)),
        _share(stats.sales(method), stats.revenue),
      ],
  ],
  widths: [30, 20, 30, 20],
  verticalPadding: 3.5,
  total: ['Total', '${stats.orderCount}', money(stats.revenue), stats.revenue > 0 ? '100%' : '—'],
);

List<pw.Widget> _expenses(MonthlyReportData data) {
  final total = data.report.total.expenses;
  return [
    ...section(
      '07    Rekap Pengeluaran Bulanan',
      reportTable(
        ['Kategori', 'Frekuensi', 'Nominal', 'Persentase'],
        [
          for (final e in data.byExpense)
            for (final (i, name) in textChunks(e.key, size: 120).indexed)
              [
                name,
                i == 0 ? '${e.value.count}×' : '',
                i == 0 ? money(e.value.amount) : '',
                i == 0 ? _share(e.value.amount, total) : '',
              ],
        ],
        widths: [38, 16, 26, 20],
        verticalPadding: 3.5,
        total: ['Total', '${data.expenses.length}×', money(total), total > 0 ? '100%' : '—'],
        empty: 'Tidak ada pengeluaran pada periode ini.',
      ),
      split: true,
    ),
    if (data.descriptions.isNotEmpty)
      ...section(
        'Pengeluaran Berdasarkan Keterangan',
        reportTable(
          ['Keterangan', 'Frekuensi', 'Total pengeluaran'],
          [
            for (final e in data.descriptions)
              for (final (i, text) in textChunks(e.description).indexed)
                [text, i == 0 ? '${e.count}×' : '', i == 0 ? money(e.total) : ''],
          ],
          widths: [55, 16, 29],
          verticalPadding: 3.5,
          total: ['Total', '${data.expenses.length}×', money(total)],
        ),
        caption:
            'Pembelian stok dan aset mengurangi saldo. HPP hanya dihitung dari produk terjual.',
        split: true,
      ),
  ];
}

List<pw.Widget> _reconciliation(MonthlyReportData data) {
  final total = data.report.total;
  return [
    ...section('08    Rekonsiliasi Keuangan Bulanan', balanceTable(data)),
    if (data.transfers.isNotEmpty)
      ...section(
        'Perpindahan Saldo',
        reportTable(
          ['Dari', 'Ke', 'Frekuensi', 'Nominal', 'Biaya admin'],
          [
            for (final entry in data.transfers.entries)
              [
                entry.key.$1.label,
                entry.key.$2.label,
                '${entry.value.count}×',
                money(entry.value.amount),
                money(entry.value.fee),
              ],
          ],
          widths: [21, 21, 13, 24, 21],
          numericFrom: 2,
          verticalPadding: 3.5,
          total: [
            'Total',
            '',
            '${data.stats.transfers.length}×',
            money(data.transferTotal),
            money(data.transferFees),
          ],
        ),
        caption: 'Pindah kas tidak mengubah total saldo usaha. Biaya admin sudah termasuk dalam pengeluaran.',
        split: true,
      ),
    if (data.incomes.isNotEmpty)
      ...section(
        'Pemasukan Lain dan Tambahan Modal',
        reportTable(
          ['Tanggal', 'Keterangan', 'Kategori', 'Kantong tujuan', 'Nominal'],
          [
            for (final tx in data.incomes)
              for (final (i, name) in textChunks(tx.description, size: 100).indexed)
                [
                  i == 0 ? formatBusinessDateShort(tx.businessDate) : '',
                  name,
                  i == 0 ? tx.classification?.label ?? tx.category ?? 'Belum berkategori' : '',
                  i == 0 ? CashAccount.forTransaction(tx).label : '',
                  i == 0 ? money(tx.amount) : '',
                ],
          ],
          widths: [16, 26, 20, 18, 20],
          numericFrom: 4,
          verticalPadding: 3.5,
          total: ['Total', '', '', '', money(total.income)],
        ),
        caption:
            'Tambahan modal ${money(data.stats.profit.capital)} tidak termasuk omzet atau laba.',
        split: true,
      ),
    if (data.owners.isNotEmpty)
      ...section(
        'Penarikan per Owner',
        reportTable(
          ['Owner', 'Total penarikan'],
          [
            for (final e in data.owners.entries)
              for (final (i, name) in textChunks(e.key).indexed)
                [name, i == 0 ? money(e.value) : ''],
          ],
          verticalPadding: 3.5,
          total: ['Total', money(total.withdrawals)],
        ),
        split: true,
      ),
  ];
}

pw.Widget _evaluation(MonthlyReportData data) {
  final s = data.stats;
  final actions = [
    if (data.unverified > 0) 'Verifikasi pengeluaran yang tertunda.',
    if (data.needsCorrection > 0) 'Periksa pengeluaran yang perlu koreksi.',
    if (s.profit.pendingCount > 0) 'Lengkapi kategori transaksi.',
    if (s.profit.missingCost) 'Periksa HPP produk.',
    'Cocokkan saldo setiap kantong dengan uang tunai dan mutasi digital.',
  ];
  return reportTable(
    ['Aspek', 'Hasil evaluasi'],
    [
      [
        'Kinerja penjualan',
        s.orderCount == 0
            ? 'Tidak ada pesanan selesai.'
            : 'Omzet bersih ${money(s.revenue)} dari ${s.orderCount} transaksi.',
      ],
      [
        'Profitabilitas',
        '${_netLabel(s)} ${money(s.netProfit)}. '
            '${s.revenue > 0 ? 'Margin ${percent(s.netMargin)}.' : 'Margin tidak tersedia.'}',
      ],
      if (data.bestDay case final day?)
        ['Hari terbaik', '${_range(day)} dengan omzet ${money(day.revenue)}.'],
      if (data.bestSeller case final p?)
        ['Produk terlaris', '${_short(p.name)} terjual ${p.qty} item.'],
      if (data.mostProfitable case final p?)
        ['Laba kotor tertinggi', '${_short(p.name)} sebesar ${money(p.profit)}.'],
      if (data.byExpense.firstOrNull case final e?)
        [
          'Kategori pengeluaran terbesar',
          '${_short(e.key)} sebesar ${money(e.value.amount)} (${_share(e.value.amount, s.flow.expenses)}).',
        ]
      else
        ['Pengeluaran', 'Tidak ada pengeluaran tercatat.'],
      [
        'Penggunaan promo',
        data.promoCount == 0
            ? 'Tidak ada penggunaan promo.'
            : '${data.promoCount} penggunaan dengan total potongan ${money(s.discount)}.',
      ],
      if (data.unverified + data.needsCorrection > 0)
        [
          'Verifikasi pengeluaran',
          [
            if (data.unverified > 0) '${data.unverified} belum diverifikasi',
            if (data.needsCorrection > 0) '${data.needsCorrection} perlu koreksi',
          ].join(' · '),
        ],
      ['Tindak lanjut', actions.join(' ')],
    ],
    widths: [30, 70],
    numericFrom: 2,
    verticalPadding: 3.5,
  );
}

pw.Widget _dailyTable(MonthlyReportData data) {
  List<String> row(String label, PeriodStats s) => [
    label,
    '${s.orderCount}',
    money(s.revenue),
    money(s.totalCost),
    money(s.grossProfit),
    money(s.flow.expenses),
  ];
  return reportTable(
    ['Tanggal', 'Transaksi', 'Omzet bersih', 'HPP', 'Laba kotor', 'Pengeluaran'],
    [for (final day in data.days) row(formatBusinessDateShort(day.from), day)],
    widths: [16, 11, 19, 17, 18, 19],
    verticalPadding: 3.25,
    total: row('Total', data.stats),
  );
}
