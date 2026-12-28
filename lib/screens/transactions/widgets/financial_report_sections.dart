import 'package:flutter/material.dart';

import '../../../services/finance_service.dart';
import 'product_sales_row.dart';
import 'report_section_card.dart';

/// Urutan laporan PDF tetap mengikuti omzet.
class ProductSalesSection extends StatefulWidget {
  final List<ProductSalesSummary> products;
  final bool daily;

  const ProductSalesSection({super.key, required this.products, this.daily = false});

  @override
  State<ProductSalesSection> createState() => _ProductSalesSectionState();
}

class _ProductSalesSectionState extends State<ProductSalesSection> {
  bool _expanded = false;

  @override
  Widget build(BuildContext context) {
    final products = [...widget.products]
      ..sort((a, b) {
        final count = b.qty.compareTo(a.qty);
        return count != 0 ? count : b.omzet.compareTo(a.omzet);
      });
    final shown = widget.daily || _expanded ? products : products.take(3);
    final rows = [
      for (final (i, p) in shown.indexed) ...[
        if (i > 0) const Divider(height: 8),
        ProductSalesRow(
          key: ValueKey((i, p.name)),
          rank: i + 1,
          name: p.name,
          qty: p.qty,
          omzet: p.omzet,
          hpp: p.hpp,
          profit: p.profit,
          margin: widget.daily ? null : p.margin,
        ),
      ],
      if (!widget.daily && products.length > 3) ...[
        const Divider(height: 16),
        ReportListToggle(
          expanded: _expanded,
          label: '${products.length} produk',
          onPressed: () => setState(() => _expanded = !_expanded),
        ),
      ],
    ];
    if (widget.daily) {
      return ReportDetails(
        'Produk terjual (${products.length})',
        icon: Icons.shopping_bag_outlined,
        children: rows,
      );
    }
    return ReportSectionCard(
      icon: Icons.shopping_bag_outlined,
      title: 'Produk Terlaris',
      subtitle: 'Berdasarkan jumlah terjual',
      child: Column(children: rows),
    );
  }
}
