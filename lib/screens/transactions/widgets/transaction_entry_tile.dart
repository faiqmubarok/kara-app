import 'package:flutter/material.dart';

import '../../../helpers/date_helper.dart';
import '../../../models/cash.dart';
import '../../../models/order.dart';
import '../../../models/timeline_entry.dart';
import '../../../models/transaction.dart';
import '../../../theme/app_theme.dart';
import '../../../theme/ui_extensions.dart';
import '../../../widgets/app_badge.dart';
import '../../../widgets/app_skeleton.dart';
import 'report_section_card.dart';

class TransactionDaySection extends StatelessWidget {
  final DateTime date;
  final int? count;
  final int pending;
  final Widget? summary;
  final bool expanded;
  final VoidCallback onToggle;
  final VoidCallback? onReportTap;
  final Iterable<Widget> children;

  const TransactionDaySection({
    super.key,
    required this.date,
    this.count,
    this.pending = 0,
    this.summary,
    required this.expanded,
    required this.onToggle,
    this.onReportTap,
    required this.children,
  }) : assert((count == null) != (summary == null));

  @override
  Widget build(BuildContext context) {
    final soft = AppColors.border.withValues(alpha: 0.35);
    return Column(
      children: [
        Semantics(
          expanded: expanded,
          button: true,
          child: InkWell(
            onTap: onToggle,
            borderRadius: BorderRadius.circular(12),
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 12),
              child: Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          formatBusinessDate(date),
                          style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w700),
                        ),
                        const SizedBox(height: 4),
                        summary ??
                            Wrap(
                              spacing: 8,
                              runSpacing: 4,
                              crossAxisAlignment: WrapCrossAlignment.center,
                              children: [
                                Text(
                                  '$count transaksi',
                                  style: const TextStyle(
                                    fontSize: 12,
                                    color: AppColors.primaryLight,
                                  ),
                                ),
                                if (pending > 0)
                                  Container(
                                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                                    decoration: BoxDecoration(
                                      color: soft,
                                      borderRadius: BorderRadius.circular(20),
                                    ),
                                    child: Text(
                                      '$pending diproses',
                                      style: const TextStyle(
                                        fontSize: 12,
                                        fontWeight: FontWeight.w600,
                                        color: AppColors.primaryLight,
                                      ),
                                    ),
                                  ),
                              ],
                            ),
                      ],
                    ),
                  ),
                  if (onReportTap != null)
                    TextButton.icon(
                      onPressed: onReportTap,
                      icon: const Icon(Icons.bar_chart_rounded, size: 16),
                      label: const Text('Laporan'),
                      style: TextButton.styleFrom(
                        backgroundColor: soft,
                        foregroundColor: AppColors.primaryLight,
                        padding: const EdgeInsets.symmetric(horizontal: 10),
                        minimumSize: const Size(48, 32),
                        textStyle: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600),
                      ),
                    ),
                  const SizedBox(width: 4),
                  AnimatedRotation(
                    turns: expanded ? 0.5 : 0,
                    duration: MediaQuery.disableAnimationsOf(context)
                        ? Duration.zero
                        : const Duration(milliseconds: 200),
                    child: const Icon(
                      Icons.expand_more_rounded,
                      size: 22,
                      color: AppColors.primaryLight,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
        if (expanded) ...[
          const SizedBox(height: 2),
          ...children,
        ] else
          Divider(height: 1, thickness: 0.5, color: AppColors.border.withValues(alpha: 0.6)),
      ],
    );
  }
}

class TransactionAttention extends StatelessWidget {
  final AppTransaction tx;
  const TransactionAttention(this.tx, {super.key});

  @override
  Widget build(BuildContext context) {
    if (tx.isCancelled || tx.type == TransactionType.ownerWithdrawal || tx.feeFor != null) {
      return const SizedBox.shrink();
    }
    final labels = [
      if (tx.type == TransactionType.expense && tx.reviewStatus != 'verified') tx.reviewLabel,
      if (tx.classification == null) 'Belum berkategori',
    ];
    if (labels.isEmpty) return const SizedBox.shrink();
    return Text(
      labels.join(' • '),
      style: const TextStyle(
        fontSize: 12,
        fontWeight: FontWeight.w600,
        color: AppColors.warningText,
      ),
    );
  }
}

class TransactionEntryTile extends StatelessWidget {
  final TimelineEntry entry;
  final VoidCallback onTap;

  const TransactionEntryTile({super.key, required this.entry, required this.onTap});

  @override
  Widget build(BuildContext context) => switch (entry) {
    TransferEntry(:final transfer) => EntryCard(
      compact: true,
      onTap: onTap,
      cancelled: false,
      icon: Icons.swap_horiz,
      iconColor: AppColors.primary,
      iconBg: AppColors.background,
      title: transfer.label,
      subtitle: formatTimeWib(transfer.createdAt),
      amount: reportIdr(transfer.amount),
      methodIcon: Icons.swap_horiz,
      methodLabel: entry.paymentMethodLabel,
    ),
    OrderEntry(:final order) => EntryCard(
      compact: true,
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
      compact: true,
      onTap: onTap,
      cancelled: tx.isCancelled,
      icon: tx.type.icon,
      iconColor: tx.type.color,
      iconBg: tx.type.bgColor,
      title: tx.description,
      subtitle: '${formatTimeWib(tx.createdAt)} • ${tx.type.label}',
      amount: reportIdr(tx.signedAmount, signed: true),
      methodIcon: tx.paymentMethod.uiIcon,
      methodLabel: tx.paymentMethod == PaymentMethodTx.bank
          ? tx.paymentMethod.uiLabel
          : CashAccount.forTransaction(tx).label,
      badge: tx.isCancelled ? null : TransactionAttention(tx),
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
  final bool compact;
  final VoidCallback? onTap;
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
    this.compact = false,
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
      margin: EdgeInsets.only(bottom: compact ? 6 : 10),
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
                padding: compact
                    ? const EdgeInsets.symmetric(horizontal: 12, vertical: 10)
                    : const EdgeInsets.all(14),
                child: Row(
                  children: [
                    Container(
                      width: compact ? 36 : 44,
                      height: compact ? 36 : 44,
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
                              if (badge != null && !compact)
                                badge!
                              else if (cancelled)
                                const OrderStatusBadge(OrderStatus.cancelled),
                            ],
                          ),
                          if (compact && badge != null)
                            Align(alignment: Alignment.centerLeft, child: badge!),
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
