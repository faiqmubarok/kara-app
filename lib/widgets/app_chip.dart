// lib/widgets/app_chip.dart
import 'package:flutter/material.dart';

import '../theme/app_theme.dart';

/// Lebar pilihan seragam, dengan ruang tambahan untuk ukuran teks aksesibilitas.
class AppChipRow extends StatelessWidget {
  final List<({String label, IconData icon})> options;
  final int selectedIndex;
  final ValueChanged<int> onChanged;

  const AppChipRow({
    super.key,
    required this.options,
    required this.selectedIndex,
    required this.onChanged,
  }) : assert(options.length > 0);

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        const gap = 8.0;
        final width = (constraints.maxWidth + gap) / options.length - gap;
        final compact = width < 46 + MediaQuery.textScalerOf(context).scale(13) * 5.5;
        return SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: Row(
            children: [
              for (final (i, option) in options.indexed) ...[
                if (i > 0) const SizedBox(width: gap),
                ConstrainedBox(
                  constraints: BoxConstraints(minWidth: width, minHeight: 48),
                  child: AppChip(
                    margin: EdgeInsets.zero,
                    alignment: MainAxisAlignment.center,
                    label: option.label,
                    icon: compact ? null : option.icon,
                    active: selectedIndex == i,
                    onTap: () => onChanged(i),
                  ),
                ),
              ],
            ],
          ),
        );
      },
    );
  }
}

/// Chip pill yang dipakai di Produk (kategori) dan Transaksi (tab).
/// Diekstrak dari `_CategoryChip` supaya satu sumber style.
class AppChip extends StatelessWidget {
  final String label;
  final bool active;
  final VoidCallback onTap;
  final IconData? icon;
  final EdgeInsetsGeometry margin;
  final MainAxisAlignment alignment;
  final bool compact;

  const AppChip({
    super.key,
    required this.label,
    required this.active,
    required this.onTap,
    this.icon,
    this.margin = const EdgeInsets.only(right: 8),
    this.alignment = MainAxisAlignment.start,
    this.compact = false,
  });

  @override
  Widget build(BuildContext context) {
    final fg = active ? Colors.white : AppColors.onBackground;
    final text = Text(
      label,
      textAlign: TextAlign.center,
      style: TextStyle(
        fontSize: 13,
        fontWeight: active ? FontWeight.w600 : FontWeight.w400,
        color: fg,
      ),
    );
    return Semantics(
      selected: active,
      button: true,
      child: AnimatedContainer(
        duration: MediaQuery.disableAnimationsOf(context)
            ? Duration.zero
            : const Duration(milliseconds: 160),
        margin: margin,
        decoration: BoxDecoration(
          color: active ? AppColors.primary : AppColors.card,
          borderRadius: BorderRadius.circular(10),
          border: Border.all(color: active ? AppColors.primary : AppColors.border),
        ),
        child: Material(
          color: Colors.transparent,
          child: InkWell(
            onTap: onTap,
            borderRadius: BorderRadius.circular(10),
            child: Padding(
              padding: EdgeInsets.symmetric(horizontal: compact ? 4 : 12, vertical: 8),
              child: Row(
                mainAxisAlignment: alignment,
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (icon != null) ...[Icon(icon, size: 14, color: fg), const SizedBox(width: 6)],
                  Flexible(
                    child: compact ? FittedBox(fit: BoxFit.scaleDown, child: text) : text,
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
