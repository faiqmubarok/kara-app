import 'dart:async';

import 'package:flutter/material.dart';

import '../../../helpers/date_helper.dart';
import '../../../theme/app_theme.dart';
import '../../../widgets/app_button.dart';
import '../../../widgets/app_sheet_frame.dart';

/// Ganti periode aktif pada pukul 06.00 WIB, termasuk setelah perangkat tertidur.
mixin BusinessDayListener<T extends StatefulWidget> on State<T> {
  DateTime _today = todayBusinessDate();
  Timer? _timer;
  late final AppLifecycleListener _listener;
  void onBusinessDayChanged(DateTime previous, DateTime today);

  @override
  void initState() {
    super.initState();
    _listener = AppLifecycleListener(onResume: _checkDay);
    _checkDay();
  }

  void _checkDay() {
    final previous = _today;
    _today = todayBusinessDate();
    if (_today != previous) {
      onBusinessDayChanged(previous, _today);
      setState(() {});
    }
    _timer?.cancel();
    _timer = Timer(businessDayEnd(_today).difference(DateTime.now().toUtc()), _checkDay);
  }

  @override
  void dispose() {
    _timer?.cancel();
    _listener.dispose();
    super.dispose();
  }
}

class PeriodBar extends StatelessWidget {
  final Widget filter;
  final String exportLabel;
  final bool exporting;
  final VoidCallback? onExport;

  const PeriodBar({
    super.key,
    required this.filter,
    required this.exportLabel,
    required this.exporting,
    required this.onExport,
  });

  @override
  Widget build(BuildContext context) => Row(
    children: [
      Expanded(child: filter),
      const SizedBox(width: 10),
      Tooltip(
        message: exportLabel,
        child: Semantics(
          button: true,
          enabled: onExport != null && !exporting,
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

class MonthPickerSheet extends StatefulWidget {
  final DateTime selected;
  const MonthPickerSheet({super.key, required this.selected});

  @override
  State<MonthPickerSheet> createState() => _MonthPickerSheetState();
}

class _MonthPickerSheetState extends State<MonthPickerSheet> {
  late int _year = widget.selected.year;

  @override
  Widget build(BuildContext context) {
    final today = todayBusinessDate();
    return AppSheetFrame(
      title: 'Pilih bulan',
      body: Column(
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              IconButton(
                tooltip: 'Tahun sebelumnya',
                onPressed: _year <= 2020 ? null : () => setState(() => _year--),
                icon: const Icon(Icons.chevron_left),
              ),
              Text('$_year', style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
              IconButton(
                tooltip: 'Tahun berikutnya',
                onPressed: _year >= today.year ? null : () => setState(() => _year++),
                icon: const Icon(Icons.chevron_right),
              ),
            ],
          ),
          for (var start = 1; start <= 12; start += 3)
            Row(
              children: [
                for (var m = start; m < start + 3; m++)
                  Expanded(child: _month(DateTime(_year, m), today)),
              ],
            ),
        ],
      ),
      footer: AppButton(
        label: 'Kembali ke bulan ini',
        onPressed: () => Navigator.pop(context, today),
      ),
    );
  }

  Widget _month(DateTime date, DateTime today) {
    final selected = DateUtils.isSameMonth(date, widget.selected);
    return Semantics(
      selected: selected,
      label: monthLabel(date.year, date.month),
      child: TextButton(
        style: TextButton.styleFrom(
          backgroundColor: selected ? AppColors.primary : null,
          foregroundColor: selected ? AppColors.onPrimary : AppColors.primary,
        ),
        onPressed: date.isAfter(today) ? null : () => Navigator.pop(context, date),
        child: Text(monthLabel(date.year, date.month).substring(0, 3)),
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
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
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
