import 'package:flutter/material.dart';

import '../../../services/finance_service.dart';
import 'product_sales_row.dart';
import 'report_section_card.dart';

/// Ringkas lima produk teratas, dengan rincian tambahan hanya saat dibuka.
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
    final products = widget.products;
    final shown = _expanded ? products : products.take(5);
    return ReportSectionCard(
      icon: Icons.shopping_bag_outlined,
      title: widget.daily ? 'Produk Terlaris' : 'Penjualan per Produk',
      subtitle: widget.daily ? 'Diurutkan dari penjualan terbesar' : null,
      child: Column(
        children: [
          for (final (i, p) in shown.indexed) ...[
            if (i > 0) const Divider(height: 24),
            ProductSalesRow(
              rank: i + 1,
              name: p.name,
              qty: p.qty,
              omzet: p.omzet,
              hpp: p.hpp,
              profit: p.profit,
              margin: widget.daily ? null : p.margin,
            ),
          ],
          if (products.length > 5) ...[
            const Divider(height: 16),
            ReportListToggle(
              expanded: _expanded,
              label: '${products.length} produk',
              onPressed: () => setState(() => _expanded = !_expanded),
            ),
          ],
        ],
      ),
    );
  }
}
