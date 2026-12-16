import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../helpers/date_helper.dart';
import '../../../helpers/thousand_separator_formatter.dart';
import '../../../models/daily_cash_record.dart';
import '../../../providers/session_provider.dart';
import '../../../services/daily_cash_service.dart';
import '../../../theme/app_theme.dart';
import '../../../widgets/app_button.dart';
import '../../../widgets/app_sheet_frame.dart';
import '../../../widgets/app_text_field.dart';
import 'report_section_card.dart';

/// Bottom sheet untuk tutup kas harian.
/// Menerima [closingCashExpected] yang sudah dihitung dari DailyReportData
/// sehingga sheet ini hanya fokus pada input aktual + finalisasi.
class TutupKasSheet extends StatefulWidget {
  final DateTime businessDate;
  final double closingCashExpected;
  final double openingCash;
  final double salesCash;
  final double incomeCash;
  final double expenseCash;
  final VoidCallback onFinalized;

  const TutupKasSheet({
    super.key,
    required this.businessDate,
    required this.closingCashExpected,
    required this.openingCash,
    required this.salesCash,
    required this.incomeCash,
    required this.expenseCash,
    required this.onFinalized,
  });

  @override
  State<TutupKasSheet> createState() => _TutupKasSheetState();
}

class _TutupKasSheetState extends State<TutupKasSheet> {
  final _actualCtrl = TextEditingController();
  final _floatCtrl = TextEditingController();
  final _notesCtrl = TextEditingController();

  DailyCashRecord? _record;
  bool _loading = true;
  bool _saving = false;
  String? _error;

  double get _actual => double.tryParse(_actualCtrl.text.replaceAll('.', '')) ?? 0;
  double get _floatCash => double.tryParse(_floatCtrl.text.replaceAll('.', '')) ?? 200000;
  double get _variance => _actual - widget.closingCashExpected;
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
      final r = await DailyCashService.getOrCreate(widget.businessDate);
      if (!mounted) return;
      setState(() {
        _record = r;
        // Pre-fill dari data tersimpan kalau ada
        if (r.closingCashActual != null) {
          _actualCtrl.text = _fmt(r.closingCashActual!);
        } else {
          // Default ke expected
          _actualCtrl.text = _fmt(widget.closingCashExpected);
        }
        _floatCtrl.text = _fmt(r.floatCash);
        _notesCtrl.text = r.notes ?? '';
        _loading = false;
      });
    } catch (_) {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _finalize() async {
    if (_record == null) return;
    if (_record!.isFinalized) {
      _showError('Data ini sudah difinalisasi sebelumnya.');
      return;
    }
    if (_actual <= 0) {
      _showError('Kas fisik aktual harus diisi.');
      return;
    }

    final userId = SessionScope.of(context).user?.id ?? 'unknown';

    final confirmed = await _showConfirmDialog();
    if (!confirmed || !mounted) return;

    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      await DailyCashService.finalize(
        id: _record!.id,
        finalizedBy: userId,
        closingCashActual: _actual,
        closingCashExpected: widget.closingCashExpected,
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
    } catch (e) {
      _showError('Gagal finalisasi: $e');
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
              'Data ${formatBusinessDate(widget.businessDate)} tidak dapat diubah lagi setelah finalisasi.',
              style: const TextStyle(fontSize: 14, color: AppColors.primaryLight),
            ),
            const SizedBox(height: 12),
            ReportInfoRow('Kas fisik aktual', reportIdr(_actual)),
            _VarianceRow(value: _variance),
            ReportInfoRow('Disetor ke owner', reportIdr(_deposited), highlight: true),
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
    final finalized = record?.isFinalized == true;
    return AppSheetFrame(
      title: finalized ? 'Hasil Tutup Kas' : 'Tutup Kas',
      subtitle: Text(
        formatBusinessDate(widget.businessDate),
        style: const TextStyle(fontSize: 13, color: AppColors.primaryLight),
      ),
      body: _loading
          ? const ReportLoadState('Memuat data kas…')
          : record == null
          ? ReportLoadState('Gagal memuat data kas', onRetry: _loadRecord)
          : finalized
          ? _FinalizedView(record: record)
          : _buildForm(),
      errorText: _error,
      footer: record == null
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
              onPressed: _finalize,
            ),
    );
  }

  Widget _buildForm() {
    final formatters = [FilteringTextInputFormatter.digitsOnly, const ThousandSeparatorFormatter()];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        CashSummaryCard(
          title: 'Rekapitulasi Sistem',
          openingCash: widget.openingCash,
          salesCash: widget.salesCash,
          incomeCash: widget.incomeCash,
          expenseCash: widget.expenseCash,
          closingCashExpected: widget.closingCashExpected,
        ),
        const SizedBox(height: 16),
        AppTextField(
          label: 'Kas Fisik Aktual *',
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
          controller: _floatCtrl,
          prefixText: 'Rp ',
          keyboardType: TextInputType.number,
          inputFormatters: formatters,
          onChanged: (_) => setState(() {}),
        ),
        const SizedBox(height: 16),
        ReportSectionCard(
          child: Column(
            children: [
              _VarianceRow(value: _variance),
              const Divider(height: 20),
              ReportInfoRow('Disetor ke owner', reportIdr(_deposited), highlight: true),
            ],
          ),
        ),
        const SizedBox(height: 16),
        AppTextField(
          label: 'Catatan (opsional)',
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
  final double openingCash;
  final double salesCash;
  final double incomeCash;
  final double expenseCash;
  final double closingCashExpected;

  const CashSummaryCard({
    super.key,
    required this.title,
    this.subtitle,
    required this.openingCash,
    required this.salesCash,
    required this.incomeCash,
    required this.expenseCash,
    required this.closingCashExpected,
  });

  @override
  Widget build(BuildContext context) {
    return ReportSectionCard(
      icon: Icons.point_of_sale_outlined,
      title: title,
      subtitle: subtitle,
      child: Column(
        children: [
          ReportInfoRow('Kas awal', reportIdr(openingCash)),
          ReportInfoRow('Penjualan tunai', '+${reportIdr(salesCash)}'),
          ReportInfoRow('Pemasukan lain tunai', '+${reportIdr(incomeCash)}'),
          ReportInfoRow('Pengeluaran tunai', '-${reportIdr(expenseCash)}'),
          const Divider(height: 20),
          ReportInfoRow('Kas akhir (sistem)', reportIdr(closingCashExpected), highlight: true),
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
          ReportInfoRow('Disetor ke owner', reportIdr(record.cashDeposited ?? 0), highlight: true),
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
