import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;

import '../../helpers/thousand_separator_formatter.dart';
import '../../helpers/date_helper.dart';
import '../../models/order.dart';
import '../finance_service.dart';

const ink = PdfColor.fromInt(0xff1c1c1e);
const muted = PdfColor.fromInt(0xff55585d);
const rule = PdfColor.fromInt(0xffd9dbde);
const shaded = PdfColor.fromInt(0xffeceef0);

String money(double? amount) {
  if (amount == null) return '—';
  final number = ThousandSeparatorFormatter.format(amount.abs().toStringAsFixed(0));
  return amount < 0 ? '(Rp $number)' : 'Rp $number';
}

String percent(double value) => '${value.toStringAsFixed(2).replaceAll('.', ',')}%';

pw.TextStyle style(double size, {bool bold = false, PdfColor color = ink}) => pw.TextStyle(
  fontSize: size,
  color: color,
  fontWeight: bold ? pw.FontWeight.bold : pw.FontWeight.normal,
);

pw.Widget reportHeader(pw.ImageProvider logo, String title, String period, String status) =>
    pw.Container(
      margin: const pw.EdgeInsets.only(bottom: 12),
      padding: const pw.EdgeInsets.only(bottom: 12),
      decoration: const pw.BoxDecoration(
        border: pw.Border(bottom: pw.BorderSide(color: ink)),
      ),
      child: pw.Row(
        children: [
          pw.Image(logo, width: 74),
          pw.SizedBox(width: 20),
          pw.Expanded(
            child: pw.Column(
              crossAxisAlignment: pw.CrossAxisAlignment.start,
              children: [
                pw.Text(title, style: style(19, bold: true)),
                pw.SizedBox(height: 3),
                pw.Text(period, style: style(10, color: muted)),
              ],
            ),
          ),
          pw.Container(
            padding: const pw.EdgeInsets.symmetric(horizontal: 9, vertical: 5),
            color: shaded,
            child: pw.Text(status, style: style(9, bold: true)),
          ),
        ],
      ),
    );

pw.Widget reportFooter(pw.Context context, String period, String exported) => pw.Container(
  margin: const pw.EdgeInsets.only(top: 14),
  padding: const pw.EdgeInsets.only(top: 8),
  decoration: const pw.BoxDecoration(
    border: pw.Border(top: pw.BorderSide(color: rule)),
  ),
  child: pw.Row(
    mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
    children: [
      pw.Text('KARA COFFEE   /   $period', style: style(8, bold: true)),
      pw.Text('Diekspor $exported WIB', style: style(8, color: muted)),
      pw.Text('Halaman ${context.pageNumber} / ${context.pagesCount}', style: style(8)),
    ],
  ),
);

pw.Widget metrics(List<(String, String)> values) => pw.Row(
  children: [
    for (final (index, (label, value)) in values.indexed) ...[
      if (index > 0) pw.SizedBox(width: 5),
      pw.Expanded(
        child: pw.Container(
          height: 54,
          color: index == 0 ? ink : shaded,
          padding: const pw.EdgeInsets.symmetric(horizontal: 10),
          child: pw.Column(
            crossAxisAlignment: pw.CrossAxisAlignment.start,
            mainAxisAlignment: pw.MainAxisAlignment.center,
            children: [
              pw.Text(
                label.toUpperCase(),
                style: style(8, bold: true, color: index == 0 ? PdfColors.white : muted),
              ),
              pw.SizedBox(height: 4),
              pw.FittedBox(
                fit: pw.BoxFit.scaleDown,
                child: pw.Text(
                  value,
                  style: style(15, bold: true, color: index == 0 ? PdfColors.white : ink),
                ),
              ),
            ],
          ),
        ),
      ),
    ],
  ],
);

pw.Widget note(String text) => pw.Padding(
  padding: const pw.EdgeInsets.only(top: 6),
  child: pw.Text(text, style: style(9, color: muted)),
);

/// Satu baris tabel PDF tidak bisa dipotong antarhalaman.
Iterable<String> textChunks(String value, {int size = 220}) sync* {
  final text = value.trim().replaceAll(RegExp(r'\s+'), ' ');
  if (text.isEmpty) {
    yield '—';
    return;
  }
  if (text.length <= size) {
    yield text;
    return;
  }
  final chars = text.runes.toList();
  var start = 0;
  while (start + size < chars.length) {
    final space = chars.lastIndexOf(32, start + size);
    final end = space > start ? space : start + size;
    yield String.fromCharCodes(chars, start, end);
    start = chars[end] == 32 ? end + 1 : end;
  }
  yield String.fromCharCodes(chars, start);
}

