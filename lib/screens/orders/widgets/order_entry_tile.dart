import 'package:flutter/material.dart';

import '../../../helpers/date_helper.dart';
import '../../../models/order.dart';
import '../../../services/order_service.dart';
import '../../../theme/app_theme.dart';
import '../../../theme/ui_extensions.dart';
import '../../../widgets/app_badge.dart';
import '../../../widgets/app_button.dart';
import '../../../widgets/app_sheet_frame.dart';
import '../../../widgets/product_item_card.dart' show formatIdr;
import '../../transactions/widgets/order_detail_sheet.dart';
import '../../transactions/widgets/transaction_entry_tile.dart';

class OrderEntryTile extends StatefulWidget {
  const OrderEntryTile({super.key, required this.order, required this.onChanged});

  final Order order;
  final Future<void> Function() onChanged;

  @override
  State<OrderEntryTile> createState() => _OrderEntryTileState();
}

class _OrderEntryTileState extends State<OrderEntryTile> {
  OrderStatus? _saving;

  Future<void> _confirm(OrderStatus next) async {
    if (_saving != null) return;
    final order = widget.order;
    final cancel = next == OrderStatus.cancelled;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        scrollable: true,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        backgroundColor: AppColors.card,
        title: Text(
          cancel ? 'Batalkan Pesanan?' : 'Selesaikan Pesanan?',
          style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w600),
        ),
        content: Text(
          '${order.orderNumber} • ${order.customerName ?? 'Tanpa Nama'}\n'
          '${formatIdr(order.total)}\n\nTindakan ini tidak bisa diubah.',
          style: const TextStyle(fontSize: 14, color: AppColors.primaryLight),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Kembali')),
          TextButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: Text(
              cancel ? 'Ya, Batalkan' : 'Ya, Selesai',
              style: TextStyle(color: cancel ? AppColors.dangerText : AppColors.successText),
            ),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted || widget.order.status.isFinal) return;
    setState(() => _saving = next);
    final refresh = widget.onChanged;
    try {
      await (cancel ? OrderService.cancel : OrderService.complete)(order.id);
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Perubahan belum terkonfirmasi. Periksa status pesanan terbaru.'),
            behavior: SnackBarBehavior.floating,
          ),
        );
      }
    } finally {
      await refresh();
      if (mounted) setState(() => _saving = null);
    }
  }

  @override
  Widget build(BuildContext context) {
    final order = widget.order;
    final processing = order.status == OrderStatus.processing;
    final count = order.items.fold<int>(0, (sum, item) => sum + item.quantity);
    return EntryCard(
      onTap: () => AppSheetFrame.show<void>(context, (_) => OrderDetailSheet(order: order)),
      cancelled: order.status == OrderStatus.cancelled,
      icon: Icons.receipt_long_outlined,
      iconColor: processing ? AppColors.warningText : AppColors.success,
      iconBg: processing ? AppColors.warningSoft : AppColors.successSoft,
      title: order.customerName?.isNotEmpty == true ? order.customerName! : 'Tanpa Nama',
      amount: formatIdr(order.total),
      reference: [
        order.orderNumber,
        if (order.tableNumber?.isNotEmpty == true) order.tableNumber!,
      ].join(' • '),
      subtitle: '${formatTimeWib(order.createdAt)} • $count item',
      methodIcon: order.paymentMethod.uiIcon,
      methodLabel: order.paymentMethod.uiLabel,
      badge: OrderStatusBadge(order.status),
      actions: processing
          ? LayoutBuilder(
              builder: (context, constraints) {
                final buttons = [
                  for (final next in [OrderStatus.cancelled, OrderStatus.completed])
                    AppButton(
                      label: next == OrderStatus.cancelled ? 'Batalkan' : 'Selesai',
                      size: AppButtonSize.md,
                      variant: next == OrderStatus.cancelled
                          ? AppButtonVariant.danger
                          : AppButtonVariant.success,
                      isLoading: _saving == next,
                      onPressed: _saving == null ? () => _confirm(next) : null,
                    ),
                ];
                if (constraints.maxWidth < MediaQuery.textScalerOf(context).scale(220)) {
                  return Column(spacing: 8, children: buttons);
                }
                return Row(
                  spacing: 10,
                  children: [for (final button in buttons) Expanded(child: button)],
                );
              },
            )
          : null,
    );
  }
}
