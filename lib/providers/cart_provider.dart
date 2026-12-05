import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';

import '../models/cart_item.dart';

class CartProvider extends ChangeNotifier {
  final List<CartItem> _items = [];

  List<CartItem> get items => List.unmodifiable(_items);

  int get itemCount => _items.fold(0, (s, e) => s + e.quantity);

  double get subtotal => _items.fold(0, (s, e) => s + e.subtotal);

  bool get isEmpty => _items.isEmpty;

  // ── Add ───────────────────────────────────────────────────────────────────

  void add(CartItem item) {
    // Merge jika produk + variant summary sama
    final existing = _items.indexWhere(
      (c) => c.product.id == item.product.id && c.variantSummary == item.variantSummary,
    );

    if (existing != -1) {
      _items[existing].quantity += item.quantity;
    } else {
      _items.add(item);
    }
    notifyListeners();
  }

  // ── Update qty ────────────────────────────────────────────────────────────

  void updateQuantity(int index, int delta) {
    final newQty = _items[index].quantity + delta;
    if (newQty > 0) {
      _items[index].quantity = newQty;
    } else {
      _items.removeAt(index);
    }
    notifyListeners();
  }

  // ── Remove ────────────────────────────────────────────────────────────────

  void remove(int index) {
    _items.removeAt(index);
    notifyListeners();
  }

  void clear() {
    _items.clear();
    notifyListeners();
  }
}

// ─── CartScope ────────────────────────────────────────────────────────────────

/// InheritedWidget wrapper — akses cart dari mana saja.
///
/// ```dart
/// CartScope.of(context).add(item);
/// CartScope.of(context).itemCount;
/// ```
class CartScope extends InheritedNotifier<CartProvider> {
  const CartScope({super.key, required CartProvider notifier, required super.child})
    : super(notifier: notifier);

  static CartProvider of(BuildContext context) {
    final scope = context.dependOnInheritedWidgetOfExactType<CartScope>();
    assert(scope != null, 'CartScope not found in widget tree');
    return scope!.notifier!;
  }
}
