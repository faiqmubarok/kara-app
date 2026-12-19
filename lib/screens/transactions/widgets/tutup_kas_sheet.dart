import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../helpers/date_helper.dart';
import '../../../helpers/thousand_separator_formatter.dart';
import '../../../models/cashier_daily_summary.dart';
import '../../../models/daily_cash_record.dart';
import '../../../services/daily_cash_service.dart';
import '../../../theme/app_theme.dart';
import '../../../widgets/app_button.dart';
import '../../../widgets/app_sheet_frame.dart';
import '../../../widgets/app_text_field.dart';
import 'report_section_card.dart';

/// Bottom sheet untuk tutup kas harian.
class TutupKasSheet extends StatefulWidget {
  final DateTime businessDate;
  final VoidCallback onFinalized;

  const TutupKasSheet({super.key, required this.businessDate, required this.onFinalized});

  @override
  State<TutupKasSheet> createState() => _TutupKasSheetState();
}

class _TutupKasSheetState extends State<TutupKasSheet> {
  final _actualCtrl = TextEditingController();
  final _floatCtrl = TextEditingController();
  final _notesCtrl = TextEditingController();

  DailyCashRecord? _record;
  CashierDailySummary? _summary;
  bool _loading = true;
  bool _saving = false;
  String? _error;

  double get _actual => double.tryParse(_actualCtrl.text.replaceAll('.', '')) ?? 0;
  double get _floatCash => double.tryParse(_floatCtrl.text.replaceAll('.', '')) ?? 0;
  double get _variance => _actual - _summary!.expectedCash;
  double get _deposited => _actual - _floatCash;

  @override
  void initState() {
    super.initState();
    _loadRecord();
  }

  @override
  void dispose() {
    _actualCtrl.dispose();
    _floatCtrl.dispose();
    _notesCtrl.dispose();
    super.dispose();
  }

  Future<void> _loadRecord() async {
    if (!_loading) setState(() => _loading = true);
    try {
      final summary = await DailyCashService.summary(widget.businessDate);
      final r = await DailyCashService.fetchByDate(widget.businessDate);
      if (!mounted) return;
      setState(() {
        _record = r;
        _summary = summary;
        if (r?.closingCashActual != null) {
          _actualCtrl.text = _fmt(r!.closingCashActual!);
        }
        // Draf lama otomatis dibuat dengan default lama saat membuka laporan.
        _floatCtrl.text = _fmt(
          r?.closingCashActual != null ? r!.floatCash : DailyCashRecord.defaultFloat,
        );
        _notesCtrl.text = r?.notes ?? '';
        _loading = false;
      });
    } catch (_) {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _finalize() async {
    final summary = _summary;
    if (_saving || summary == null || summary.isFinalized || _record?.isFinalized == true) return;
    if (_actualCtrl.text.isEmpty || !_actual.isFinite) {
      _showError('Kas fisik aktual harus diisi.');
      return;
    }
    if (_floatCtrl.text.isEmpty || !_floatCash.isFinite) {
      _showError('Isi kas kembalian untuk besok.');
      return;
    }

    final confirmed = await _showConfirmDialog();
    if (!confirmed || !mounted) return;

    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      await DailyCashService.finalize(
        summary: summary,
        closingCashActual: _actual,
        floatCash: _floatCash,
        notes: _notesCtrl.text.trim(),
      );
      if (!mounted) return;
      Navigator.pop(context);
      widget.onFinalized();
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Tutup kas berhasil difinalisasi'),
          behavior: SnackBarBehavior.floating,
        ),
      );
    } catch (_) {
      if (mounted) {
        _showError(
          'Finalisasi belum terkonfirmasi. Buka kembali laporan untuk memeriksa data terbaru.',
        );
      }
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  void _showError(String msg) {
    if (mounted) setState(() => _error = msg);
  }

  String _fmt(double v) => ThousandSeparatorFormatter.format(v.toStringAsFixed(0));

  Future<bool> _showConfirmDialog() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        scrollable: true,
        backgroundColor: AppColors.card,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        title: const Text(
          'Finalisasi Tutup Kas?',
          style: TextStyle(fontSize: 17, fontWeight: FontWeight.w600),
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Setelah finalisasi, kas dan pesanan ${formatBusinessDate(widget.businessDate)} dikunci.'
              '${_summary!.isToday ? ' Pesanan baru bisa dibuat mulai pukul 06.00 WIB besok.' : ''}',
              style: const TextStyle(fontSize: 14, color: AppColors.primaryLight),
            ),
            const SizedBox(height: 12),
            ReportInfoRow('Kas fisik aktual', reportIdr(_actual)),
            _VarianceRow(value: _variance),
            ReportInfoRow('Kas kembalian besok', reportIdr(_floatCash)),
            ReportInfoRow('Setoran bersih', reportIdr(_deposited), highlight: true),
          ],
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Batal')),
          TextButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Ya, Finalisasi', style: TextStyle(fontWeight: FontWeight.w600)),
          ),
        ],
      ),
    );
    return confirmed ?? false;
  }

  @override
  Widget build(BuildContext context) {
    final record = _record;
    final summary = _summary;
    final finalized = record?.isFinalized == true;
    return AppSheetFrame(
      title: finalized ? 'Hasil Tutup Kas' : 'Tutup Kas',
      subtitle: Text(
        formatBusinessDate(widget.businessDate),
        style: const TextStyle(fontSize: 13, color: AppColors.primaryLight),
      ),
      body: _loading
          ? const ReportSkeleton('Memuat data kas', sections: 1, fields: 2)
          : summary == null
          ? ReportLoadState('Gagal memuat data kas', onRetry: _loadRecord)
          : record != null && finalized
          ? _FinalizedView(record: record)
          : _buildForm(summary),
      errorText: _error,
      footer: summary == null
          ? null
          : finalized
          ? AppButton(
              label: 'Tutup',
              variant: AppButtonVariant.outline,
              size: AppButtonSize.md,
              onPressed: () => Navigator.pop(context),
            )
          : AppButton(
              label: 'Finalisasi Tutup Kas',
              prefixIcon: Icons.lock_rounded,
              isLoading: _saving,
              onPressed: summary.processing == 0 ? _finalize : null,
            ),
    );
  }

  Widget _buildForm(CashierDailySummary summary) {
    final formatters = [
      FilteringTextInputFormatter.digitsOnly,
      LengthLimitingTextInputFormatter(15),
      const ThousandSeparatorFormatter(),
    ];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        CashSummaryCard(title: 'Rekapitulasi Sistem', summary: summary),
        const SizedBox(height: 16),
        AppTextField(
          label: 'Kas Fisik Aktual *',
          readOnly: _saving,
          controller: _actualCtrl,
          prefixText: 'Rp ',
          keyboardType: TextInputType.number,
          textInputAction: TextInputAction.next,
          inputFormatters: formatters,
          onChanged: (_) => setState(() => _error = null),
        ),
        const SizedBox(height: 16),
        AppTextField(
          label: 'Kas Kembalian Besok',
          readOnly: _saving,
          controller: _floatCtrl,
          prefixText: 'Rp ',
          keyboardType: TextInputType.number,
          inputFormatters: formatters,
          onChanged: (_) => setState(() => _error = null),
        ),
        const SizedBox(height: 16),
        if (_actualCtrl.text.isNotEmpty)
          ReportSectionCard(
            child: Column(
              children: [
                _VarianceRow(value: _variance),
                if (_floatCtrl.text.isNotEmpty) ...[
                  const Divider(height: 20),
                  ReportInfoRow('Setoran bersih', reportIdr(_deposited), highlight: true),
                  if (_deposited < 0) Text('Tambahan dari owner: ${reportIdr(-_deposited)}'),
                ],
              ],
            ),
          ),
        const SizedBox(height: 16),
        AppTextField(
          label: 'Catatan (opsional)',
          readOnly: _saving,
          controller: _notesCtrl,
          maxLines: 2,
          textCapitalization: TextCapitalization.sentences,
        ),
      ],
    );
  }
}

