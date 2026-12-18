import 'package:flutter/material.dart';

import '../models/order.dart';
import '../theme/app_theme.dart';

enum BadgeTone { positive, attention, negative }

class AppBadge extends StatelessWidget {
  const AppBadge(this.label, this.tone, {super.key});

  final String label;
  final BadgeTone tone;

  @override
  Widget build(BuildContext context) {
    final (text, fill) = switch (tone) {
      BadgeTone.positive => (AppColors.successText, AppColors.successSoft),
      BadgeTone.attention => (AppColors.warningText, AppColors.warningSoft),
      BadgeTone.negative => (AppColors.dangerText, AppColors.dangerSoft),
    };
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(color: fill, borderRadius: BorderRadius.circular(6)),
      child: Text(
        label,
        style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: text),
      ),
    );
  }
}

class OrderStatusBadge extends StatelessWidget {
  const OrderStatusBadge(this.status, {super.key});
  final OrderStatus status;

  @override
  Widget build(BuildContext context) => AppBadge(status.label, switch (status) {
    OrderStatus.processing => BadgeTone.attention,
    OrderStatus.completed => BadgeTone.positive,
    OrderStatus.cancelled => BadgeTone.negative,
  });
}
