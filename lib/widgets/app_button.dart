import 'package:flutter/material.dart';

// ─── Enums ────────────────────────────────────────────────────────────────────

enum AppButtonVariant {
  /// Solid black background, white text. Primary CTA.
  primary,

  /// Transparent background with black border. Secondary action.
  outline,

  /// No background or border. Low-emphasis action.
  ghost,

  /// Red-tinted. Used for destructive or danger actions.
  danger,

  /// Green-tinted. Used for success / confirm actions.
  success,
}

enum AppButtonSize {
  /// Height 32, icon 14. Icon-only actions inside cards.
  xs,

  /// Height 40, font 13, padding h-12.
  sm,

  /// Height 48, font 15, padding h-16. Default.
  md,

  /// Height 56, font 16, padding h-20.
  lg,
}

// ─── Token maps ───────────────────────────────────────────────────────────────

class _ButtonTokens {
  const _ButtonTokens._();

  static const _heights = {
    AppButtonSize.xs: 32.0,
    AppButtonSize.sm: 40.0,
    AppButtonSize.md: 48.0,
    AppButtonSize.lg: 56.0,
  };

  static const _fontSizes = {
    AppButtonSize.xs: 12.0,
    AppButtonSize.sm: 13.0,
    AppButtonSize.md: 15.0,
    AppButtonSize.lg: 16.0,
  };

  static const _hPaddings = {
    AppButtonSize.xs: 8.0,
    AppButtonSize.sm: 12.0,
    AppButtonSize.md: 16.0,
    AppButtonSize.lg: 20.0,
  };

  static const _iconSizes = {
    AppButtonSize.xs: 14.0,
    AppButtonSize.sm: 16.0,
    AppButtonSize.md: 18.0,
    AppButtonSize.lg: 20.0,
  };

  static const _radii = {
    AppButtonSize.xs: 8.0,
    AppButtonSize.sm: 10.0,
    AppButtonSize.md: 12.0,
    AppButtonSize.lg: 16.0,
  };

  // foreground / background / border
  static const _colors = {
    AppButtonVariant.primary: (fg: Colors.white, bg: Color(0xFF1C1C1E), border: Color(0xFF1C1C1E)),
    AppButtonVariant.outline: (fg: Color(0xFF1C1C1E), bg: Colors.white, border: Color(0xFFD1D1D6)),
    AppButtonVariant.ghost: (
      fg: Color(0xFF1C1C1E),
      bg: Colors.transparent,
      border: Colors.transparent,
    ),
    AppButtonVariant.danger: (
      fg: Color(0xFFB91C1C),
      bg: Color(0xFFFEF2F2),
      border: Color(0xFFFCA5A5),
    ),
    AppButtonVariant.success: (
      fg: Color(0xFF15803D),
      bg: Color(0xFFF0FDF4),
      border: Color(0xFF86EFAC),
    ),
  };

  // disabled colours per variant
  static const _disabledColors = {
    AppButtonVariant.primary: (
      fg: Color(0xFFAEAEB2),
      bg: Color(0xFFE5E5EA),
      border: Color(0xFFE5E5EA),
    ),
    AppButtonVariant.outline: (fg: Color(0xFFAEAEB2), bg: Colors.white, border: Color(0xFFE5E5EA)),
    AppButtonVariant.ghost: (
      fg: Color(0xFFAEAEB2),
      bg: Colors.transparent,
      border: Colors.transparent,
    ),
    AppButtonVariant.danger: (
      fg: Color(0xFFAEAEB2),
      bg: Color(0xFFF5F5F5),
      border: Color(0xFFE5E5EA),
    ),
    AppButtonVariant.success: (
      fg: Color(0xFFAEAEB2),
      bg: Color(0xFFF5F5F5),
      border: Color(0xFFE5E5EA),
    ),
  };

  static double height(AppButtonSize s) => _heights[s]!;
  static double fontSize(AppButtonSize s) => _fontSizes[s]!;
  static double hPadding(AppButtonSize s) => _hPaddings[s]!;
  static double iconSize(AppButtonSize s) => _iconSizes[s]!;
  static double radius(AppButtonSize s) => _radii[s]!;

  static ({Color fg, Color bg, Color border}) colors(AppButtonVariant v, bool disabled) =>
      disabled ? _disabledColors[v]! : _colors[v]!;
}

// ─── Widget ───────────────────────────────────────────────────────────────────

/// Reusable button for the whole app.
///
/// ```dart
/// // Primary full-width CTA
/// AppButton(
///   label: 'Proceed to Payment',
///   prefixIcon: Icons.credit_card,
///   onPressed: () {},
/// )
///
/// // Outline, small
/// AppButton(
///   label: 'Cancel',
///   variant: AppButtonVariant.outline,
///   size: AppButtonSize.sm,
///   onPressed: () {},
/// )
///
/// // Loading state
/// AppButton(label: 'Saving…', isLoading: true, onPressed: null)
/// ```
class AppButton extends StatelessWidget {
  const AppButton({
    super.key,
    required this.label,
    required this.onPressed,
    this.variant = AppButtonVariant.primary,
    this.size = AppButtonSize.lg,
    this.prefixIcon,
    this.suffixIcon,
    this.isLoading = false,
    this.isFullWidth = true,
  });

