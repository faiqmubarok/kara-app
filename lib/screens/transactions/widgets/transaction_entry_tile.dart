import 'package:flutter/material.dart';

import '../../../helpers/date_helper.dart';
import '../../../models/order.dart';
import '../../../models/timeline_entry.dart';
import '../../../theme/app_theme.dart';
import '../../../theme/ui_extensions.dart';
import 'report_section_card.dart';

class TransactionEntryTile extends StatelessWidget {
  final TimelineEntry entry;
  final VoidCallback onTap;

  const TransactionEntryTile({super.key, required this.entry, required this.onTap});

  @override
  Widget build(BuildContext context) => switch (entry) {
    OrderEntry(:final order) => _EntryTile(
      onTap: onTap,
      cancelled: order.status == OrderStatus.cancelled,
      icon: Icons.receipt_long_outlined,
      iconColor: AppColors.success,
      iconBg: AppColors.successSoft,
      title: order.customerName?.isNotEmpty == true ? order.customerName! : 'Tanpa Nama',
      subtitle: '${formatTimeWib(order.createdAt)}  •  Pesanan',
      amount: reportIdr(order.total, signed: true),
      methodIcon: order.paymentMethod.uiIcon,
      methodLabel: order.paymentMethod.uiLabel,
    ),
    TransactionEntry(:final tx) => _EntryTile(
      onTap: onTap,
      cancelled: tx.isCancelled,
      icon: tx.type.icon,
      iconColor: tx.type.color,
      iconBg: tx.type.bgColor,
      title: tx.description,
      subtitle: '${formatTimeWib(tx.createdAt)}  •  ${tx.type.label}',
      amount: reportIdr(tx.signedAmount, signed: true),
      methodIcon: tx.paymentMethod.uiIcon,
      methodLabel: tx.paymentMethod.uiLabel,
    ),
  };
}

// =============================================================================
// ENTRY TILE — satu widget untuk order & transaksi (sebelumnya 2 duplikat)
// =============================================================================

class _EntryTile extends StatelessWidget {
  final VoidCallback onTap;
  final bool cancelled;
  final IconData icon;
  final Color iconColor;
  final Color iconBg;
  final String title;
  final String subtitle;
  final String amount;
  final IconData methodIcon;
  final String methodLabel;

  const _EntryTile({
    required this.onTap,
    required this.cancelled,
    required this.icon,
    required this.iconColor,
    required this.iconBg,
    required this.title,
    required this.subtitle,
    required this.amount,
    required this.methodIcon,
    required this.methodLabel,
  });

  @override
  Widget build(BuildContext context) {
    final strike = cancelled ? TextDecoration.lineThrough : null;

    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      decoration: BoxDecoration(
        color: AppColors.card,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: AppColors.border),
      ),
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(16),
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Row(
              children: [
                Container(
                  width: 44,
                  height: 44,
                  decoration: BoxDecoration(
                    color: cancelled ? AppColors.dangerSoft : iconBg,
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Icon(icon, size: 20, color: cancelled ? AppColors.danger : iconColor),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Wrap(
                        alignment: WrapAlignment.spaceBetween,
                        spacing: 8,
                        runSpacing: 4,
                        children: [
                          Text(
                            title,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: 15,
                              fontWeight: FontWeight.w600,
                              decoration: strike,
                              color: cancelled ? AppColors.primaryLight : AppColors.onBackground,
                            ),
                          ),
                          Text(
                            amount,
                            style: TextStyle(
                              fontSize: 15,
                              fontWeight: FontWeight.w700,
                              decoration: strike,
                              color: cancelled
                                  ? AppColors.primaryLight
                                  : iconColor == AppColors.success
                                  ? AppColors.onBackground
                                  : iconColor,
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 4),
                      Wrap(
                        alignment: WrapAlignment.spaceBetween,
                        spacing: 8,
                        runSpacing: 4,
                        children: [
                          Text(
                            subtitle,
                            style: const TextStyle(fontSize: 12, color: AppColors.primaryLight),
                          ),
                          Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(methodIcon, size: 14, color: AppColors.primaryLight),
                              const SizedBox(width: 4),
                              Flexible(
                                child: Text(
                                  methodLabel,
                                  style: const TextStyle(
                                    fontSize: 12,
                                    color: AppColors.primaryLight,
                                  ),
                                ),
                              ),
                            ],
                          ),
                          if (cancelled) const _CancelledBadge(),
                        ],
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _CancelledBadge extends StatelessWidget {
  const _CancelledBadge();

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: AppColors.dangerSoft,
        borderRadius: BorderRadius.circular(6),
      ),
      child: const Text(
        'Dibatalkan',
        style: TextStyle(fontSize: 11, color: AppColors.danger, fontWeight: FontWeight.w600),
      ),
    );
  }
}
