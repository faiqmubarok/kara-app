import 'package:flutter/material.dart';

import '../../../helpers/date_helper.dart';
import '../../../models/transaction.dart';
import '../../../services/transaction_service.dart';
import '../../../theme/app_theme.dart';
import '../../../theme/ui_extensions.dart';
import '../../../widgets/app_button.dart';
import '../../../widgets/app_sheet_frame.dart';
import '../../../widgets/app_text_field.dart';
import '../../../widgets/product_item_card.dart' show formatIdr;
import 'report_section_card.dart';

/// Bottom modal untuk melihat detail & membatalkan transaksi.
class TransactionDetailModal extends StatelessWidget {
  final AppTransaction tx;
  final VoidCallback onCancelled;

  const TransactionDetailModal({super.key, required this.tx, required this.onCancelled});

  @override
  Widget build(BuildContext context) {
    final type = tx.type;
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
            ReportInfoRow(
              'Metode pembayaran',
              tx.paymentMethod.uiLabel,
              icon: tx.paymentMethod.uiIcon,
            ),
            ReportInfoRow('Tanggal transaksi', formatBusinessDateShort(tx.transactionDate)),
            ReportInfoRow('Tanggal bisnis', formatBusinessDateShort(tx.businessDate)),
            ReportInfoRow('Dicatat pada', formatDateTimeWib(tx.createdAt)),
          ],
        ),
      ),
      footer: tx.isActive
          ? AppButton(
              label: 'Batalkan Transaksi',
              variant: AppButtonVariant.danger,
              size: AppButtonSize.md,
              onPressed: () => _confirmCancel(context),
            )
          : AppButton(
              label: 'Tutup',
              variant: AppButtonVariant.outline,
              size: AppButtonSize.md,
              onPressed: () => Navigator.pop(context),
            ),
    );
  }

  Future<void> _confirmCancel(BuildContext context) async {
    final reason = await showDialog<String>(
      context: context,
      builder: (_) => _CancelDialog(tx: tx),
    );
    if (reason == null) return;
    try {
      await TransactionService.cancel(
        tx.id,
        reason: reason.isEmpty ? 'Dibatalkan oleh admin' : reason,
      );
      if (context.mounted) Navigator.pop(context);
      onCancelled();
    } catch (e) {
      if (!context.mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Gagal membatalkan transaksi: $e'),
          behavior: SnackBarBehavior.floating,
        ),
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
            label: 'Alasan pembatalan (opsional)',
            controller: _reason,
            textCapitalization: TextCapitalization.sentences,
          ),
        ],
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context), child: const Text('Kembali')),
        TextButton(
          onPressed: () => Navigator.pop(context, _reason.text.trim()),
          child: const Text(
            'Ya, Batalkan',
            style: TextStyle(color: AppColors.danger, fontWeight: FontWeight.w600),
          ),
        ),
      ],
    );
  }
}
