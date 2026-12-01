import 'package:flutter/material.dart';
import '../../models/cart_item.dart';
import '../../models/product.dart';
import '../../theme/app_theme.dart';
import '../../widgets/app_button.dart';
import '../../widgets/product_item_card.dart';

class CartScreen extends StatefulWidget {
  const CartScreen({super.key});

  @override
  State<CartScreen> createState() => _CartScreenState();
}

class _CartScreenState extends State<CartScreen> {
  String _promoCode = '';

  List<CartItem> _items = [
    CartItem(
      product: Product(
        id: '1',
        name: 'Beef Burger',
        description: 'Daging sapi panggang dengan saus spesial chef',
        price: 65000,
        emoji: '🍔',
      ),
      quantity: 2,
      selectedVariants: {
        'vg1': VariantOption(id: 'vo2', name: 'Large', extraPrice: 10000),
      },
      selectedAddOns: [
        SelectedAddOn(
          addOn: AddOn(id: 'ao1', name: 'Extra Keju', price: 8000),
          quantity: 1,
        ),
      ],
    ),
    CartItem(
      product: Product(
        id: '3',
        name: 'Latte',
        description: 'Espresso dengan susu segar yang dikukus',
        price: 32000,
        emoji: '☕',
      ),
      quantity: 1,
      selectedVariants: {
        'vg2': VariantOption(id: 'vo4', name: 'Iced', extraPrice: 3000),
        'vg3': VariantOption(id: 'vo6', name: 'Medium', extraPrice: 5000),
      },
    ),
    CartItem(
      product: Product(
        id: '4',
        name: 'Cheesecake',
        description: 'Cheesecake lembut dengan saus berry',
        price: 42000,
        emoji: '🍰',
      ),
      quantity: 1,
    ),
  ];

  double get _subtotal => _items.fold(0, (s, e) => s + e.subtotal);
  double get _tax => _subtotal * 0.1;
  double get _discount => _promoCode.isNotEmpty ? 5000 : 0;
  double get _total => _subtotal + _tax - _discount;

