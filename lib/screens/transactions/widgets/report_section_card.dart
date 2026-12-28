import 'package:flutter/material.dart';

import '../../../theme/app_theme.dart';
import '../../../widgets/app_button.dart';
import '../../../widgets/app_skeleton.dart';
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

class ReportDetails extends StatelessWidget {
  final String title;
  final List<Widget> children;
  final IconData? icon;

  const ReportDetails(this.title, {super.key, this.icon, required this.children});

  @override
  Widget build(BuildContext context) => ExpansionTile(
    expansionAnimationStyle: MediaQuery.disableAnimationsOf(context)
        ? AnimationStyle.noAnimation
        : null,
    tilePadding: EdgeInsets.zero,
    shape: const Border(),
    collapsedShape: const Border(),
    minTileHeight: 48,
    expandedCrossAxisAlignment: CrossAxisAlignment.stretch,
    leading: icon == null ? null : Icon(icon, size: 20),
    title: Text(title, style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600)),
    children: children,
  );
}

class ProfitNotice extends StatelessWidget {
  final String note;
  const ProfitNotice(this.note, {super.key});

  @override
  Widget build(BuildContext context) => Container(
    margin: const EdgeInsets.only(top: 12),
    padding: const EdgeInsets.all(12),
    decoration: BoxDecoration(
      color: AppColors.warningSoft,
      borderRadius: BorderRadius.circular(12),
    ),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Icon(Icons.info_outline, size: 18, color: AppColors.warningText),
        const SizedBox(width: 8),
        Expanded(
          child: Text(note, style: const TextStyle(fontSize: 13, color: AppColors.warningText)),
        ),
      ],
    ),
  );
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

class ReportSkeleton extends StatelessWidget {
  const ReportSkeleton(this.label, {super.key, this.sections = 2, this.fields = 0, this.summary});

  final String label;
  final int sections;
  final int fields;
  final Widget? summary;

  @override
  Widget build(BuildContext context) => AppSkeleton(
    label: label,
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      spacing: 16,
      children: [
        for (var section = 0; section < sections; section++)
          ReportSectionCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              spacing: 16,
              children: [
                Row(
                  spacing: 8,
                  children: [
                    const SkeletonBlock(width: 20, height: 20),
                    Expanded(child: SkeletonLine(section == 0 ? 0.6 : 0.45, height: 16)),
                  ],
                ),
                if (section == 0 && sections > 1) ...[
                  summary ?? const SkeletonLine(0.56, height: 26),
                  const Divider(height: 1),
                ],
                for (final fraction in [0.62, 0.84, if (fields == 0) 0.68])
                  Row(
                    children: [
                      Expanded(child: SkeletonLine(fraction)),
                      const SkeletonBlock(width: 82, height: 13),
                    ],
                  ),
                const Divider(height: 1),
                const Row(
                  children: [
                    Expanded(child: SkeletonLine(0.65, height: 15)),
                    SkeletonBlock(width: 94, height: 16),
                  ],
                ),
              ],
            ),
          ),
        for (var i = 0; i < fields; i++) ...[
          const SkeletonLine(0.48),
          const SkeletonBlock(width: double.infinity, height: 52, radius: 14),
        ],
      ],
    ),
  );
}

class ReportLoadState extends StatelessWidget {
  final String message;
  final VoidCallback onRetry;

  const ReportLoadState(this.message, {super.key, required this.onRetry});

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const Icon(Icons.error_outline_rounded, size: 48, color: AppColors.border),
          const SizedBox(height: 12),
          Text(
            message,
            textAlign: TextAlign.center,
            style: const TextStyle(fontSize: 14, color: AppColors.primaryLight),
          ),
          const SizedBox(height: 12),
          AppButton(
            label: 'Coba Lagi',
            size: AppButtonSize.md,
            isFullWidth: false,
            onPressed: onRetry,
          ),
        ],
      ),
    );
  }
}
