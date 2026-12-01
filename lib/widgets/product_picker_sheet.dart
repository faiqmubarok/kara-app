import 'package:flutter/material.dart';
import '../models/product.dart';
import '../models/cart_item.dart';
import '../theme/app_theme.dart';
import 'app_button.dart';
import 'product_item_card.dart' show formatIdr;

/// Bottom sheet untuk pilih varian & add-on sebelum masuk cart.
/// Panggil via [ProductPickerSheet.show].
class ProductPickerSheet extends StatefulWidget {
  final Product product;
  final void Function(CartItem item) onAddToCart;

  const ProductPickerSheet({
    super.key,
    required this.product,
    required this.onAddToCart,
  });

  static Future<void> show(
    BuildContext context, {
    required Product product,
    required void Function(CartItem item) onAddToCart,
  }) {
    return showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => ProductPickerSheet(
        product: product,
        onAddToCart: onAddToCart,
      ),
    );
  }

  @override
  State<ProductPickerSheet> createState() => _ProductPickerSheetState();
}

class _ProductPickerSheetState extends State<ProductPickerSheet> {
  int _qty = 1;
  final Map<String, VariantOption> _selectedVariants = {};
  final Map<String, int> _addOnQty = {}; // addOnId → qty

  Product get p => widget.product;

  double get _total {
    double base = p.price;
    for (final v in _selectedVariants.values) {
      base += v.extraPrice;
    }
    final addOnTotal = _addOnQty.entries.fold<double>(0, (s, e) {
      final addOn = p.addOns.firstWhere((a) => a.id == e.key);
      return s + (addOn.price * e.value);
    });
    return (base * _qty) + addOnTotal;
  }

  bool get _canAdd {
    // All required variant groups must have a selection
    for (final g in p.variantGroups) {
      if (g.required && !_selectedVariants.containsKey(g.id)) return false;
    }
    return true;
  }

  void _confirm() {
    final selectedAddOns = _addOnQty.entries
        .where((e) => e.value > 0)
        .map((e) {
          final addOn = p.addOns.firstWhere((a) => a.id == e.key);
          return SelectedAddOn(addOn: addOn, quantity: e.value);
        })
        .toList();

    widget.onAddToCart(CartItem(
      product: p,
      quantity: _qty,
      selectedVariants: Map.from(_selectedVariants),
      selectedAddOns: selectedAddOns,
    ));
    Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    final hasVariants = p.variantGroups.isNotEmpty;
    final hasAddOns = p.addOns.isNotEmpty;
    final bottom = MediaQuery.of(context).viewInsets.bottom;

    return Container(
      decoration: const BoxDecoration(
        color: AppColors.card,
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      padding: EdgeInsets.fromLTRB(0, 0, 0, 24 + bottom),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          // Handle
          Padding(
            padding: const EdgeInsets.only(top: 14),
            child: Center(
              child: Container(
                width: 40, height: 4,
                decoration: BoxDecoration(
                  color: AppColors.border,
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
            ),
          ),

          Flexible(
            child: SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(20, 16, 20, 0),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  // Product summary
                  Row(
                    children: [
                      Container(
                        width: 56, height: 56,
                        decoration: BoxDecoration(
                          color: AppColors.background,
                          borderRadius: BorderRadius.circular(14),
                        ),
                        child: Center(
                          child: Text(p.emoji ?? '🍽️',
                              style: const TextStyle(fontSize: 30)),
                        ),
                      ),
                      const SizedBox(width: 14),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(p.name,
                                style: const TextStyle(
                                    fontSize: 16, fontWeight: FontWeight.w700)),
                            const SizedBox(height: 2),
                            Text(p.description,
                                style: const TextStyle(
                                    fontSize: 12, color: AppColors.subtle),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis),
                            const SizedBox(height: 4),
                            Text(formatIdr(p.price),
                                style: const TextStyle(
                                    fontSize: 15, fontWeight: FontWeight.w700)),
                          ],
                        ),
                      ),
                    ],
                  ),

                  // ── Variant Groups ───────────────────────────────
                  if (hasVariants) ...[
                    const SizedBox(height: 20),
                    ...p.variantGroups.map((g) => _VariantSection(
                          group: g,
                          selected: _selectedVariants[g.id],
                          onSelect: (opt) => setState(
                              () => _selectedVariants[g.id] = opt),
                        )),
                  ],

                  // ── Add-ons ──────────────────────────────────────
                  if (hasAddOns) ...[
                    const SizedBox(height: 20),
                    _SheetLabel('Add-on'),
                    const SizedBox(height: 10),
                    ...p.addOns.map((a) {
                      final qty = _addOnQty[a.id] ?? 0;
                      return _AddOnRow(
                        addOn: a,
                        qty: qty,
                        onIncrement: () =>
                            setState(() => _addOnQty[a.id] = qty + 1),
                        onDecrement: qty > 0
                            ? () => setState(
                                () => _addOnQty[a.id] = qty - 1)
                            : null,
                      );
                    }),
                  ],

                  const SizedBox(height: 20),

                  // ── Qty + total ──────────────────────────────────
                  Row(
                    children: [
                      AppIconButton(
                        icon: Icons.remove,
                        variant: AppButtonVariant.outline,
                        size: AppButtonSize.sm,
                        onPressed: _qty > 1
                            ? () => setState(() => _qty--)
                            : null,
                      ),
                      Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 16),
                        child: Text('$_qty',
                            style: const TextStyle(
                                fontSize: 18, fontWeight: FontWeight.w700)),
                      ),
                      AppIconButton(
                        icon: Icons.add,
                        variant: AppButtonVariant.primary,
                        size: AppButtonSize.sm,
                        onPressed: () => setState(() => _qty++),
                      ),
                      const Spacer(),
                      Text(formatIdr(_total),
                          style: const TextStyle(
                              fontSize: 18, fontWeight: FontWeight.w700)),
                    ],
                  ),

                  const SizedBox(height: 20),
                ],
              ),
            ),
          ),

          // ── CTA ───────────────────────────────────────────────────
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 0, 20, 0),
            child: AppButton(
              label: 'Tambah ke Keranjang',
              prefixIcon: Icons.shopping_cart_outlined,
              onPressed: _canAdd ? _confirm : null,
            ),
          ),
        ],
      ),
    );
  }
}

