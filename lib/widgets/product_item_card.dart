import 'package:flutter/material.dart';

import '../models/product.dart';
import '../models/product_badge.dart';
import '../theme/app_theme.dart';
import 'product_badges.dart';
import './product_thumbnail.dart';

// Shared IDR formatter — file lain yang butuh ini bisa import dari sini.
String formatIdr(double amount) {
  final parts = amount.toStringAsFixed(0).split('');
  final buffer = StringBuffer();
  for (var i = 0; i < parts.length; i++) {
    if (i > 0 && (parts.length - i) % 3 == 0) buffer.write('.');
    buffer.write(parts[i]);
  }
  return 'Rp ${buffer.toString()}';
}

// ─── Tag colors ───────────────────────────────────────────────────────────────

Color _tagBg(String? tag) {
  switch (tag) {
    case 'Populer':
      return const Color(0xFFFFF3E0);
    case 'Sehat':
      return const Color(0xFFE8F5E9);
    case 'Baru':
      return const Color(0xFFFFEBEE);
    default:
      return const Color(0xFFF5F5F5);
  }
}

Color _tagFg(String? tag) {
  switch (tag) {
    case 'Populer':
      return const Color(0xFFE65100);
    case 'Sehat':
      return const Color(0xFF2E7D32);
    case 'Baru':
      return const Color(0xFFC62828);
    default:
      return const Color(0xFF616161);
  }
}

// ─── ProductItemCard ──────────────────────────────────────────────────────────

/// Shared card used in both the product list and the cart.
///
/// The [trailing] slot accepts any widget — typically an [AppIconButton]
/// or a quantity-control row — so each screen can plug in its own action
/// without duplicating the card layout.
///
/// Optional [subtitle] renders a second line below [description], useful for
/// showing "2 × Rp 65.000" in the cart view.
///
/// ```dart
/// // Products screen
/// ProductItemCard(
///   product: product,
///   trailing: AppIconButton(
///     icon: Icons.add,
///     onPressed: () {},
///   ),
/// )
///
/// // Cart screen
/// ProductItemCard(
///   product: product,
///   subtitle: '2 × Rp 65.000',
///   showStock: false,
///   trailing: QuantityControl(...),
/// )
/// ```
class ProductItemCard extends StatelessWidget {
  const ProductItemCard({
    super.key,
    required this.product,
    required this.trailing,
    this.subtitle,
    this.showTag = true,
    this.badges = const [],
    // showStock kept for call-site compat but no longer renders anything
    bool showStock = true,
  });

  final Product product;
  final Widget trailing;
  final String? subtitle;
  final bool showTag;
  final List<ProductBadge> badges;

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: AppColors.card,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: AppColors.border),
      ),
      child: LayoutBuilder(
        builder: (context, constraints) {
          final compact =
              badges.isNotEmpty &&
              constraints.maxWidth < 116 + MediaQuery.textScalerOf(context).scale(110);
          return Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  // ── Thumbnail ────────────────────────────────────────────
                  ProductThumbnail(product: product),
                  const SizedBox(width: 12),

                  // ── Text info ────────────────────────────────────────────────
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        // Name + optional tag
                        Row(
                          children: [
                            Flexible(
                              child: Text(
                                product.name,
                                style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w600),
                                maxLines: 2,
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                            if (showTag && badges.isEmpty && product.tag != null) ...[
                              const SizedBox(width: 6),
                              _TagBadge(tag: product.tag!),
                            ],
                          ],
                        ),

                        if (!compact && badges.isNotEmpty) ...[
                          const SizedBox(height: 5),
                          ProductBadges(badges),
                        ],
                        const SizedBox(height: 3),

                        // Description
                        Text(
                          product.description,
                          style: const TextStyle(fontSize: 12, color: AppColors.primaryLight),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),

                        // Optional subtitle
                        if (subtitle != null) ...[
                          const SizedBox(height: 2),
                          Text(
                            subtitle!,
                            style: const TextStyle(fontSize: 12, color: AppColors.subtle),
                          ),
                        ],

                        const SizedBox(height: 8),

                        // Price
                        Text(
                          formatIdr(product.price),
                          style: const TextStyle(fontSize: 14, fontWeight: FontWeight.bold),
                        ),
                      ],
                    ),
                  ),

                  const SizedBox(width: 10),

                  // ── Trailing action ──────────────────────────────────────────
                  trailing,
                ],
              ),
              if (compact) ...[const SizedBox(height: 8), ProductBadges(badges)],
            ],
          );
        },
      ),
    );
  }
}
// ─── Tag badge ────────────────────────────────────────────────────────────────

class _TagBadge extends StatelessWidget {
  final String tag;
  const _TagBadge({required this.tag});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
      decoration: BoxDecoration(color: _tagBg(tag), borderRadius: BorderRadius.circular(6)),
      child: Text(
        tag,
        style: TextStyle(fontSize: 10, fontWeight: FontWeight.w600, color: _tagFg(tag)),
      ),
    );
  }
}
