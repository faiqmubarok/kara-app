import 'dart:ui' show Rect;

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart' show rootBundle;
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:share_plus/share_plus.dart';

import '../helpers/date_helper.dart';
import '../models/cashier_daily_summary.dart';
import '../models/daily_cash_record.dart';
import 'business_query.dart';
import 'daily_cash_service.dart';
import 'finance_service.dart';
import 'reports/daily_report_pdf.dart';
import 'reports/monthly_report_pdf.dart';
import 'reports/report_pdf_components.dart';

class PdfExportService {
  PdfExportService._();

  static Future<void> export(
    FinancialReport report, {
    CashierDailySummary? drawer,
    required Rect shareOrigin,
  }) async {
    final stats = report.stats;
    final records = await DailyCashService.finalizedForPeriod(stats.from, stats.to, drawer: drawer);
    final bytes = await buildPdf(report, records, drawer: drawer);
    final date = dateKey(stats.from);
    final name = drawer == null
        ? 'Kara_Bulanan_${date.substring(0, 7)}.pdf'
        : 'Kara_Harian_$date.pdf';
    final file = XFile.fromData(bytes, mimeType: 'application/pdf', name: name);
    if (kIsWeb) {
      await file.saveTo(name);
    } else {
      await Share.shareXFiles(
        [file],
        subject: name,
        fileNameOverrides: [name],
        sharePositionOrigin: shareOrigin,
      );
    }
  }

  static Future<Uint8List> buildPdf(
    FinancialReport report,
    List<DailyCashRecord> records, {
    CashierDailySummary? drawer,
  }) async {
    final (logo, regular, bold) = await (
      rootBundle.load('lib/assets/kara-logo.png'),
      rootBundle.load('lib/assets/fonts/Lato-Regular.ttf'),
      rootBundle.load('lib/assets/fonts/Lato-Bold.ttf'),
    ).wait;
    return compute(_render, (
      report: report,
      records: records,
      drawer: drawer,
      logo: logo,
      regular: regular,
      bold: bold,
      exported: DateTime.now().toUtc(),
    ));
  }

  static Future<Uint8List> _render(
    ({
      FinancialReport report,
      List<DailyCashRecord> records,
      CashierDailySummary? drawer,
      ByteData logo,
      ByteData regular,
      ByteData bold,
      DateTime exported,
    })
    data,
  ) {
    final stats = data.report.stats;
    final drawer = data.drawer;
    final logo = pw.MemoryImage(Uint8List.sublistView(data.logo));
    final title = drawer == null ? 'Laporan Keuangan Bulanan' : 'Laporan Keuangan Harian';
    final period = drawer == null
        ? '${formatBusinessDateShort(stats.from)} – ${formatBusinessDateShort(stats.to)}'
        : formatBusinessDate(stats.from);
    final status = drawer == null
        ? (stats.to == getBusinessDate(data.exported) ? 'Bulan berjalan' : 'Bulan lengkap')
        : (drawer.isFinalized ? 'Sudah tutup kas' : 'Belum tutup kas');
    final document = pw.Document(
      title: '$title · $period',
      author: 'Kara Coffee',
      theme: pw.ThemeData.withFont(base: pw.Font.ttf(data.regular), bold: pw.Font.ttf(data.bold)),
    );
    document.addPage(
      pw.MultiPage(
        pageFormat: PdfPageFormat.a4,
        margin: const pw.EdgeInsets.fromLTRB(34, 28, 34, 24),
        maxPages: 200,
        header: (_) => reportHeader(logo, title, period, status),
        footer: (ctx) => reportFooter(ctx, period, formatDateTimeWib(data.exported)),
        build: (_) => drawer == null
            ? monthlyReportPdf(data.report, data.records)
            : dailyReportPdf(data.report, drawer, data.records.singleOrNull),
      ),
    );
    return document.save();
  }
}
