import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';

import '../../../helpers/date_helper.dart';
import '../../../helpers/thousand_separator_formatter.dart';
import '../../../models/transaction.dart';
import '../../../providers/session_provider.dart';
import '../../../services/receipt_service.dart';
import '../../../services/transaction_service.dart';
import '../../../theme/app_theme.dart';
import '../../../widgets/app_button.dart';
import '../../../widgets/app_sheet_frame.dart';
import '../../../widgets/app_text_field.dart';
import 'cash_category_field.dart';
import 'cash_forms.dart';
import 'receipt_actions.dart';
import 'report_section_card.dart';

class ExpenseReview extends StatefulWidget {
  final AppTransaction tx;
  final bool cashier;
  final VoidCallback onChanged;
  const ExpenseReview({
    super.key,
    required this.tx,
    required this.cashier,
    required this.onChanged,
  });
  @override
  State<ExpenseReview> createState() => _ExpenseReviewState();
}

class _ExpenseReviewState extends State<ExpenseReview> {
  late final tx = widget.tx;
  late var photo = ReceiptService.lookup(tx.id);
  late final reviews = TransactionService.reviews(tx.id);
  bool uploading = false;
  void refresh() {
    final next = ReceiptService.lookup(tx.id);
    setState(() {
      photo = next;
    });
  }

  Future<void> attach(ImageSource source) async {
    setState(() => uploading = true);
    try {
      final bytes = await ReceiptService.pick(source);
      if (bytes == null) return;
      await ReceiptService.upload(tx.id, bytes);
      if (mounted) refresh();
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(const SnackBar(content: Text('Gagal mengunggah nota. Coba lagi.')));
      }
    } finally {
      if (mounted) setState(() => uploading = false);
    }
  }

  Future<void> review() async {
    final saved = await AppSheetFrame.show<bool>(context, (_) => _ReviewForm(tx));
    if (saved == true && mounted) {
      Navigator.pop(context);
      widget.onChanged();
    }
  }

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      const Divider(height: 24),
      if (tx.isActive)
        ReportInfoRow(
          'Status',
          tx.reviewLabel,
          color: tx.reviewStatus == 'verified' ? AppColors.successText : AppColors.warningText,
        ),
      ReportInfoRow('Kategori', tx.category ?? 'Belum dipilih'),
      const SizedBox(height: 12),
      FutureBuilder(
        future: photo,
        builder: (context, snap) {
          if (snap.hasError) {
            return TextButton(onPressed: refresh, child: const Text('Muat ulang nota'));
          }
          if (snap.connectionState != ConnectionState.done || uploading) {
            return const LinearProgressIndicator();
          }
          final data = snap.data;
          if (data == null) {
            if (!tx.isActive ||
                tx.accountCode == null ||
                tx.createdBy != SessionScope.userOf(context)?.id) {
              return const ReportInfoRow(
                'Foto nota',
                'Tidak ada',
                icon: Icons.receipt_long_outlined,
              );
            }
            return Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'Tambah foto nota',
                  style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600),
                ),
                ReceiptActions(onPick: attach),
              ],
            );
          }
          if (data.url == null) return const Text('Foto nota kedaluwarsa dan dihapus otomatis.');
          return Column(
            children: [
              ReportInfoRow('Nota disimpan hingga', '${formatDateTimeWib(data.expires)} WIB'),
              const SizedBox(height: 8),
              InteractiveViewer(
                maxScale: 6,
                child: Image.network(
                  data.url!,
                  semanticLabel: 'Nota ${tx.description}',
                  height: 280,
                  errorBuilder: (_, _, _) =>
                      TextButton(onPressed: refresh, child: const Text('Muat ulang foto')),
                ),
              ),
            ],
          );
        },
      ),
      if (!widget.cashier) ...[
        if (tx.isActive) ...[
          const SizedBox(height: 12),
          AppButton(
            onPressed: review,
            size: AppButtonSize.md,
            variant: tx.reviewStatus == 'verified'
                ? AppButtonVariant.outline
                : AppButtonVariant.primary,
            prefixIcon: tx.reviewStatus == 'verified'
                ? Icons.edit_outlined
                : Icons.fact_check_outlined,
            label: tx.reviewStatus == 'verified' ? 'Edit pengeluaran' : 'Verifikasi belanja',
          ),
        ],
        FutureBuilder(
          future: reviews,
          builder: (_, snap) {
            if (snap.hasError) return const Text('Riwayat verifikasi gagal dimuat.');
            if (snap.data?.isNotEmpty != true) return const SizedBox.shrink();
            return ExpansionTile(
              tilePadding: EdgeInsets.zero,
              expandedCrossAxisAlignment: CrossAxisAlignment.start,
              shape: const Border(),
              title: Text(
                'Riwayat verifikasi (${snap.data!.length})',
                style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600),
              ),
              children: [
                for (final row in snap.data ?? [])
                  Padding(
                    padding: const EdgeInsets.only(top: 8),
                    child: Text(
                      '${row['actor']} · ${formatDateTimeWib(DateTime.parse(row['created_at']))}\n'
                      '${row['previous_data']['description']} (${reportIdr((row['previous_data']['amount'] as num).toDouble())}) → '
                      '${row['new_data']['description']} (${reportIdr((row['new_data']['amount'] as num).toDouble())})'
                      '${row['new_data']['category'] == null ? '' : ' · ${row['new_data']['category']}'}'
                      '${row['reason'] == null ? '' : ' · ${row['reason']}'}',
                      style: const TextStyle(fontSize: 13),
                    ),
                  ),
              ],
            );
          },
        ),
      ],
    ],
  );
}

