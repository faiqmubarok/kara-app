import 'package:flutter/material.dart';

import '../../../helpers/date_helper.dart';
import '../../../models/order.dart';
import '../../../services/order_service.dart';
import '../../../theme/app_theme.dart';
import '../../../theme/ui_extensions.dart';
import '../../../widgets/app_button.dart';
import '../../../widgets/app_sheet_frame.dart';
import '../../../widgets/product_item_card.dart' show formatIdr;
import 'report_section_card.dart';

class OrderDetailSheet extends StatelessWidget {
  final Order order;
  final VoidCallback onRefresh;

  const OrderDetailSheet({super.key, required this.order, required this.onRefresh});

  @override
  Widget build(BuildContext context) {
    return AppSheetFrame(
      title: order.orderNumber,
      subtitle: Container(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
        decoration: BoxDecoration(
          color: order.status.bgColor,
          borderRadius: BorderRadius.circular(6),
        ),
        child: Text(
          order.status.label,
          style: TextStyle(color: order.status.color, fontSize: 11, fontWeight: FontWeight.w600),
        ),
      ),
      body: ReportSectionCard(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              order.customerName?.isNotEmpty == true ? order.customerName! : 'Tanpa Nama',
              style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w600),
            ),
            if (order.tableNumber != null) ...[
              const SizedBox(height: 2),
              Text(
                order.tableNumber!,
                style: const TextStyle(fontSize: 13, color: AppColors.subtle),
              ),
            ],
            const Divider(height: 24),
            for (final item in order.items) ...[
              ReportInfoRow('${item.quantity}×  ${item.productName}', formatIdr(item.subtotal)),
              for (final extra in [item.variantSummary, item.addonSummary])
                if (extra != null)
                  Text(extra, style: const TextStyle(fontSize: 12, color: AppColors.primaryLight)),
            ],
            const Divider(height: 24),
            if (order.discountAmount > 0) ...[
              ReportInfoRow('Subtotal', formatIdr(order.subtotal)),
              ReportInfoRow(
                'Diskon${order.promoName != null ? ' (${order.promoName})' : ''}',
                '-${formatIdr(order.discountAmount)}',
              ),
            ],
            ReportInfoRow('Total', formatIdr(order.total), highlight: true),
            const SizedBox(height: 8),
            ReportInfoRow(
              'Metode pembayaran',
              order.paymentMethod.uiLabel,
              icon: order.paymentMethod.uiIcon,
            ),
            if (order.paymentMethod == PaymentMethodType.cash && order.cashTendered != null) ...[
              ReportInfoRow('Dibayar', formatIdr(order.cashTendered!)),
              ReportInfoRow('Kembalian', formatIdr(order.changeAmount ?? 0)),
            ],
            const Divider(height: 24),
            ReportInfoRow('Dibuat', formatDateTimeWib(order.createdAt)),
            if (order.cashierName != null) ReportInfoRow('Kasir', order.cashierName!),
            if (order.completedAt != null)
              ReportInfoRow('Selesai', formatDateTimeWib(order.completedAt!)),
            if (order.cancelledAt != null)
              ReportInfoRow('Dibatalkan', formatDateTimeWib(order.cancelledAt!)),
          ],
        ),
      ),
      footer: order.status != OrderStatus.processing
          ? null
          : Row(
              children: [
                Expanded(
                  child: AppButton(
                    label: 'Batalkan',
                    variant: AppButtonVariant.danger,
                    size: AppButtonSize.md,
                    onPressed: () async {
                      await _update(context, OrderService.cancel);
                    },
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: AppButton(
                    label: 'Tandai Selesai',
                    variant: AppButtonVariant.success,
                    size: AppButtonSize.md,
                    onPressed: () async {
                      await _update(context, OrderService.complete);
                    },
                  ),
                ),
              ],
            ),
    );
  }

  Future<void> _update(BuildContext context, Future<Order> Function(String) action) async {
    try {
      await action(order.id);
      if (context.mounted) Navigator.pop(context);
      onRefresh();
    } catch (e) {
      if (!context.mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Gagal memperbarui pesanan: $e'),
          behavior: SnackBarBehavior.floating,
        ),
      );
    }
  }
}
