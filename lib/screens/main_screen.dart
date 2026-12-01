import 'package:material_ui/material_ui.dart';
import '../models/product.dart';
import '../models/cart_item.dart';
import 'products/products_screen.dart';
import 'cart/cart_screen.dart';
import 'orders/orders_screen.dart';
import 'settings/settings_screen.dart';

class MainScreen extends StatefulWidget {
  const MainScreen({super.key});

  @override
  State<MainScreen> createState() => _MainScreenState();
}

class _MainScreenState extends State<MainScreen> {
  int _currentIndex = 0;
  final List<CartItem> _cart = [];

  int get _cartCount => _cart.fold(0, (sum, item) => sum + item.quantity);

  void _addToCart(Product product) {
    setState(() {
      final idx = _cart.indexWhere((e) => e.product.id == product.id);
      if (idx >= 0) {
        _cart[idx].quantity++;
      } else {
        _cart.add(CartItem(product: product));
      }
    });
  }

  void _updateQuantity(String productId, int delta) {
    setState(() {
      final idx = _cart.indexWhere((e) => e.product.id == productId);
      if (idx < 0) return;
      _cart[idx].quantity += delta;
      if (_cart[idx].quantity <= 0) _cart.removeAt(idx);
    });
  }

  void _removeItem(String productId) {
    setState(() => _cart.removeWhere((e) => e.product.id == productId));
  }

  void _clearCart() {
    setState(() => _cart.clear());
  }

  void _setIndex(int i) => setState(() => _currentIndex = i);

  @override
  Widget build(BuildContext context) {
    final screens = [
      ProductsScreen(
        cart: _cart,
        onAddToCart: _addToCart,
        onNavigateToCart: () => _setIndex(1),
      ),
      CartScreen(
        cart: _cart,
        onUpdateQuantity: _updateQuantity,
        onRemoveItem: _removeItem,
        onClearCart: _clearCart,
      ),
      const OrdersScreen(),
      const SettingsScreen(),
    ];

    return Scaffold(
      body: IndexedStack(index: _currentIndex, children: screens),
      bottomNavigationBar: _buildBottomNav(),
    );
  }

  Widget _buildBottomNav() {
    const items = [
      _NavItem(
        icon: Icons.grid_view_rounded,
        outlinedIcon: Icons.grid_view_outlined,
        label: 'Products',
      ),
      _NavItem(
        icon: Icons.shopping_cart_rounded,
        outlinedIcon: Icons.shopping_cart_outlined,
        label: 'Cart',
      ),
      _NavItem(
        icon: Icons.receipt_long_rounded,
        outlinedIcon: Icons.receipt_long_outlined,
        label: 'Orders',
      ),
      _NavItem(
        icon: Icons.settings_rounded,
        outlinedIcon: Icons.settings_outlined,
        label: 'Settings',
      ),
    ];

    return Container(
      decoration: const BoxDecoration(
        color: Colors.white,
        border: Border(top: BorderSide(color: Color(0xFFE5E5EA), width: 0.5)),
      ),
      child: SafeArea(
        top: false,
        child: SizedBox(
          height: 56,
          child: Row(
            children: List.generate(items.length, (i) {
              final item = items[i];
              final isActive = i == _currentIndex;
              final showBadge = i == 1 && _cartCount > 0;

              return Expanded(
                child: GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTap: () => _setIndex(i),
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Stack(
                        clipBehavior: Clip.none,
                        children: [
                          Icon(
                            isActive ? item.icon : item.outlinedIcon,
                            size: 24,
                            color: isActive
                                ? const Color(0xFF1C1C1E)
                                : const Color(0xFF8E8E93),
                          ),
                          if (showBadge)
                            Positioned(
                              top: -5,
                              right: -8,
                              child: Container(
                                padding: const EdgeInsets.all(2),
                                constraints: const BoxConstraints(
                                  minWidth: 16,
                                  minHeight: 16,
                                ),
                                decoration: const BoxDecoration(
                                  color: Color(0xFFFF3B30),
                                  shape: BoxShape.circle,
                                ),
                                child: Text(
                                  _cartCount > 9 ? '9+' : '$_cartCount',
                                  style: const TextStyle(
                                    color: Colors.white,
                                    fontSize: 9,
                                    fontWeight: FontWeight.w700,
                                  ),
                                  textAlign: TextAlign.center,
                                ),
                              ),
                            ),
                        ],
                      ),
                      const SizedBox(height: 4),
                      Text(
                        item.label,
                        style: TextStyle(
                          fontSize: 10,
                          fontWeight:
                              isActive ? FontWeight.w600 : FontWeight.w400,
                          color: isActive
                              ? const Color(0xFF1C1C1E)
                              : const Color(0xFF8E8E93),
                        ),
                      ),
                    ],
                  ),
                ),
              );
            }),
          ),
        ),
      ),
    );
  }
}

class _NavItem {
  final IconData icon;
  final IconData outlinedIcon;
  final String label;

  const _NavItem({
    required this.icon,
    required this.outlinedIcon,
    required this.label,
  });
}