  void _updateQty(int index, int delta) {
    setState(() {
      final newQty = _items[index].quantity + delta;
      if (newQty > 0) {
        _items[index].quantity = newQty;
      } else {
        _items.removeAt(index);
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(
        backgroundColor: AppColors.background,
        elevation: 0,
        surfaceTintColor: Colors.transparent,
        leading: IconButton(
          onPressed: () => Navigator.pop(context),
          icon: const Icon(Icons.arrow_back_ios_new_rounded,
              color: AppColors.primary, size: 20),
        ),
        title: Column(
          children: [
            const Text(
              'Keranjang',
              style: TextStyle(
                  color: AppColors.primary,
                  fontSize: 17,
                  fontWeight: FontWeight.w600),
            ),
            Text(
              '${_items.length} item',
              style: const TextStyle(
                  color: AppColors.subtle,
                  fontSize: 12,
                  fontWeight: FontWeight.normal),
            ),
          ],
        ),
        centerTitle: true,
        actions: [
          IconButton(
            onPressed: () => setState(() => _items.clear()),
            icon: const Icon(Icons.delete_outline_rounded,
                color: Colors.red, size: 22),
          ),
        ],
      ),
      body: _items.isEmpty ? _buildEmpty() : _buildContent(),
    );
  }

  Widget _buildEmpty() {
    return const Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(Icons.shopping_cart_outlined, size: 72, color: AppColors.border),
          SizedBox(height: 16),
          Text(
            'Keranjang kosong',
            style: TextStyle(
                fontSize: 17,
                color: AppColors.subtle,
                fontWeight: FontWeight.w500),
          ),
        ],
      ),
    );
  }

  Widget _buildContent() {
    return Column(
      children: [
        // ── Item list ────────────────────────────────────────────────
        Expanded(
          child: ListView.builder(
            padding: const EdgeInsets.fromLTRB(20, 8, 20, 8),
            itemCount: _items.length,
            itemBuilder: (_, i) {
              final item = _items[i];
              final summary = item.variantSummary;
              return ProductItemCard(
                product: item.product,
                subtitle: summary.isNotEmpty
                    ? summary
                    : '${item.quantity} × ${formatIdr(item.product.price)}',
                showStock: false,
                trailing: _QtyControl(
                  quantity: item.quantity,
                  onDecrement: () => _updateQty(i, -1),
                  onIncrement: () => _updateQty(i, 1),
                ),
              );
            },
          ),
        ),

        // ── Summary card ─────────────────────────────────────────────
        Container(
          margin: const EdgeInsets.fromLTRB(20, 0, 20, 0),
          padding: const EdgeInsets.all(18),
          decoration: BoxDecoration(
            color: AppColors.card,
            borderRadius: BorderRadius.circular(20),
            border: Border.all(color: AppColors.border),
          ),
          child: Column(
            children: [
              // Promo input
              TextField(
                decoration: InputDecoration(
                  hintText: 'Masukkan kode promo',
                  prefixIcon: const Icon(
                      Icons.confirmation_number_outlined,
                      color: AppColors.subtle,
                      size: 20),
                  suffixIcon: const Icon(Icons.arrow_forward_ios_rounded,
                      color: AppColors.subtle, size: 16),
                  filled: true,
                  fillColor: AppColors.background,
                  contentPadding: const EdgeInsets.symmetric(vertical: 14),
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(12),
                    borderSide:
                        const BorderSide(color: AppColors.border),
                  ),
                  enabledBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(12),
                    borderSide:
                        const BorderSide(color: AppColors.border),
                  ),
                  focusedBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(12),
                    borderSide: const BorderSide(
                        color: AppColors.primary, width: 1.5),
                  ),
                ),
                onChanged: (v) => setState(() => _promoCode = v),
              ),

              const SizedBox(height: 16),
              const Divider(height: 1),
              const SizedBox(height: 14),

              _PriceRow(label: 'Subtotal', value: _subtotal),
              const SizedBox(height: 6),
              _PriceRow(label: 'Pajak (10%)', value: _tax),
              if (_discount > 0) ...[
                const SizedBox(height: 6),
                _PriceRow(
                    label: 'Diskon', value: -_discount, isDiscount: true),
              ],

              const SizedBox(height: 14),
              const Divider(height: 1),
              const SizedBox(height: 14),

              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  const Text('Total',
                      style: TextStyle(
                          fontSize: 16, fontWeight: FontWeight.bold)),
                  Text(
                    formatIdr(_total),
                    style: const TextStyle(
                        fontSize: 20, fontWeight: FontWeight.bold),
                  ),
                ],
              ),
            ],
          ),
        ),

        // ── CTA ──────────────────────────────────────────────────────
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 16, 20, 20),
          child: AppButton(
            label: 'Lanjut ke Pembayaran',
            prefixIcon: Icons.credit_card_rounded,
            onPressed: () => Navigator.pushNamed(context, '/payment'),
          ),
        ),
      ],
    );
  }
}

// ─── Quantity Control ─────────────────────────────────────────────────────────
// Uses AppIconButton so style stays in sync with the design system.

class _QtyControl extends StatelessWidget {
  final int quantity;
  final VoidCallback onDecrement;
  final VoidCallback onIncrement;

  const _QtyControl({
    required this.quantity,
    required this.onDecrement,
    required this.onIncrement,
  });

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        AppIconButton(
          icon: Icons.remove,
          variant: AppButtonVariant.outline,
          size: AppButtonSize.xs,
          onPressed: onDecrement,
        ),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 10),
          child: Text(
            '$quantity',
            style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w600),
          ),
        ),
        AppIconButton(
          icon: Icons.add,
          variant: AppButtonVariant.primary,
          size: AppButtonSize.xs,
          onPressed: onIncrement,
        ),
      ],
    );
  }
}

// ─── Price Row ────────────────────────────────────────────────────────────────

class _PriceRow extends StatelessWidget {
  final String label;
  final double value;
  final bool isDiscount;

  const _PriceRow(
      {required this.label, required this.value, this.isDiscount = false});

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Text(label,
            style:
                const TextStyle(fontSize: 13, color: AppColors.subtle)),
        Text(
          isDiscount
              ? '-${formatIdr(value.abs())}'
              : formatIdr(value),
          style: TextStyle(
            fontSize: 13,
            fontWeight: FontWeight.w500,
            color: isDiscount ? Colors.green[700] : AppColors.onBackground,
          ),
        ),
      ],
    );
  }
}