class CashSummaryCard extends StatelessWidget {
  final String title;
  final String? subtitle;
  final CashierDailySummary summary;

  const CashSummaryCard({super.key, required this.title, this.subtitle, required this.summary});

  @override
  Widget build(BuildContext context) {
    return ReportSectionCard(
      icon: Icons.point_of_sale_outlined,
      title: title,
      subtitle: subtitle,
     child: Column(
  crossAxisAlignment: CrossAxisAlignment.start,
  children: [
  ReportInfoRow('Kas awal', reportIdr(summary.openingCash)),
  ReportInfoRow('Penjualan tunai', '+${reportIdr(summary.cash)}'),
  const Divider(height: 20),
  ReportInfoRow(
    'Kas seharusnya',
    reportIdr(summary.expectedCash),
    highlight: true,
  ),

  if (summary.isFinalized &&
      (summary.openingCash + summary.cash - summary.expectedCash).abs() > 0.005) ...[
    const SizedBox(height: 8),
    const Text(
      'Kas seharusnya mengikuti hasil finalisasi lama, yang bisa mencakup transaksi owner.',
      style: TextStyle(fontSize: 13),
    ),
  ],

  if (summary.previousUnclosed) ...[
    const SizedBox(height: 8),
    const Text(
      'Ada hari sebelumnya yang belum ditutup. Periksa kembali kas awal.',
      style: TextStyle(fontSize: 13),
      textAlign: TextAlign.left,
    ),
  ],

  if (summary.processing > 0) ...[
    const SizedBox(height: 8),
    Text(
      '${summary.processing} pesanan masih diproses. Selesaikan sebelum tutup kas.',
      style: const TextStyle(fontSize: 13),
    ),
  ],
],
),
    );
  }
}

class _VarianceRow extends StatelessWidget {
  final double value;
  const _VarianceRow({required this.value});

  @override
  Widget build(BuildContext context) => ReportInfoRow(
    'Selisih',
    reportIdr(value, signed: true),
    icon: value == 0 ? Icons.check_circle_outline_rounded : Icons.warning_amber_rounded,
    color: value == 0 ? AppColors.primary : AppColors.danger,
  );
}

class _FinalizedView extends StatelessWidget {
  final DailyCashRecord record;
  const _FinalizedView({required this.record});

  @override
  Widget build(BuildContext context) {
    return ReportSectionCard(
      title: 'Sudah Difinalisasi',
      icon: Icons.lock_outline_rounded,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          ReportInfoRow('Kas awal', reportIdr(record.openingCash)),
          ReportInfoRow('Kas akhir (sistem)', reportIdr(record.closingCashExpected ?? 0)),
          ReportInfoRow('Kas fisik aktual', reportIdr(record.closingCashActual ?? 0)),
          const Divider(height: 20),
          _VarianceRow(value: record.cashVariance ?? 0),
          ReportInfoRow('Kas kembalian besok', reportIdr(record.floatCash)),
          ReportInfoRow('Setoran bersih', reportIdr(record.cashDeposited ?? 0), highlight: true),
          if (record.notes?.isNotEmpty == true) ...[
            const Divider(height: 20),
            const Text('Catatan', style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600)),
            const SizedBox(height: 4),
            Text(record.notes!, style: const TextStyle(fontSize: 14)),
          ],
        ],
      ),
    );
  }
}
