import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;

import '../../helpers/thousand_separator_formatter.dart';
import '../finance_service.dart';
import 'report_data.dart';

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
  int? numericThrough,
  double verticalPadding = 5,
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
      if (index < numericFrom || index > (numericThrough ?? headers.length) || value == '') {
        return text;
      }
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
            padding: pw.EdgeInsets.symmetric(horizontal: 7, vertical: verticalPadding),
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

pw.Widget balanceTable(ReportData data) {
  final report = data.report;
  final total = report.total;
  List<String> line(String label, double Function(PocketFlow) getValue, double? sum) => [
    label,
    for (final account in data.accounts) money(getValue(report.pocketFlows[account]!)),
    money(sum),
  ];
  return pw.Column(
    crossAxisAlignment: pw.CrossAxisAlignment.start,
    children: [
      pw.Text('Posisi dan perubahan saldo', style: style(10, bold: true)),
      pw.SizedBox(height: 6),
      reportTable(
        ['Komponen', for (final account in data.accounts) account.label, 'Total'],
        [
          line('Saldo awal', (f) => f.opening, total.opening),
          line('Penjualan', (f) => f.sales, total.sales),
          line('Pemasukan lain', (f) => f.income, total.income),
          line('Pengeluaran', (f) => -f.expenses, -total.expenses),
          line('Penarikan owner', (f) => -f.withdrawals, -total.withdrawals),
          line('Pindah kas masuk', (f) => f.transferIn, null),
          line('Pindah kas keluar', (f) => -f.transferOut, null),
        ],
        widths: [23, ...List.filled(data.accounts.length + 1, 77 / (data.accounts.length + 1))],
        verticalPadding: 3.5,
        total: line('Saldo akhir', (f) => f.closing, total.closing),
      ),
      pw.SizedBox(height: 9),
      reportTable(
        ['Tunai tercatat', 'Saldo digital', 'Total saldo usaha', 'Perubahan saldo'],
        [
          [money(data.cash), money(data.digital), money(total.closing), money(total.change)],
        ],
        widths: [25, 25, 25, 25],
        numericFrom: 0,
      ),
    ],
  );
}
