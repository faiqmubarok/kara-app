import 'package:flutter/material.dart';

import '../models/product_badge.dart';
import 'app_badge.dart';

class ProductBadges extends StatelessWidget {
  const ProductBadges(this.badges, {super.key});
  final List<ProductBadge> badges;

  @override
  Widget build(BuildContext context) => Wrap(
    spacing: 6,
    runSpacing: 4,
    children: [
      for (final badge in badges)
        switch (badge) {
          ProductBadge.bestSeller => const AppBadge('Terlaris', BadgeTone.attention),
          ProductBadge.newest => const AppBadge('Terbaru', BadgeTone.positive),
        },
    ],
  );
}
