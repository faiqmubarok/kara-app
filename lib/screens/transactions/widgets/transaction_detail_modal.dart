import 'package:flutter/material.dart';

import '../../../helpers/date_helper.dart';
import '../../../models/transaction.dart';
import '../../../models/cash.dart';
import '../../../services/cash_service.dart';
import '../../../services/transaction_service.dart';
import '../../../theme/app_theme.dart';
import '../../../theme/ui_extensions.dart';
import '../../../widgets/app_button.dart';
import '../../../widgets/app_sheet_frame.dart';
import '../../../widgets/app_text_field.dart';
import '../../../widgets/product_item_card.dart' show formatIdr;
import 'cash_category_field.dart';
import 'cash_forms.dart';
import 'expense_review.dart';
import 'report_section_card.dart';

/// Bottom modal untuk melihat detail & membatalkan transaksi.
class TransactionDetailModal extends StatelessWidget {
  final AppTransaction tx;
  final VoidCallback onCancelled;

  final bool cashier;
  const TransactionDetailModal({
    super.key,
    required this.tx,
    required this.onCancelled,
    this.cashier = false,
  });

  @override
  Widget build(BuildContext context) {
    final type = tx.type;
    final account = CashAccount.forTransaction(tx);
    return AppSheetFrame(
      title: type.label,
      leading: Container(
        width: 44,
        height: 44,
        decoration: BoxDecoration(color: type.bgColor, borderRadius: BorderRadius.circular(12)),
        child: Icon(type.icon, size: 22, color: type.color),
      ),
      body: ReportSectionCard(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              reportIdr(tx.signedAmount, signed: true),
              style: TextStyle(
                fontSize: 24,
                fontWeight: FontWeight.w700,
                color: tx.isCancelled ? AppColors.primaryLight : type.color,
                decoration: tx.isCancelled ? TextDecoration.lineThrough : null,
              ),
            ),
            const SizedBox(height: 6),
            Text(tx.description, style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w600)),
            if (tx.isCancelled) ...[
              const SizedBox(height: 12),
              Container(
                decoration: BoxDecoration(
                  color: AppColors.dangerSoft,
                  borderRadius: BorderRadius.circular(12),
                ),
                padding: const EdgeInsets.all(12),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Icon(Icons.cancel_outlined, size: 18, color: AppColors.danger),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        'Dibatalkan: ${tx.cancelledReason ?? '-'}',
                        style: const TextStyle(fontSize: 13, color: AppColors.primaryLight),
                      ),
                    ),
                  ],
                ),
              ),
            ],
            const Divider(height: 24),
            ReportInfoRow('Kantong', switch (account) {
              CashAccount.bank => tx.paymentMethod.uiLabel,
              CashAccount.gopay => '${account.label} (QRIS)',
              _ => account.label,
            }, icon: tx.paymentMethod.uiIcon),
            if (!DateUtils.isSameDay(tx.transactionDate, tx.businessDate))
              ReportInfoRow('Tanggal transaksi', formatBusinessDateShort(tx.transactionDate)),
            ReportInfoRow('Tanggal bisnis', formatBusinessDateShort(tx.businessDate)),
            ReportInfoRow('Dicatat oleh ${tx.creator}', '${formatDateTimeWib(tx.createdAt)} WIB'),
            if (tx.type == TransactionType.expense && tx.feeFor == null)
              ExpenseReview(tx: tx, cashier: cashier, onChanged: onCancelled),
            if (tx.feeFor != null) ReportInfoRow('Kategori', CashCategory.fee.label),
            if (tx.type == TransactionType.income) ...[
              ReportInfoRow('Kategori', tx.category ?? 'Belum dipilih'),
              if (tx.isActive && !cashier)
                TextButton.icon(
                  onPressed: () => _classify(context),
                  icon: const Icon(Icons.edit_outlined),
                  label: Text(tx.category == null ? 'Pilih kategori' : 'Ubah kategori'),
                ),
            ],
          ],
        ),
      ),
      footer: tx.isActive && !cashier && tx.feeFor == null
          ? TextButton(
              style: TextButton.styleFrom(
                foregroundColor: AppColors.dangerText,
                minimumSize: const Size.fromHeight(48),
              ),
              onPressed: () => _confirmCancel(context),
              child: const Text('Batalkan Transaksi'),
            )
          : AppButton(
              label: 'Tutup',
              variant: AppButtonVariant.outline,
              size: AppButtonSize.md,
              onPressed: () => Navigator.pop(context),
            ),
    );
  }

  Future<void> _classify(BuildContext context) async {
    var category = tx.classification;
    final saved = await AppSheetFrame.show<bool>(
      context,
      (_) => StatefulBuilder(
        builder: (_, setState) => CashActionSheet(
          title: 'Kategori pemasukan',
          submit: 'Simpan',
          children: [
            ReportInfoRow(tx.description, reportIdr(tx.amount)),
            CashCategoryField(
              type: tx.type,
              selected: category,
              onChanged: (v) => setState(() => category = v),
            ),
          ],
          action: () async {
            if (category == null) throw const FormatException('Pilih kategori pemasukan.');
            await TransactionService.review(tx, 'classified', reason: '', category: category);
          },
        ),
      ),
    );
    if (saved == true && context.mounted) {
      Navigator.pop(context);
      onCancelled();
    }
  }

  Future<void> _confirmCancel(BuildContext context) async {
    final reason = await showDialog<String>(
      context: context,
      builder: (_) => _CancelDialog(tx: tx),
    );
    if (reason == null) return;
    try {
      await TransactionService.review(tx, 'cancelled', reason: reason);
      if (context.mounted) Navigator.pop(context);
      onCancelled();
    } catch (e) {
      if (!context.mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(CashService.message(e)), behavior: SnackBarBehavior.floating),
      );
    }
  }
}

class _CancelDialog extends StatefulWidget {
  final AppTransaction tx;
  const _CancelDialog({required this.tx});

  @override
  State<_CancelDialog> createState() => _CancelDialogState();
}

class _CancelDialogState extends State<_CancelDialog> {
  final _reason = TextEditingController();

  @override
  void dispose() {
    _reason.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      scrollable: true,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
      backgroundColor: AppColors.card,
      title: const Text(
        'Batalkan Transaksi?',
        style: TextStyle(fontSize: 17, fontWeight: FontWeight.w600),
      ),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            '${widget.tx.description} — ${formatIdr(widget.tx.amount)}',
            style: const TextStyle(fontSize: 14, color: AppColors.primaryLight),
          ),
          const SizedBox(height: 16),
          AppTextField(
            label: 'Alasan pembatalan *',
            controller: _reason,
            onChanged: (_) => setState(() {}),
            textCapitalization: TextCapitalization.sentences,
          ),
        ],
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context), child: const Text('Kembali')),
        TextButton(
          onPressed: _reason.text.trim().isEmpty
              ? null
              : () => Navigator.pop(context, _reason.text.trim()),
          child: const Text(
            'Ya, Batalkan',
            style: TextStyle(color: AppColors.danger, fontWeight: FontWeight.w600),
          ),
        ),
      ],
    );
  }
}
