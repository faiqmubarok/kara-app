import 'package:flutter/material.dart';

import '../../../theme/app_theme.dart';
import '../../../widgets/app_button.dart';

class PeriodBar extends StatelessWidget {
  final Widget filter;
  final String exportLabel;
  final bool exporting;
  final VoidCallback onExport;

  const PeriodBar({
    super.key,
    required this.filter,
    required this.exportLabel,
    required this.exporting,
    required this.onExport,
  });

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Expanded(child: filter),
        const SizedBox(width: 10),
        Tooltip(
          message: exportLabel,
          child: Semantics(
            button: true,
            enabled: !exporting,
            child: AppIconButton(
              icon: Icons.download_rounded,
              size: AppButtonSize.md,
              variant: AppButtonVariant.outline,
              onPressed: onExport,
              isLoading: exporting,
            ),
          ),
        ),
      ],
    );
  }
}

class TransactionDateField extends StatelessWidget {
  final Widget child;
  final VoidCallback? onTap;

  const TransactionDateField({super.key, required this.child, this.onTap});

  @override
  Widget build(BuildContext context) {
    final radius = BorderRadius.circular(14);
    return Material(
      color: AppColors.card,
      shape: RoundedRectangleBorder(
        borderRadius: radius,
        side: const BorderSide(color: AppColors.border),
      ),
      child: InkWell(
        borderRadius: radius,
        onTap: onTap,
        child: Container(
          constraints: const BoxConstraints(minHeight: 48),
          padding: const EdgeInsets.symmetric(horizontal: 14),
          child: Row(
            children: [
              const Icon(Icons.calendar_today_outlined, size: 18, color: AppColors.primaryLight),
              const SizedBox(width: 10),
              Expanded(child: child),
              if (onTap != null)
                const Icon(
                  Icons.keyboard_arrow_down_rounded,
                  size: 20,
                  color: AppColors.primaryLight,
                ),
            ],
          ),
        ),
      ),
    );
  }
}
