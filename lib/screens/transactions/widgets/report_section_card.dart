import 'package:flutter/material.dart';

import '../../../theme/app_theme.dart';
import '../../../widgets/app_button.dart';
import '../../../widgets/product_item_card.dart' show formatIdr;

/// Tanda ditampilkan di luar nominal agar pemisah ribuan tetap tepat.
String reportIdr(double value, {bool signed = false}) {
  final sign = value < 0
      ? '-'
      : signed
      ? '+'
      : '';
  return '$sign${formatIdr(value.abs())}';
}

class ReportSectionCard extends StatelessWidget {
  final IconData? icon;
  final String? title;
  final String? subtitle;
  final Widget? trailing;
  final Widget child;

  const ReportSectionCard({
    super.key,
    this.icon,
    this.title,
    this.subtitle,
    this.trailing,
    required this.child,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: AppColors.card,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: AppColors.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (title != null) ...[
            Row(
              children: [
                if (icon != null) ...[
                  Icon(icon, size: 20, color: AppColors.primary),
                  const SizedBox(width: 8),
                ],
                Expanded(
                  child: Semantics(
                    header: true,
                    child: Text(
                      title!,
                      style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w700),
                    ),
                  ),
                ),
                ?trailing,
              ],
            ),
            if (subtitle != null) ...[
              const SizedBox(height: 4),
              Text(subtitle!, style: const TextStyle(fontSize: 12, color: AppColors.primaryLight)),
            ],
            const SizedBox(height: 12),
          ],
          DividerTheme(
            data: const DividerThemeData(color: AppColors.border),
            child: child,
          ),
        ],
      ),
    );
  }
}

/// Biarkan nominal turun satu baris bila label dan nilai tidak muat berdampingan.
class ReportInfoRow extends StatelessWidget {
  final String label;
  final String value;
  final bool highlight;
  final IconData? icon;
  final Color? color;

  const ReportInfoRow(
    this.label,
    this.value, {
    super.key,
    this.highlight = false,
    this.icon,
    this.color,
  });

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: SizedBox(
        width: double.infinity,
        child: Wrap(
          alignment: WrapAlignment.spaceBetween,
          crossAxisAlignment: WrapCrossAlignment.center,
          spacing: 8,
          runSpacing: 4,
          children: [
            Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (icon != null) ...[
                  Icon(icon, size: 16, color: color ?? AppColors.primaryLight),
                  const SizedBox(width: 8),
                ],
                Flexible(
                  child: Text(
                    label,
                    style: TextStyle(
                      fontSize: highlight ? 14 : 13,
                      fontWeight: highlight ? FontWeight.w600 : FontWeight.w400,
                      color: highlight ? AppColors.onBackground : AppColors.primaryLight,
                    ),
                  ),
                ),
              ],
            ),
            Text(
              value,
              style: TextStyle(
                fontSize: highlight ? 16 : 13,
                fontWeight: highlight ? FontWeight.w700 : FontWeight.w500,
                color: color ?? AppColors.onBackground,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class ReportListToggle extends StatelessWidget {
  final bool expanded;
  final String label;
  final VoidCallback onPressed;

  const ReportListToggle({
    super.key,
    required this.expanded,
    required this.label,
    required this.onPressed,
  });

  @override
  Widget build(BuildContext context) => Semantics(
    expanded: expanded,
    child: AppButton(
      label: expanded ? 'Sembunyikan' : 'Lihat semua ($label)',
      suffixIcon: expanded ? Icons.expand_less_rounded : Icons.expand_more_rounded,
      variant: AppButtonVariant.ghost,
      size: AppButtonSize.md,
      onPressed: onPressed,
    ),
  );
}

class ReportLoadState extends StatelessWidget {
  final String message;
  final VoidCallback? onRetry;

  const ReportLoadState(this.message, {super.key, this.onRetry});

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (onRetry == null)
            const SizedBox.square(dimension: 24, child: CircularProgressIndicator(strokeWidth: 2))
          else
            const Icon(Icons.error_outline_rounded, size: 48, color: AppColors.border),
          const SizedBox(height: 12),
          Text(
            message,
            textAlign: TextAlign.center,
            style: const TextStyle(fontSize: 14, color: AppColors.primaryLight),
          ),
          if (onRetry != null) ...[
            const SizedBox(height: 12),
            AppButton(
              label: 'Coba Lagi',
              size: AppButtonSize.md,
              isFullWidth: false,
              onPressed: onRetry,
            ),
          ],
        ],
      ),
    );
  }
}