/// Bagian pendek selalu utuh. Tabel panjang harus menjadi anak langsung
/// MultiPage agar bisa dilanjutkan dengan kepala tabel di halaman berikutnya.
List<pw.Widget> section(String title, pw.Widget body, {bool split = false, String? caption}) {
  final children = [
    pw.Padding(
      padding: const pw.EdgeInsets.only(top: 16, bottom: 7),
      child: pw.Text(title, style: style(13, bold: true)),
    ),
    body,
    if (caption != null) note(caption),
  ];
  if (split) return [pw.NewPage(freeSpace: 125), ...children];
  return [
    pw.Inseparable(
      child: pw.Column(crossAxisAlignment: pw.CrossAxisAlignment.start, children: children),
    ),
  ];
}

pw.Widget reportTable(
  List<String> headers,
  List<List<Object>> rows, {
  List<double> widths = const [65, 35],
  int numericFrom = 1,
  List<String>? total,
  String? empty,
}) {
  if (rows.isEmpty && empty != null) return pw.Text(empty, style: style(10, color: muted));

  pw.TableRow row(List<Object> cells, {bool heading = false, bool highlight = false}) {
    final textStyle = style(
      heading ? 9 : 10,
      bold: heading || highlight,
      color: heading ? PdfColors.white : ink,
    );
    pw.Widget content(int index, Object value) {
      if (value is pw.Widget) return value;
      final text = pw.Text(value.toString(), style: textStyle);
      if (index < numericFrom || value == '') return text;
      return pw.Align(
        alignment: pw.Alignment.centerRight,
        child: pw.FittedBox(fit: pw.BoxFit.scaleDown, child: text),
      );
    }

    return pw.TableRow(
      repeat: heading,
      decoration: pw.BoxDecoration(
        color: heading
            ? ink
            : highlight
            ? shaded
            : null,
      ),
      children: [
        for (final (i, cell) in cells.indexed)
          pw.Padding(
            padding: const pw.EdgeInsets.symmetric(horizontal: 7, vertical: 5),
            child: content(i, cell),
          ),
      ],
    );
  }

  return pw.Table(
    defaultVerticalAlignment: pw.TableCellVerticalAlignment.middle,
    columnWidths: {for (final (i, width) in widths.indexed) i: pw.FlexColumnWidth(width)},
    border: const pw.TableBorder(
      horizontalInside: pw.BorderSide(color: rule, width: 0.5),
      bottom: pw.BorderSide(color: rule, width: 0.5),
    ),
    children: [
      row(headers, heading: true),
      for (final cells in rows) row(cells),
      if (total != null) row(total, highlight: true),
    ],
  );
}

pw.Widget profitMetrics(PeriodStats stats) => metrics([
  ('Omzet', money(stats.revenue)),
  ('Laba kotor', money(stats.grossProfit)),
  ('Beban operasional', money(stats.profit.operating)),
  (stats.profit.estimated ? 'Laba bersih (estimasi)' : 'Laba bersih', money(stats.netProfit)),
]);

pw.Widget profitTable(PeriodStats stats, {bool monthly = false}) => reportTable(
  ['Keterangan', 'Nilai'],
  [
    if (monthly) ...[
      ['Pesanan selesai', stats.orderCount],
      ['Item terjual', stats.itemsSold],
      ['Rata-rata nilai pesanan', money(stats.averageOrder)],
    ],
    ['Penjualan sebelum diskon', money(stats.subtotal)],
    ['Diskon dan promo', money(-stats.discount)],
    ['Omzet setelah diskon', money(stats.revenue)],
    ['HPP produk terjual', money(-stats.totalCost)],
    [
      'Laba kotor${stats.revenue > 0 ? ' · ${percent(stats.grossMargin)}' : ''}',
      money(stats.grossProfit),
    ],
    ['Pendapatan lain di luar modal', money(stats.profit.otherIncome)],
    ['Beban operasional', money(-stats.profit.operating)],
    if (stats.profit.tax > 0) ['Pajak', money(-stats.profit.tax)],
    if (stats.profit.pendingExpense > 0)
      ['Pengeluaran belum berkategori', money(-stats.profit.pendingExpense)],
  ],
  total: [
    stats.profit.estimated ? 'Laba bersih (estimasi)' : 'Laba bersih',
    money(stats.netProfit),
  ],
);

