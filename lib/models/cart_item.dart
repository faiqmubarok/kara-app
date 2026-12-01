import 'product.dart';

// ─── Selected Add-on ──────────────────────────────────────────────────────────

class SelectedAddOn {
  final AddOn addOn;
  int quantity;

  SelectedAddOn({required this.addOn, this.quantity = 1});

  double get subtotal => addOn.price * quantity;
}

// ─── Cart Item ────────────────────────────────────────────────────────────────

class CartItem {
  final Product product;
  int quantity;

  /// Key: variantGroupId, Value: chosen VariantOption
  final Map<String, VariantOption> selectedVariants;

  /// Add-ons the customer picked, with quantity per add-on
  final List<SelectedAddOn> selectedAddOns;

  CartItem({
    required this.product,
    required this.quantity,
    Map<String, VariantOption>? selectedVariants,
    List<SelectedAddOn>? selectedAddOns,
  })  : selectedVariants = selectedVariants ?? {},
        selectedAddOns = selectedAddOns ?? [];

  /// Base product price + variant extra + add-ons, multiplied by quantity
  double get subtotal {
    double base = product.price;
    for (final v in selectedVariants.values) {
      base += v.extraPrice;
    }
    final addOnTotal =
        selectedAddOns.fold<double>(0, (s, a) => s + a.subtotal);
    return (base * quantity) + addOnTotal;
  }

  /// Short summary for cart display, e.g. "Medium · Extra Keju"
  String get variantSummary {
    final parts = <String>[];
    for (final v in selectedVariants.values) {
      parts.add(v.name);
    }
    for (final a in selectedAddOns) {
      final qty = a.quantity > 1 ? ' ×${a.quantity}' : '';
      parts.add('${a.addOn.name}$qty');
    }
    return parts.join(' · ');
  }
}
