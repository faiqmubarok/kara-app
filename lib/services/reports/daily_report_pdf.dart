import 'package:pdf/widgets.dart' as pw;

import '../../helpers/date_helper.dart';
import '../../models/cash.dart';
import '../../models/cashier_daily_summary.dart';
import '../../models/order.dart';
import '../../models/transaction.dart';
import '../finance_service.dart';
import 'daily_report_data.dart';
import 'report_pdf_components.dart';

List<pw.Widget> dailyReportPdf(FinancialReport report, CashierDailySummary drawer) {
  final stats = report.stats;
  final data = DailyReportData(report);
  final margin = stats.revenue > 0 ? percent(stats.grossMargin) : '—';
  final orderNotes = [
    if (drawer.processing > 0) '${drawer.processing} pesanan masih diproses',
    if (drawer.cancelled > 0) '${drawer.cancelled} pesanan dibatalkan',
  ];
  return [
    ...section(
      '01    Ringkasan Kinerja Harian',
      reportTable(
        ['Indikator', 'Hasil'],
        [
          ['Omzet bersih', money(stats.revenue)],
          ['Jumlah transaksi selesai', '${stats.orderCount} transaksi'],
          ['Jumlah produk terjual', '${stats.itemsSold} item'],
          [
            stats.profit.missingCost ? 'Laba kotor (estimasi)' : 'Laba kotor',
            money(stats.grossProfit),
          ],
          ['Margin laba kotor', margin],
          ['Rata-rata transaksi', money(stats.averageOrder)],
        ],
        verticalPadding: 3.5,
      ),
      caption: orderNotes.isEmpty ? null : '${orderNotes.join(' · ')}. Tidak termasuk dalam omzet.',
    ),
    ...section(
      '02    Perhitungan Laba Harian',
      reportTable(
        ['Komponen', 'Perhitungan', 'Nominal'],
        [
          ['Penjualan kotor', 'Harga jual sebelum potongan', money(stats.subtotal)],
          [
            'Diskon dan promo',
            stats.discount > 0 ? 'Total potongan penjualan' : 'Tidak ada diskon/promo',
            money(stats.discount),
          ],
          [
            'Omzet bersih',
            '${money(stats.subtotal)} − ${money(stats.discount)}',
            money(stats.revenue),
          ],
          [
            'HPP produk terjual',
            'Total HPP ${stats.itemsSold} item terjual',
            money(stats.totalCost),
          ],
          [
            'Laba kotor',
            '${money(stats.revenue)} − ${money(stats.totalCost)}',
            money(stats.grossProfit),
          ],
        ],
        widths: [29, 48, 23],
        numericFrom: 2,
        total: [
          'Margin laba kotor',
          stats.revenue > 0
              ? '${money(stats.grossProfit)} ÷ ${money(stats.revenue)} × 100%'
              : 'Omzet bersih nol',
          margin,
        ],
      ),
      caption: stats.profit.missingCost
          ? 'Laba dan margin merupakan estimasi karena ada HPP yang kosong atau nol.'
          : null,
    ),
    ...section(
      '03    Laporan Produk Terjual',
      reportTable(
        ['Produk', 'Qty', 'Harga normal', 'Diskon', 'Omzet bersih'],
        [
          for (final product in data.products)
            for (final (i, name) in textChunks(_productLabel(product), size: 120).indexed)
              [
                name,
                i == 0 ? product.quantity : '',
                i == 0 ? money(product.unitPrice) : '',
                i == 0 ? money(product.discount) : '',
                i == 0 ? money(product.revenue) : '',
              ],
        ],
        widths: [36, 7, 19, 17, 21],
        total: ['Total', '${stats.itemsSold}', '—', money(stats.discount), money(stats.revenue)],
        empty: 'Belum ada produk terjual.',
      ),
      split: true,
      caption: data.products.isEmpty
          ? null
          : [
              if (data.bestSeller != null) 'Produk terlaris: ${_bestSeller(data)}',
              if (data.estimatedDiscount)
                'Diskon per produk untuk pesanan lama diestimasi secara proporsional.',
            ].join(' '),
    ),
    ...section(
      '04    Penerimaan Pembayaran',
      reportTable(
        ['Metode', 'Penerimaan penjualan', 'Keterangan'],
        [
          ['Tunai', money(stats.sales(PaymentMethodType.cash)), 'Uang tunai diterima kasir'],
          ['QRIS', money(stats.sales(PaymentMethodType.qris)), 'Pembayaran masuk ke Kas GoPay'],
        ],
        widths: [23, 29, 48],
        numericThrough: 1,
        total: ['Total', money(stats.revenue), 'Sama dengan omzet bersih'],
      ),
    ),
    ...section(
      '05    Laporan Seluruh Pengeluaran Hari Ini',
      reportTable(
        ['Tanggal', 'Keterangan', 'Kategori', 'Sumber dana', 'Nominal'],
        _transactions(data.expenses, showDate: true),
        widths: [16, 28, 20, 17, 19],
        numericFrom: 4,
        verticalPadding: 3.5,
        total: ['Total', '', '', '', money(report.total.expenses)],
        empty: 'Tidak ada pengeluaran hari ini.',
      ),
      split: true,
      caption: data.largestExpense == null
          ? null
          : 'Pengeluaran terbesar: ${_largestExpense(data)}',
    ),
    ..._reconciliation(data),
    ...section(
      '07    Evaluasi dan Catatan Manajemen',
      _evaluation(data, drawer.processing),
      split: data.promos.keys.fold(0, (sum, name) => sum + textChunks(name).length) > 4,
    ),
  ];
}

