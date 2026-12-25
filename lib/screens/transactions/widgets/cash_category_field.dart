import 'package:flutter/material.dart';

import '../../../models/transaction.dart';
import '../../../theme/app_theme.dart';

class CashCategoryField extends StatelessWidget {
  final TransactionType type;
  final CashCategory? selected;
  final ValueChanged<CashCategory>? onChanged;

  const CashCategoryField({
    super.key,
    required this.type,
    required this.selected,
    required this.onChanged,
  });

  @override
  Widget build(BuildContext context) {
    final hint = switch (selected) {
      CashCategory.materials =>
        'Mengurangi kas. Biaya bahan dihitung lewat HPP saat produk terjual.',
      CashCategory.asset => 'Mengurangi kas. Pembelian aset tidak langsung mengurangi laba.',
      CashCategory.capital => 'Menambah kas tanpa menambah laba.',
      CashCategory.tax => 'Mengurangi kas dan laba bersih.',
      null => null,
      _ =>
        type.isCredit
            ? 'Menambah kas dan pendapatan lain.'
            : 'Mengurangi kas dan laba sebagai beban operasional.',
    };
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        DropdownButtonFormField<CashCategory>(
          initialValue: selected,
          isExpanded: true,
          decoration: const InputDecoration(labelText: 'Kategori *'),
          hint: const Text('Pilih kategori'),
          items: [
            for (final c in CashCategory.values.where((v) => v.type == type))
              DropdownMenuItem(value: c, child: Text(c.label)),
          ],
          onChanged: onChanged == null
              ? null
              : (v) {
                  if (v != null) onChanged!(v);
                },
        ),
        if (hint != null)
          Padding(
            padding: const EdgeInsets.only(top: 8),
            child: Text(hint, style: const TextStyle(fontSize: 13, color: AppColors.primaryLight)),
          ),
      ],
    );
  }
}
