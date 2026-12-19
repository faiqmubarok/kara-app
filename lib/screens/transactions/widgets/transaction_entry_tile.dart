import 'package:flutter/material.dart';

import '../../../helpers/date_helper.dart';
import '../../../models/order.dart';
import '../../../models/timeline_entry.dart';
import '../../../theme/app_theme.dart';
import '../../../theme/ui_extensions.dart';
import '../../../widgets/app_badge.dart';
import '../../../widgets/app_skeleton.dart';
import 'report_section_card.dart';

class TransactionEntryTile extends StatelessWidget {
  final TimelineEntry entry;
  final VoidCallback onTap;

  const TransactionEntryTile({super.key, required this.entry, required this.onTap});

  @override
  Widget build(BuildContext context) => switch (entry) {
    OrderEntry(:final order) => EntryCard(
      onTap: onTap,
      cancelled: order.status == OrderStatus.cancelled,
      icon: Icons.receipt_long_outlined,
      iconColor: AppColors.success,
      iconBg: AppColors.successSoft,
      title: order.customerName?.isNotEmpty == true ? order.customerName! : 'Tanpa Nama',
      subtitle: '${formatTimeWib(order.createdAt)}  •  Pesanan',
      amount: reportIdr(order.total, signed: order.status == OrderStatus.completed),
      badge: order.status == OrderStatus.processing ? OrderStatusBadge(order.status) : null,
      methodIcon: order.paymentMethod.uiIcon,
      methodLabel: order.paymentMethod.uiLabel,
    ),
    TransactionEntry(:final tx) => EntryCard(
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

class EntryListSkeleton extends StatelessWidget {
  const EntryListSkeleton({super.key, this.orders = false});

  final bool orders;

  @override
  Widget build(BuildContext context) => AppSkeleton(
    label: orders ? 'Memuat pesanan' : 'Memuat transaksi',
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (!orders)
          const Padding(
            padding: EdgeInsets.symmetric(vertical: 12),
            child: Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    spacing: 7,
                    children: [SkeletonLine(0.72, height: 15), SkeletonLine(0.42)],
                  ),
                ),
                SkeletonBlock(width: 88, height: 28, radius: 14),
              ],
            ),
          ),
        for (var i = 0; i < 6; i++)
          SkeletonTile(
            leadingSize: 44,
            trailing: Column(
              crossAxisAlignment: CrossAxisAlignment.end,
              spacing: 9,
              children: [
                const SkeletonBlock(width: 72, height: 15),
                SkeletonBlock(width: 54, height: orders ? 20 : 12),
              ],
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              spacing: 8,
              children: [
                SkeletonLine(i.isEven ? 0.8 : 0.6, height: 15),
                if (orders) const SkeletonLine(0.9),
                const SkeletonLine(0.65, height: 11),
              ],
            ),
          ),
      ],
    ),
  );
}

class EntryCard extends StatelessWidget {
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
  final String? reference;
  final Widget? badge;
  final Widget? actions;

  const EntryCard({
    super.key,
    this.reference,
    this.badge,
    this.actions,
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
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            InkWell(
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
                                  color: cancelled
                                      ? AppColors.primaryLight
                                      : AppColors.onBackground,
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
                          if (reference != null) ...[
                            const SizedBox(height: 4),
                            Text(
                              reference!,
                              style: const TextStyle(fontSize: 12, color: AppColors.primaryLight),
                            ),
                          ],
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
                              if (badge != null)
                                badge!
                              else if (cancelled)
                                const OrderStatusBadge(OrderStatus.cancelled),
                            ],
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
            if (actions != null)
              Padding(
                padding: const EdgeInsets.fromLTRB(14, 0, 14, 14),
                child: Column(
                  children: [
                    const Divider(height: 1, color: AppColors.border),
                    const SizedBox(height: 12),
                    actions!,
                  ],
                ),
              ),
          ],
        ),
      ),
    );
  }
}
