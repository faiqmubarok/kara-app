import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../helpers/date_helper.dart';
import '../../../helpers/thousand_separator_formatter.dart';
import '../../../models/cashier_daily_summary.dart';
import '../../../services/daily_cash_service.dart';
import '../../../theme/app_theme.dart';
import '../../../widgets/app_button.dart';
import '../../../widgets/app_sheet_frame.dart';
import '../../../widgets/app_text_field.dart';
import '../../transactions/widgets/report_section_card.dart';
import '../../transactions/widgets/tutup_kas_sheet.dart' show CashSummaryCard;

class CashierReportSheet extends StatefulWidget {
  const CashierReportSheet({super.key, required this.date, this.checkCash = false});
  final DateTime date;
  final bool checkCash;

  @override
  State<CashierReportSheet> createState() => _CashierReportSheetState();
}

class _CashierReportSheetState extends State<CashierReportSheet> {
  late Future<CashierDailySummary> _request = DailyCashService.summary(widget.date);

  void _reload() {
    final request = DailyCashService.summary(widget.date);
    setState(() {
      _request = request;
    });
  }

  Future<void> _openCheck() async {
    // Ambil ulang saat masuk dan keluar agar hasil finalisasi perangkat lain terbaca.
    await AppSheetFrame.show<void>(
      context,
      (_) => CashierReportSheet(date: widget.date, checkCash: true),
    );
    if (mounted) _reload();
  }

  @override
  Widget build(BuildContext context) => FutureBuilder(
    future: _request,
    builder: (context, snapshot) {
      final ready = snapshot.connectionState == ConnectionState.done;
      final data = ready ? snapshot.data : null;
      return AppSheetFrame(
        title: widget.checkCash ? 'Cek Kas' : 'Laporan Harian',
        subtitle: Text(
          '${formatBusinessDate(widget.date)}${data?.isFinalized == true ? ' • Sudah ditutup' : ''}',
        ),
        body: !ready
            ? widget.checkCash
                  ? const ReportSkeleton('Memuat data kas', sections: 1, fields: 1)
                  : const ReportSkeleton('Memuat laporan harian')
            : data == null
            ? ReportLoadState('Gagal memuat laporan', onRetry: _reload)
            : widget.checkCash
            ? data.canCheck
                  ? CashCheckForm(summary: data)
                  : const Text('Cek kas hanya tersedia pada hari bisnis aktif yang belum ditutup.')
            : _Report(data),
        footer: data == null
            ? null
            : !widget.checkCash && data.canCheck
            ? AppButton(
                label: 'Cek Kas',
                prefixIcon: Icons.point_of_sale_outlined,
                onPressed: _openCheck,
              )
            : AppButton(label: 'Tutup', onPressed: () => Navigator.pop(context)),
      );
    },
  );
}

class _Report extends StatelessWidget {
  const _Report(this.data);
  final CashierDailySummary data;

  @override
  Widget build(BuildContext context) => Column(
    spacing: 16,
    children: [
      ReportSectionCard(
        title: 'Total penjualan selesai',
        icon: Icons.receipt_long_outlined,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              reportIdr(data.total),
              style: const TextStyle(fontSize: 24, fontWeight: FontWeight.w700),
            ),
            const Divider(height: 24),
            ReportInfoRow('Tunai', reportIdr(data.cash), icon: Icons.payments_outlined),
            ReportInfoRow('QRIS', reportIdr(data.qris), icon: Icons.qr_code_scanner_rounded),
          ],
        ),
      ),
      ReportSectionCard(
        title: 'Rincian pesanan',
        child: Column(
          children: [
            ReportInfoRow('Diproses', '${data.processing}'),
            ReportInfoRow('Selesai', '${data.completed}'),
            ReportInfoRow('Dibatalkan', '${data.cancelled}'),
            if (data.processing > 0)
              const Text(
                'Pembayaran pesanan yang masih diproses belum masuk total penjualan.',
                style: TextStyle(color: AppColors.warningText),
              ),
          ],
        ),
      ),
      CashSummaryCard(title: 'Uang di laci', summary: data),
      if (data.products.isNotEmpty)
        ReportSectionCard(
          title: 'Produk terjual',
          icon: Icons.shopping_bag_outlined,
          child: Column(
            children: [
              for (final product in data.products)
                ReportInfoRow(product.name, '${product.quantity}×'),
              const Divider(height: 20),
              ReportInfoRow('Total item', '${data.itemsSold}', highlight: true),
            ],
          ),
        ),
    ],
  );
}

/// Nominal hanya hidup selama sheet terbuka. Tidak ada penyimpanan atau finalisasi.
class CashCheckForm extends StatefulWidget {
  const CashCheckForm({super.key, required this.summary});
  final CashierDailySummary summary;

  @override
  State<CashCheckForm> createState() => _CashCheckFormState();
}

class _CashCheckFormState extends State<CashCheckForm> {
  final _actual = TextEditingController();

  @override
  void dispose() {
    _actual.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final actual = double.tryParse(_actual.text.replaceAll('.', ''));
    final delta = actual == null ? null : actual - widget.summary.expectedCash;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      spacing: 16,
      children: [
        CashSummaryCard(title: 'Rincian uang tunai', summary: widget.summary),
        AppTextField(
          label: 'Kas fisik aktual',
          hint: 'Masukkan jumlah uang di laci',
          controller: _actual,
          prefixText: 'Rp ',
          keyboardType: TextInputType.number,
          textInputAction: TextInputAction.done,
          inputFormatters: [
            FilteringTextInputFormatter.digitsOnly,
            LengthLimitingTextInputFormatter(15),
            const ThousandSeparatorFormatter(),
          ],
          onChanged: (_) => setState(() {}),
        ),
        if (delta != null)
          Semantics(
            liveRegion: true,
            child: ReportSectionCard(
              child: ReportInfoRow(
                delta == 0
                    ? 'Kas sesuai'
                    : delta < 0
                    ? 'Uang kurang'
                    : 'Uang lebih',
                reportIdr(delta.abs()),
                icon: delta == 0 ? Icons.check_circle_outline : Icons.warning_amber_rounded,
                color: delta == 0
                    ? AppColors.successText
                    : delta < 0
                    ? AppColors.dangerText
                    : AppColors.warningText,
                highlight: true,
              ),
            ),
          ),
        const Text(
          'Hasil cek ini tidak disimpan. Tutup kas dilakukan oleh owner.',
          style: TextStyle(fontSize: 13, color: AppColors.primaryLight),
        ),
      ],
    );
  }
}
