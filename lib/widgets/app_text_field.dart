import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../theme/app_theme.dart';

// ─── Size tokens ──────────────────────────────────────────────────────────────

/// Size variants — controls height, font, padding, and border radius.
///
/// | Size | Height | Font | Radius | Use case                        |
/// |------|--------|------|--------|---------------------------------|
/// | xs   | ~36    | 12   | 10     | Inline inputs inside cards      |
/// | sm   | ~42    | 13   | 10     | Variant / add-on rows           |
/// | md   | ~52    | 15   | 14     | Default — login, product form   |
enum AppTextFieldSize { xs, sm, md }

class _Tokens {
  static const _vPad = {
    AppTextFieldSize.xs: 8.0,
    AppTextFieldSize.sm: 10.0,
    AppTextFieldSize.md: 15.0,
  };
  static const _hPad = {
    AppTextFieldSize.xs: 10.0,
    AppTextFieldSize.sm: 12.0,
    AppTextFieldSize.md: 16.0,
  };
  static const _fs = {
    AppTextFieldSize.xs: 12.0,
    AppTextFieldSize.sm: 13.0,
    AppTextFieldSize.md: 15.0,
  };
  static const _ls = {
    AppTextFieldSize.xs: 11.0,
    AppTextFieldSize.sm: 12.0,
    AppTextFieldSize.md: 13.0,
  };
  static const _radius = {
    AppTextFieldSize.xs: 10.0,
    AppTextFieldSize.sm: 10.0,
    AppTextFieldSize.md: 14.0,
  };

  static EdgeInsets padding(AppTextFieldSize s) =>
      EdgeInsets.symmetric(horizontal: _hPad[s]!, vertical: _vPad[s]!);
  static double fontSize(AppTextFieldSize s) => _fs[s]!;
  static double labelSize(AppTextFieldSize s) => _ls[s]!;
  static double radius(AppTextFieldSize s) => _radius[s]!;
}

// ─── Widget ───────────────────────────────────────────────────────────────────

/// Reusable text field.
///
/// **Default (md)** matches the search bar style in the products screen:
/// white fill, visible border (`AppColors.border`), border-radius 14,
/// primary border on focus.
///
/// **xs / sm** are compact variants for inline use inside form cards —
/// same visual language but tighter padding and smaller radius.
///
/// ```dart
/// // Products screen search / login / product form
/// AppTextField(
///   label: 'Nama Produk',
///   hint: 'cth. Beef Burger',
///   controller: _nameCtrl,
/// )
///
/// // With leading icon (like search bar)
/// AppTextField(
///   label: '',           // pass '' to hide the label row
///   hint: 'Cari produk...',
///   controller: _searchCtrl,
///   prefixIcon: Icon(Icons.search, size: 20),
/// )
///
/// // Compact for addon / variant rows
/// AppTextField(
///   label: 'Nama',
///   hint: 'cth. Extra Keju',
///   controller: _ctrl,
///   size: AppTextFieldSize.sm,
/// )
/// ```
class AppTextField extends StatelessWidget {
  const AppTextField({
    super.key,
    required this.label,
    required this.controller,
    this.hint = '',
    this.size = AppTextFieldSize.md,
    this.prefixIcon,
    this.suffixIcon,
    this.prefixText,
    this.obscureText = false,
    this.keyboardType,
    this.textInputAction,
    this.inputFormatters,
    this.maxLines = 1,
    this.onChanged,
    this.onTap,
    this.textCapitalization = TextCapitalization.none,
    this.onSubmitted,
    this.focusNode,
    this.autofocus = false,
    this.autofillHints,
    this.autocorrect = true,
    this.enableSuggestions = true,
    this.readOnly = false,
  });

  final String label;
  final TextEditingController controller;
  final String hint;
  final AppTextFieldSize size;

  /// Optional leading icon inside the field (e.g. search icon).
  final Widget? prefixIcon;

  /// Optional trailing icon inside the field (e.g. eye toggle).
  final Widget? suffixIcon;

  /// Optional prefix text shown inside the field (e.g. "Rp ").
  final String? prefixText;

  final bool obscureText;
  final TextInputType? keyboardType;
  final TextInputAction? textInputAction;
  final List<TextInputFormatter>? inputFormatters;
  final int maxLines;
  final ValueChanged<String>? onChanged;
  final VoidCallback? onTap;
  final TextCapitalization textCapitalization;
  final ValueChanged<String>? onSubmitted;
  final FocusNode? focusNode;
  final bool autofocus;
  final Iterable<String>? autofillHints;
  final bool autocorrect;
  final bool enableSuggestions;
  final bool readOnly;

  @override
  Widget build(BuildContext context) {
    final fs = _Tokens.fontSize(size);
    final ls = _Tokens.labelSize(size);
    final cp = _Tokens.padding(size);
    final r = _Tokens.radius(size);

    final showLabel = label.isNotEmpty;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        // ── Label ──────────────────────────────────────────────────
        if (showLabel) ...[
          Text(
            label,
            style: TextStyle(
              color: AppColors.primary,
              fontSize: ls,
              fontWeight: FontWeight.w600,
              letterSpacing: 0.1,
            ),
          ),
          const SizedBox(height: 6),
        ],

        // ── Field ───────────────────────────────────────────────────
        TextField(
          controller: controller,
          focusNode: focusNode,
          autofocus: autofocus,
          autofillHints: autofillHints,
          autocorrect: autocorrect,
          enableSuggestions: enableSuggestions,
          obscureText: obscureText,
          keyboardType: keyboardType,
          textInputAction: textInputAction,
          inputFormatters: inputFormatters,
          maxLines: obscureText ? 1 : maxLines,
          readOnly: readOnly,
          onChanged: onChanged,
          onTap: onTap,
          textCapitalization: textCapitalization,
          onSubmitted: onSubmitted,
          style: TextStyle(color: AppColors.primary, fontSize: fs, fontWeight: FontWeight.w400),
          decoration: InputDecoration(
            hintText: hint,
            hintStyle: TextStyle(
              color: AppColors.subtle,
              fontSize: fs,
              fontWeight: FontWeight.w400,
            ),
            prefixText: prefixText,
            prefixStyle: TextStyle(color: AppColors.onBackground, fontSize: fs),
            prefixIcon: prefixIcon != null
                ? Padding(
                    padding: EdgeInsets.symmetric(
                      horizontal: size == AppTextFieldSize.md ? 14 : 10,
                    ),
                    child: prefixIcon,
                  )
                : null,
            prefixIconConstraints: const BoxConstraints(minWidth: 0, minHeight: 0),
            suffixIcon: suffixIcon != null
                ? Padding(
                    padding: EdgeInsets.symmetric(
                      horizontal: size == AppTextFieldSize.md ? 14 : 10,
                    ),
                    child: suffixIcon,
                  )
                : null,
            suffixIconConstraints: const BoxConstraints(minWidth: 0, minHeight: 0),
            contentPadding: cp,
            filled: true,
            fillColor: AppColors.card,
            border: OutlineInputBorder(
              borderRadius: BorderRadius.circular(r),
              borderSide: const BorderSide(color: AppColors.border),
            ),
            enabledBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(r),
              borderSide: const BorderSide(color: AppColors.border),
            ),
            focusedBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(r),
              borderSide: const BorderSide(color: AppColors.primary, width: 1.5),
            ),
          ),
        ),
      ],
    );
  }
}
