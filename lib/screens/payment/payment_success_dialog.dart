import 'package:flutter/material.dart';

import '../../models/order.dart';
import '../../theme/app_theme.dart';
import '../../theme/ui_extensions.dart';
import '../../widgets/app_button.dart';
import '../../widgets/product_item_card.dart' show formatIdr;
import '../transactions/widgets/report_section_card.dart' show ReportInfoRow;

class PaymentSuccessDialog extends StatelessWidget {
  final Order order;

  const PaymentSuccessDialog({super.key, required this.order});

  @override
  Widget build(BuildContext context) {
    final cash = order.paymentMethod == PaymentMethodType.cash;
    return PopScope(
      canPop: false,
      child: Dialog(
        backgroundColor: AppColors.card,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        insetPadding: const EdgeInsets.all(20),
        constraints: const BoxConstraints(maxWidth: 400),
        child: Padding(
          padding: const EdgeInsets.all(20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Flexible(
                child: SingleChildScrollView(
                  child: Column(
                    children: [
                      _SuccessHeader(orderNumber: order.orderNumber),
                      const Divider(height: 32, color: AppColors.border),
                      if (order.customerName?.isNotEmpty == true)
                        ReportInfoRow('Pelanggan', order.customerName!),
                      ReportInfoRow(
                        'Metode pembayaran',
                        order.paymentMethod.uiLabel,
                        icon: order.paymentMethod.uiIcon,
                      ),
                      ReportInfoRow('Total pembayaran', formatIdr(order.total), highlight: true),
                      if (cash && order.cashTendered != null)
                        ReportInfoRow('Uang diterima', formatIdr(order.cashTendered!)),
                      if (cash && order.changeAmount != null) ...[
                        const SizedBox(height: 12),
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                          decoration: BoxDecoration(
                            color: AppColors.successSoft,
                            borderRadius: BorderRadius.circular(12),
                          ),
                          child: ReportInfoRow(
                            'Kembalian',
                            formatIdr(order.changeAmount!),
                            highlight: true,
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 20),
              AppButton(
                label: 'Selesai',
                size: AppButtonSize.md,
                onPressed: () => Navigator.of(context).pop(),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _SuccessHeader extends StatelessWidget {
  final String orderNumber;

  const _SuccessHeader({required this.orderNumber});

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Container(
          width: 44,
          height: 44,
          decoration: BoxDecoration(
            color: AppColors.successSoft,
            borderRadius: BorderRadius.circular(12),
          ),
          child: const Icon(Icons.check_circle_rounded, color: AppColors.success, size: 24),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                'Pembayaran Berhasil',
                style: TextStyle(fontSize: 17, fontWeight: FontWeight.w700),
              ),
              const SizedBox(height: 4),
              Text(
                orderNumber,
                style: const TextStyle(fontSize: 13, color: AppColors.primaryLight),
              ),
            ],
          ),
        ),
      ],
    );
  }
}