String _productLabel(DailyProduct product) => product.extras == 0
    ? product.name
    : '${product.name} (total tambahan ${money(product.extras)})';

List<List<String>> _transactions(List<AppTransaction> entries, {bool showDate = false}) => [
  for (final tx in entries)
    for (final (i, description) in textChunks(tx.description, size: 100).indexed)
      [
        if (showDate) i == 0 ? formatBusinessDateShort(tx.transactionDate) : '',
        description,
        i == 0 ? tx.classification?.label ?? tx.category ?? 'Belum berkategori' : '',
        i == 0 ? CashAccount.forTransaction(tx).label : '',
        i == 0 ? money(tx.amount) : '',
      ],
];

List<pw.Widget> _reconciliation(DailyReportData data) {
  final total = data.report.total;
  return [
    ...section('06    Rekonsiliasi Keuangan Harian', balanceTable(data)),
    if (data.stats.transfers.isNotEmpty)
      ...section(
        'Riwayat Perpindahan Saldo',
        reportTable(
          ['Jam WIB', 'Dari', 'Ke', 'Oleh', 'Nominal', 'Biaya admin'],
          [
            for (final t in data.stats.transfers.reversed)
              for (final (i, actor) in textChunks(
                [t.actor, if (t.notes?.trim().isNotEmpty == true) '· ${t.notes}'].join(' '),
                size: 95,
              ).indexed)
                [
                  i == 0 ? formatTimeWib(t.createdAt) : '',
                  i == 0 ? t.source.label : '',
                  i == 0 ? t.destination.label : '',
                  actor,
                  i == 0 ? money(t.amount) : '',
                  i == 0 ? money(t.fee) : '',
                ],
          ],
          widths: [11, 15, 15, 22, 19, 18],
          numericFrom: 4,
        ),
        split: true,
        caption: 'Pindah kas tidak mengubah total saldo usaha. Biaya admin sudah termasuk dalam pengeluaran.',
      ),
    if (data.incomes.isNotEmpty)
      ...section(
        'Pemasukan Lain',
        reportTable(
          ['Keterangan', 'Kategori', 'Kantong tujuan', 'Nominal'],
          _transactions(data.incomes),
          widths: [36, 22, 20, 22],
          numericFrom: 3,
          total: ['Total', '', '', money(total.income)],
        ),
        split: true,
      ),
    if (data.withdrawals.isNotEmpty)
      ...section(
        'Penarikan Owner',
        reportTable(
          ['Owner', 'Sumber dana', 'Nominal'],
          [
            for (final entry in data.withdrawals.entries)
              [entry.key.$1, entry.key.$2.label, money(entry.value)],
          ],
          widths: [45, 30, 25],
          numericFrom: 2,
          total: ['Total', '', money(total.withdrawals)],
        ),
        split: true,
      ),
  ];
}

