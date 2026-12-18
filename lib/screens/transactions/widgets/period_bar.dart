import 'package:flutter/material.dart';

import '../../../helpers/date_helper.dart';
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

class MonthDropdown extends StatelessWidget {
  final int year;
  final int month;
  final List<(int, int)> months;
  final void Function(int year, int month) onChanged;

  const MonthDropdown({
    super.key,
    required this.year,
    required this.month,
    required this.months,
    required this.onChanged,
  });

  @override
  Widget build(BuildContext context) {
    final effectiveMonths = {...months, (year, month)};
    return TransactionDateField(
      child: DropdownButtonHideUnderline(
        child: DropdownButton<(int, int)>(
          borderRadius: BorderRadius.circular(14),
          dropdownColor: AppColors.card,
          itemHeight: null,
          value: (year, month),
          icon: const Icon(
            Icons.keyboard_arrow_down_rounded,
            size: 20,
            color: AppColors.primaryLight,
          ),
          style: Theme.of(context).textTheme.bodyMedium
              ?.copyWith(fontSize: 14, fontWeight: FontWeight.w500, color: AppColors.onBackground),
          isExpanded: true,
          items: [
            for (final m in effectiveMonths)
              DropdownMenuItem(
                value: m,
                child: ConstrainedBox(
                  constraints: const BoxConstraints(minHeight: 48),
                  child: Align(
                    alignment: Alignment.centerLeft,
                    child: Text(monthLabel(m.$1, m.$2)),
                  ),
                ),
              ),
          ],
          onChanged: (v) {
            if (v != null) onChanged(v.$1, v.$2);
          },
        ),
      ),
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
