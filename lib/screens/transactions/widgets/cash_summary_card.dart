import 'package:flutter/material.dart';

import '../../../models/cashier_daily_summary.dart';
import 'report_section_card.dart';

class CashSummaryCard extends StatelessWidget {
  final String title;
  final String? subtitle;
  final CashierDailySummary summary;

  const CashSummaryCard({super.key, required this.title, this.subtitle, required this.summary});

  @override
  Widget build(BuildContext context) {
    return ReportSectionCard(
      icon: Icons.point_of_sale_outlined,
      title: title,
      subtitle: subtitle,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          ReportInfoRow('Kas awal', reportIdr(summary.openingCash)),
          ReportInfoRow('Penjualan tunai', '+${reportIdr(summary.cash)}'),
          for (final entry in summary.movements.entries)
            ReportInfoRow(
              CashierDailySummary.movementLabel(entry.key),
              reportIdr(entry.value, signed: true),
            ),
          const Divider(height: 20),
          ReportInfoRow('Kas seharusnya', reportIdr(summary.expectedCash), highlight: true),

          if (summary.processing > 0) ...[
            const SizedBox(height: 8),
            Text(
              '${summary.processing} pesanan masih diproses. Belum masuk saldo.',
              style: const TextStyle(fontSize: 13),
            ),
          ],
        ],
      ),
    );
  }
}