pw.Widget paymentsTable(PeriodStats stats, {bool monthly = false}) => reportTable(
  ['Metode', 'Pesanan', 'Omzet', if (monthly) 'Kontribusi'],
  [
    for (final method in PaymentMethodType.values)
      [
        method == PaymentMethodType.cash ? 'Tunai' : 'QRIS / GoPay',
        stats.countFor(method),
        money(stats.sales(method)),
        if (monthly) stats.revenue > 0 ? percent(stats.sales(method) / stats.revenue * 100) : '—',
      ],
  ],
  widths: monthly ? [35, 15, 30, 20] : [45, 20, 35],
  total: [
    'Total',
    '${stats.orderCount}',
    money(stats.revenue),
    if (monthly) stats.revenue > 0 ? '100%' : '—',
  ],
);

pw.Widget productTable(PeriodStats stats, {bool monthly = false}) => reportTable(
  ['Produk', 'Qty', 'Omzet', 'HPP', 'Laba kotor', if (monthly) 'Margin'],
  [
    for (final p in stats.salesByProduct)
      for (final (i, name) in textChunks(p.name).indexed)
        [
          name,
          i == 0 ? p.qty : '',
          i == 0 ? money(p.omzet) : '',
          i == 0 ? money(p.hpp) : '',
          i == 0 ? money(p.profit) : '',
          if (monthly)
            i > 0
                ? ''
                : p.omzet > 0
                ? percent(p.margin)
                : '—',
        ],
  ],
  widths: monthly ? [28, 7, 18, 18, 18, 11] : [33, 7, 20, 20, 20],
  total: [
    'Total',
    '${stats.itemsSold}',
    money(stats.revenue),
    money(stats.totalCost),
    money(stats.grossProfit),
    if (monthly) stats.revenue > 0 ? percent(stats.grossMargin) : '—',
  ],
  empty: 'Belum ada produk terjual.',
);

pw.Widget balanceTable(FinancialReport report, {bool monthly = false}) {
  final flows = [...report.balances.values, report.total];
  List<String> line(String label, double Function(BalanceFlow flow) value) => [
    label,
    for (final flow in flows) money(value(flow)),
  ];

  return reportTable(
    ['Keterangan', for (final method in report.balances.keys) method.label, 'Total'],
    [
      if (monthly) line('Saldo awal', (f) => f.opening),
      line('Penjualan', (f) => f.sales),
      line('Pemasukan lain', (f) => f.income),
      line('Pengeluaran', (f) => -f.expenses),
      line('Penarikan owner', (f) => -f.withdrawals),
      if (report.stats.transfers.isNotEmpty) line('Transfer neto', (f) => f.netTransfer),
      if (monthly) line('Perubahan saldo', (f) => f.change),
    ],
    widths: [30, for (final _ in flows) 70 / flows.length],
    total: monthly
        ? line('Saldo akhir usaha', (f) => f.closing)
        : line('Perubahan saldo', (f) => f.change),
  );
}

List<pw.Widget> cashDetails(FinancialReport report) => [
  if (report.pockets.isNotEmpty)
    ...section(
      'Posisi akhir per kantong',
      reportTable(
        ['Kantong', 'Saldo'],
        [
          for (final e in report.pockets.entries) [e.key.label, money(e.value)],
        ],
        widths: [65, 35],
      ),
    ),
  if (report.stats.withdrawalsByOwner.isNotEmpty)
    ...section(
      'Penarikan per owner',
      reportTable(
        ['Owner', 'Nominal'],
        [
          for (final e in report.stats.withdrawalsByOwner.entries) [e.key, money(e.value)],
        ],
        widths: [65, 35],
      ),
      split: true,
    ),
  if (report.stats.transfers.isNotEmpty)
    ...section(
      'Pindah Kas',
      reportTable(
        ['Tanggal', 'Keterangan', 'Oleh', 'Biaya admin', 'Nominal'],
        [
          for (final t in report.stats.transfers)
            [
              formatBusinessDateShort(t.businessDate),
              t.label.replaceAll('→', 'ke'),
              t.actor,
              money(t.fee),
              money(t.amount),
            ],
        ],
        widths: [16, 27, 18, 19, 20],
        numericFrom: 4,
      ),
      split: true,
    ),
];