  final String label;
  final VoidCallback? onPressed;
  final AppButtonVariant variant;
  final AppButtonSize size;

  /// Icon shown before the label.
  final IconData? prefixIcon;

  /// Icon shown after the label.
  final IconData? suffixIcon;

  /// Shows a spinner and disables the button when `true`.
  final bool isLoading;

  /// Stretches to fill available width when `true` (default).
  final bool isFullWidth;

  @override
  Widget build(BuildContext context) {
    final disabled = onPressed == null || isLoading;
    final tokens = _ButtonTokens.colors(variant, disabled);
    final h = _ButtonTokens.height(size);
    final r = _ButtonTokens.radius(size);
    final fs = _ButtonTokens.fontSize(size);
    final hp = _ButtonTokens.hPadding(size);
    final iconSz = _ButtonTokens.iconSize(size);
    final hasBorder =
        variant == AppButtonVariant.outline ||
        variant == AppButtonVariant.danger ||
        variant == AppButtonVariant.success;

    Widget content = Row(
      mainAxisSize: MainAxisSize.min,
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        if (isLoading) ...[
          SizedBox(
            width: iconSz,
            height: iconSz,
            child: CircularProgressIndicator(
              strokeWidth: 2,
              valueColor: AlwaysStoppedAnimation<Color>(tokens.fg),
            ),
          ),
          const SizedBox(width: 8),
        ] else if (prefixIcon != null) ...[
          Icon(prefixIcon, size: iconSz, color: tokens.fg),
          const SizedBox(width: 8),
        ],
        Flexible(
          child: Text(
            label,
            textAlign: TextAlign.center,
            style: TextStyle(
              fontSize: fs,
              fontWeight: FontWeight.w600,
              color: tokens.fg,
              letterSpacing: 0.1,
            ),
          ),
        ),
        if (!isLoading && suffixIcon != null) ...[
          const SizedBox(width: 8),
          Icon(suffixIcon, size: iconSz, color: tokens.fg),
        ],
      ],
    );

    final button = AnimatedContainer(
      duration: const Duration(milliseconds: 150),
      constraints: BoxConstraints(minHeight: h),
      decoration: BoxDecoration(
        color: tokens.bg,
        borderRadius: BorderRadius.circular(r),
        border: hasBorder ? Border.all(color: tokens.border, width: 1.5) : null,
      ),
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          onTap: disabled ? null : onPressed,
          borderRadius: BorderRadius.circular(r),
          splashColor: tokens.fg.withValues(alpha: 0.08),
          highlightColor: tokens.fg.withValues(alpha: 0.04),
          child: Padding(
            padding: EdgeInsets.symmetric(horizontal: hp, vertical: 4),
            child: Center(widthFactor: 1, heightFactor: 1, child: content),
          ),
        ),
      ),
    );

    return Semantics(
      button: true,
      enabled: !disabled,
      child: isFullWidth ? SizedBox(width: double.infinity, child: button) : button,
    );
  }
}

// ─── AppIconButton ────────────────────────────────────────────────────────────

/// Square icon-only button, same variant/size system as [AppButton].
/// Uses rounded corners (not a full circle) matching the cart qty buttons.
///
/// ```dart
/// AppIconButton(icon: Icons.add, onPressed: () {})
/// AppIconButton(
///   icon: Icons.remove,
///   variant: AppButtonVariant.outline,
///   size: AppButtonSize.sm,
///   onPressed: () {},
/// )
/// ```
class AppIconButton extends StatelessWidget {
  const AppIconButton({
    super.key,
    required this.icon,
    required this.onPressed,
    this.variant = AppButtonVariant.primary,
    this.size = AppButtonSize.sm,
    this.isLoading = false,
  });

  final IconData icon;
  final VoidCallback? onPressed;
  final AppButtonVariant variant;
  final AppButtonSize size;
  final bool isLoading;

  @override
  Widget build(BuildContext context) {
    final disabled = onPressed == null || isLoading;
    final tokens = _ButtonTokens.colors(variant, disabled);
    final dimension = _ButtonTokens.height(size);
    final r = _ButtonTokens.radius(size);
    final iconSz = _ButtonTokens.iconSize(size);
    final hasBorder =
        variant == AppButtonVariant.outline ||
        variant == AppButtonVariant.danger ||
        variant == AppButtonVariant.success;

    return AnimatedContainer(
      duration: const Duration(milliseconds: 150),
      width: dimension,
      height: dimension,
      decoration: BoxDecoration(
        color: tokens.bg,
        borderRadius: BorderRadius.circular(r),
        border: hasBorder ? Border.all(color: tokens.border, width: 1.5) : null,
      ),
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          onTap: disabled ? null : onPressed,
          borderRadius: BorderRadius.circular(r),
          splashColor: tokens.fg.withValues(alpha: 0.08),
          highlightColor: tokens.fg.withValues(alpha: 0.04),
          child: Center(
            child: isLoading
                ? SizedBox.square(
                    dimension: iconSz,
                    child: CircularProgressIndicator(strokeWidth: 2, color: tokens.fg),
                  )
                : Icon(icon, size: iconSz, color: tokens.fg),
          ),
        ),
      ),
    );
  }
}