// ─── Variant Section ──────────────────────────────────────────────────────────

class _VariantSection extends StatelessWidget {
  final VariantGroup group;
  final VariantOption? selected;
  final void Function(VariantOption) onSelect;

  const _VariantSection({
    required this.group,
    required this.selected,
    required this.onSelect,
  });

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            _SheetLabel(group.name),
            if (group.required) ...[
              const SizedBox(width: 6),
              Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                decoration: BoxDecoration(
                  color: const Color(0xFFFFEBEE),
                  borderRadius: BorderRadius.circular(4),
                ),
                child: const Text('Wajib',
                    style: TextStyle(
                        fontSize: 10,
                        fontWeight: FontWeight.w600,
                        color: Color(0xFFC62828))),
              ),
            ],
          ],
        ),
        const SizedBox(height: 10),

        // Grid 4 column
      GridView.builder(
  shrinkWrap: true,
  physics: const NeverScrollableScrollPhysics(),
  gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
    crossAxisCount: 4,
    mainAxisSpacing: 8,
    crossAxisSpacing: 8,
    mainAxisExtent: 56, // Tinggi setiap item
  ),
  itemCount: group.options.length,
  itemBuilder: (_, i) {
    final opt = group.options[i];
    final isSelected = selected?.id == opt.id;

    return GestureDetector(
      onTap: () => onSelect(opt),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 140),
        padding: const EdgeInsets.symmetric(horizontal: 8),
        decoration: BoxDecoration(
          color: isSelected
              ? AppColors.primary
              : AppColors.background,
          borderRadius: BorderRadius.circular(10),
          border: Border.all(
            color: isSelected
                ? AppColors.primary
                : AppColors.border,
          ),
        ),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Text(
              opt.name,
              style: TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w500,
                color: isSelected
                    ? Colors.white
                    : AppColors.onBackground,
              ),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              textAlign: TextAlign.center,
            ),
            if (opt.extraPrice > 0)
              Text(
                '+${formatIdr(opt.extraPrice)}',
                style: TextStyle(
                  fontSize: 10,
                  color: isSelected
                      ? Colors.white70
                      : AppColors.subtle,
                ),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
          ],
        ),
      ),
    );
  },
),

        const SizedBox(height: 16),
      ],
    );
  }
}

// ─── Add-on Row ───────────────────────────────────────────────────────────────

class _AddOnRow extends StatelessWidget {
  final AddOn addOn;
  final int qty;
  final VoidCallback onIncrement;
  final VoidCallback? onDecrement;

  const _AddOnRow({
    required this.addOn,
    required this.qty,
    required this.onIncrement,
    this.onDecrement,
  });

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(addOn.name,
                    style: const TextStyle(
                        fontSize: 14, fontWeight: FontWeight.w500)),
                Text('+${formatIdr(addOn.price)}',
                    style: const TextStyle(
                        fontSize: 12, color: AppColors.subtle)),
              ],
            ),
          ),
          AppIconButton(
            icon: Icons.remove,
            variant: AppButtonVariant.outline,
            size: AppButtonSize.xs,
            onPressed: onDecrement,
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12),
            child: Text('$qty',
                style: const TextStyle(
                    fontSize: 15, fontWeight: FontWeight.w600)),
          ),
          AppIconButton(
            icon: Icons.add,
            variant: AppButtonVariant.primary,
            size: AppButtonSize.xs,
            onPressed: onIncrement,
          ),
        ],
      ),
    );
  }
}

class _SheetLabel extends StatelessWidget {
  final String text;
  const _SheetLabel(this.text);
  @override
  Widget build(BuildContext context) => Text(text,
      style: const TextStyle(
          fontSize: 14,
          fontWeight: FontWeight.w700,
          color: AppColors.onBackground));
}
