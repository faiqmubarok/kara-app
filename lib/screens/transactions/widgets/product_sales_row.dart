import 'package:flutter/material.dart';

import '../../../theme/app_theme.dart';
import 'report_section_card.dart';

class ProductSalesRow extends StatelessWidget {
  final int rank;
  final String name;
  final int qty;
  final double omzet;
  final double hpp;
  final double profit;
  final double? margin;

  const ProductSalesRow({
    super.key,
    required this.rank,
    required this.name,
    required this.qty,
    required this.omzet,
    required this.hpp,
    required this.profit,
    this.margin,
  });

  @override
  Widget build(BuildContext context) {
    return RankedReportRow(
      rank: rank,
      title: name,
      amount: reportIdr(omzet),
      details: [
        '$qty terjual',
        'HPP ${reportIdr(hpp)}',
        'Laba ${reportIdr(profit)}',
        if (margin != null) 'Margin ${margin!.toStringAsFixed(1)}%',
      ],
    );
  }
}

class RankedReportRow extends StatelessWidget {
  final int rank;
  final String title;
  final String amount;
  final List<String> details;
  final Color? color;

  const RankedReportRow({
    super.key,
    required this.rank,
    required this.title,
    required this.amount,
    required this.details,
    this.color,
  });

  @override
  Widget build(BuildContext context) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text('$rank.', style: const TextStyle(fontSize: 14, color: AppColors.primaryLight)),
        const SizedBox(width: 10),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Wrap(
                alignment: WrapAlignment.spaceBetween,
                spacing: 8,
                runSpacing: 4,
                children: [
                  Text(title, style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600)),
                  Text(
                    amount,
                    style: TextStyle(fontSize: 14, fontWeight: FontWeight.w700, color: color),
                  ),
                ],
              ),
              const SizedBox(height: 4),
              Wrap(
                spacing: 12,
                runSpacing: 2,
                children: [
                  for (final detail in details)
                    Text(
                      detail,
                      style: const TextStyle(fontSize: 12, color: AppColors.primaryLight),
                    ),
                ],
              ),
            ],
          ),
        ),
      ],
    );
  }
}
