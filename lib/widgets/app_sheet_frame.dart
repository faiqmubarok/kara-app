import 'package:flutter/material.dart';

import '../theme/app_theme.dart';

/// Bingkai yang sama untuk form dan detail, dengan aksi di atas papan ketik.
class AppSheetFrame extends StatelessWidget {
  final String title;
  final Widget? leading;
  final Widget? subtitle;
  final Widget body;
  final String? errorText;
  final Widget? footer;

  const AppSheetFrame({
    super.key,
    required this.title,
    this.leading,
    this.subtitle,
    required this.body,
    this.errorText,
    this.footer,
  });

  static Future<T?> show<T>(BuildContext context, WidgetBuilder builder) {
    return showModalBottomSheet<T>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      backgroundColor: AppColors.background,
      clipBehavior: Clip.antiAlias,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: builder,
    );
  }

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: () => FocusScope.of(context).unfocus(),
      child: Padding(
        padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
        child: SafeArea(
          top: false,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              AppSheetHeader(title: title, leading: leading, subtitle: subtitle),
              Flexible(
                child: SingleChildScrollView(
                  padding: const EdgeInsets.fromLTRB(20, 4, 20, 16),
                  child: body,
                ),
              ),
              if (errorText != null)
                Padding(
                  padding: const EdgeInsets.fromLTRB(20, 0, 20, 4),
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxHeight: 64),
                    child: SingleChildScrollView(
                      child: Semantics(
                        liveRegion: true,
                        child: Text(
                          errorText!,
                          style: const TextStyle(fontSize: 13, color: AppColors.danger),
                        ),
                      ),
                    ),
                  ),
                ),
              if (footer != null)
                Padding(padding: const EdgeInsets.fromLTRB(20, 4, 20, 16), child: footer),
            ],
          ),
        ),
      ),
    );
  }
}

class AppSheetHeader extends StatelessWidget {
  final String title;
  final Widget? leading;
  final Widget? subtitle;

  const AppSheetHeader({super.key, required this.title, this.leading, this.subtitle});

  @override
  Widget build(BuildContext context) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        const SizedBox(height: 10),
        Container(
          width: 40,
          height: 4,
          decoration: BoxDecoration(
            color: AppColors.border,
            borderRadius: BorderRadius.circular(2),
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 14, 12, 8),
          child: Row(
            children: [
              if (leading != null) ...[leading!, const SizedBox(width: 12)],
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Semantics(
                      header: true,
                      child: Text(
                        title,
                        style: const TextStyle(
                          fontSize: 17,
                          fontWeight: FontWeight.w700,
                          color: AppColors.primary,
                        ),
                      ),
                    ),
                    if (subtitle != null) ...[const SizedBox(height: 4), subtitle!],
                  ],
                ),
              ),
              IconButton(
                tooltip: 'Tutup',
                onPressed: () => Navigator.pop(context),
                icon: const Icon(Icons.close_rounded, color: AppColors.subtle),
              ),
            ],
          ),
        ),
      ],
    );
  }
}