class _ReviewForm extends StatefulWidget {
  final AppTransaction tx;
  const _ReviewForm(this.tx);
  @override
  State<_ReviewForm> createState() => _ReviewFormState();
}

class _ReviewFormState extends State<_ReviewForm> {
  late final description = TextEditingController(text: widget.tx.description);
  late CashCategory? category = widget.tx.classification;
  late final amount = TextEditingController(
    text: ThousandSeparatorFormatter.format(widget.tx.amount.toStringAsFixed(0)),
  );
  final reason = TextEditingController();
  bool correction = false;
  bool editing = false;
  bool get verified => widget.tx.reviewStatus == 'verified';
  bool get changed =>
      description.text.trim() != widget.tx.description || rupiah(amount) != widget.tx.amount;
  @override
  void dispose() {
    description.dispose();
    amount.dispose();
    reason.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => CashActionSheet(
    title: verified ? 'Edit pengeluaran' : 'Verifikasi belanja',
    submit: correction
        ? 'Tandai perlu koreksi'
        : verified
        ? 'Simpan perubahan'
        : 'Verifikasi',
    children: [
      if (editing) ...[
        CashField('Nominal', amount, onChanged: () => setState(() {})),
        AppTextField(
          label: 'Keterangan',
          controller: description,
          onChanged: (_) => setState(() {}),
        ),
      ] else
        ReportSectionCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              ReportInfoRow(widget.tx.description, reportIdr(widget.tx.amount), highlight: true),
              TextButton.icon(
                icon: const Icon(Icons.edit_outlined, size: 18),
                label: const Text('Edit nominal atau keterangan'),
                onPressed: () => setState(() => editing = true),
              ),
            ],
          ),
        ),
      CashCategoryField(
        type: TransactionType.expense,
        selected: category,
        onChanged: (v) => setState(() => category = v),
      ),
      if (!verified && !changed)
        const Text(
          'Saldo sudah dipotong saat belanja dicatat. Verifikasi tidak memotong saldo lagi.',
          style: TextStyle(fontSize: 13, color: AppColors.primaryLight),
        ),
      CheckboxListTile(
        contentPadding: EdgeInsets.zero,
        controlAffinity: ListTileControlAffinity.leading,
        value: correction,
        onChanged: (v) => setState(() => correction = v == true),
        title: const Text(
          'Masih perlu diperiksa',
          style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600),
        ),
        subtitle: const Text(
          'Simpan alasan untuk diperiksa nanti.',
          style: TextStyle(fontSize: 13),
        ),
      ),
      if (correction || changed)
        AppTextField(
          label: correction ? 'Alasan koreksi *' : 'Alasan perubahan *',
          controller: reason,
        ),
    ],
    action: () async {
      if (category == null) throw const FormatException('Pilih kategori pengeluaran.');
      if (description.text.trim().isEmpty || rupiah(amount) <= 0) {
        throw const FormatException('Periksa nominal dan keterangan.');
      }
      if ((changed || correction) && reason.text.trim().isEmpty) {
        throw const FormatException('Isi alasan perubahan.');
      }
      await TransactionService.review(
        widget.tx,
        correction ? 'needs_correction' : 'verified',
        reason: changed || correction ? reason.text : '',
        amount: rupiah(amount),
        description: description.text,
        category: category,
      );
    },
  );
}
