import 'package:flutter/material.dart';

import '../../../helpers/date_helper.dart';
import '../../../models/cash.dart';
import '../../../models/cash_movement.dart';
import '../../../models/cash_statement.dart';
import '../../../models/transaction.dart';
import '../../../theme/app_theme.dart';
import 'report_section_card.dart';
import 'transaction_entry_tile.dart';

class CashDayCard extends StatelessWidget {
  final CashDay day;
  final CashAccount? filter;
  final ValueChanged<AppTransaction> onTransaction;

  const CashDayCard({
    super.key,
    required this.day,
    required this.filter,
    required this.onTransaction,
  });

  @override
  Widget build(BuildContext context) => ReportSectionCard(
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        ReportInfoRow('Saldo awal hari', reportIdr(day.opening)),
        const Divider(height: 20),
        for (final method in PaymentMethodTx.values)
          if (day.sales[method] case final sale?)
            _StatementRow(
              title: 'Penjualan ${method == PaymentMethodTx.qris ? 'QRIS' : method.label}',
              subtitle: '${sale.count} pesanan',
              amount: sale.total,
            ),
        for (final movement in day.details) _movement(movement),
        const Divider(height: 20),
        ReportInfoRow('Saldo akhir hari', reportIdr(day.closing), highlight: true),
      ],
    ),
  );

  Widget _movement(CashMovement movement) {
    final tx = movement.transaction;
    final destination = movement.destination;
    final neutral = destination != null && filter == null;
    final details = [
      if (destination != null)
        '${movement.account.label} → ${destination.label}'
      else if (filter == null)
        movement.account.label,
      '${formatTimeWib(movement.createdAt)} WIB',
      if (tx?.type == TransactionType.ownerWithdrawal) tx!.creator,
    ];
    return _StatementRow(
      title: movement.description,
      subtitle: details.join(' · '),
      amount: neutral ? movement.amount.abs() : movement.effect(filter),
      neutral: neutral,
      attention: tx == null ? null : TransactionAttention(tx),
      onTap: tx == null ? null : () => onTransaction(tx),
    );
  }
}

class _StatementRow extends StatelessWidget {
  final String title, subtitle;
  final double amount;
  final bool neutral;
  final VoidCallback? onTap;
  final Widget? attention;

  const _StatementRow({
    required this.title,
    required this.subtitle,
    required this.amount,
    this.neutral = false,
    this.onTap,
    this.attention,
  });

  @override
  Widget build(BuildContext context) {
    final color = neutral || amount == 0
        ? AppColors.primary
        : amount < 0
        ? AppColors.dangerText
        : AppColors.successText;
    final content = Padding(
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Wrap(
            alignment: WrapAlignment.spaceBetween,
            spacing: 8,
            runSpacing: 4,
            children: [
              Text(title, style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600)),
              Text(
                reportIdr(amount, signed: !neutral && amount > 0),
                style: TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w700,
                  fontFeatures: const [FontFeature.tabularFigures()],
                  color: color,
                ),
              ),
            ],
          ),
          const SizedBox(height: 4),
          Row(
            children: [
              Expanded(
                child: Text(
                  subtitle,
                  style: const TextStyle(fontSize: 12, color: AppColors.primaryLight),
                ),
              ),
              if (onTap != null)
                const Icon(Icons.chevron_right_rounded, size: 18, color: AppColors.primaryLight),
            ],
          ),
          ?attention,
        ],
      ),
    );
    if (onTap == null) return content;
    return Material(
      color: Colors.transparent,
      child: InkWell(onTap: onTap, borderRadius: BorderRadius.circular(8), child: content),
    );
  }
}