String _short(String value) {
  final parts = textChunks(value, size: 80);
  return parts.length > 1 ? '${parts.first}…' : parts.first;
}

String _bestSeller(DailyReportData data) {
  final product = data.bestSeller;
  return product == null
      ? 'Belum ada data produk.'
      : '${_short(product.name)} (${product.qty} item).';
}

String _largestExpense(DailyReportData data) {
  final tx = data.largestExpense;
  return tx == null
      ? 'Tidak ada pengeluaran.'
      : '${_short(tx.description)} sebesar ${money(tx.amount)}.';
}

pw.Widget _evaluation(DailyReportData data, int processing) {
  final stats = data.stats;
  final change = data.report.total.change;
  final actions = [
    if (processing > 0) 'Periksa pesanan yang masih diproses.',
    if (data.unverified > 0) 'Verifikasi pengeluaran yang tertunda.',
    if (data.needsCorrection > 0) 'Periksa kembali pengeluaran yang perlu koreksi.',
    if (stats.profit.pendingCount > 0) 'Lengkapi kategori transaksi.',
    if (stats.profit.missingCost) 'Periksa HPP produk.',
    'Cocokkan uang fisik dan saldo digital dengan catatan sistem.',
  ];
  return reportTable(
    ['Aspek', 'Hasil evaluasi'],
    [
      [
        'Kinerja penjualan',
        stats.orderCount == 0
            ? 'Belum ada transaksi selesai.'
            : 'Omzet bersih ${money(stats.revenue)} dari ${stats.orderCount} transaksi.',
      ],
      ['Rata-rata transaksi', money(stats.averageOrder)],
      ['Produk terlaris', _bestSeller(data)],
      ['Pengeluaran terbesar', _largestExpense(data)],
      [
        'Diskon dan promo',
        stats.discount == 0
            ? 'Tidak ada diskon/promo. Total diskon ${money(0)}.'
            : 'Total potongan ${money(stats.discount)}.',
      ],
      for (final promo in data.promos.entries)
        for (final (index, name) in textChunks(promo.key).indexed)
          [
            index == 0 ? 'Penggunaan promo' : '',
            index == 0 ? '$name · ${promo.value.count}× · ${money(promo.value.total)}' : name,
          ],
      [
        'Perubahan saldo usaha',
        change == 0
            ? 'Saldo tidak berubah.'
            : '${change > 0 ? 'Bertambah' : 'Berkurang'} ${money(change.abs())}.',
      ],
      if (data.unverified + data.needsCorrection > 0)
        [
          'Verifikasi pengeluaran',
          [
            if (data.unverified > 0) '${data.unverified} belum diverifikasi',
            if (data.needsCorrection > 0) '${data.needsCorrection} perlu koreksi',
          ].join(' · '),
        ],
      if (stats.profit.pendingCount > 0)
        ['Kategori', '${stats.profit.pendingCount} transaksi belum berkategori.'],
      if (processing > 0) ['Pesanan', '$processing masih diproses, belum masuk omzet.'],
      ['Tindak lanjut', actions.join(' ')],
    ],
    widths: [28, 72],
    numericFrom: 2,
    verticalPadding: 3.5,
  );
}
