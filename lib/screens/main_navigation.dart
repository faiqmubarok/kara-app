import 'package:flutter/material.dart';

import '../models/app_user.dart';
import '../providers/session_provider.dart';
import '../theme/app_theme.dart';
import 'products/products_screen.dart';
import 'orders/orders_screen.dart';
import 'promos/promos_screen.dart';
import 'settings/settings_screen.dart';
import 'transactions/transactions_screen.dart';

class MainNavigation extends StatefulWidget {
  static const _transactionsIndex = 2;
  final int _initialIndex;

  const MainNavigation({super.key}) : _initialIndex = 0;
  const MainNavigation.transactions({super.key}) : _initialIndex = _transactionsIndex;

  @override
  State<MainNavigation> createState() => _MainNavigationState();
}

class _MainNavigationState extends State<MainNavigation> {
  late int _currentIndex = widget._initialIndex;

  // Kasir: Produk, Promo, Pesanan, Pengaturan
  static const List<Widget> _cashierScreens = [
    ProductsScreen(),
    PromosScreen(),
    OrdersScreen(),
    SettingsScreen(),
  ];

  // Admin/Owner: Produk, Promo, Transaksi, Pengaturan
  static const List<Widget> _adminScreens = [
    ProductsScreen(),
    PromosScreen(),
    TransactionsScreen(),
    SettingsScreen(),
  ];

  void _onTabTapped(int index) {
    setState(() {
      _currentIndex = index;
    });
  }

  @override
  Widget build(BuildContext context) {
    final user = SessionScope.of(context).user;
    final isAdmin = user?.role == UserRole.admin;
    final screens = isAdmin ? _adminScreens : _cashierScreens;

    return Scaffold(
      body: screens[_currentIndex],
      bottomNavigationBar: _BottomNavBar(
        currentIndex: _currentIndex,
        onTap: _onTabTapped,
        isAdmin: isAdmin,
      ),
    );
  }
}

// ─── Bottom Nav Bar ─────────────────────────────────

class _BottomNavBar extends StatelessWidget {
  final int currentIndex;
  final ValueChanged<int> onTap;
  final bool isAdmin;

  const _BottomNavBar({required this.currentIndex, required this.onTap, required this.isAdmin});

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      top: false,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 10),
          decoration: BoxDecoration(
            color: AppColors.primary,
            borderRadius: BorderRadius.circular(20),
            boxShadow: const [
              BoxShadow(color: Color(0x33000000), blurRadius: 20, offset: Offset(0, 8)),
            ],
          ),
          child: Row(
            children: [
              _NavItem(
                icon: Icons.grid_view_rounded,
                label: 'Produk',
                isSelected: currentIndex == 0,
                onTap: () => onTap(0),
              ),
              _NavItem(
                icon: Icons.local_offer_outlined,
                label: 'Promo',
                isSelected: currentIndex == 1,
                onTap: () => onTap(1),
              ),
              _NavItem(
                icon: Icons.receipt_long_outlined,
                label: isAdmin ? 'Transaksi' : 'Pesanan',
                isSelected: currentIndex == MainNavigation._transactionsIndex,
                onTap: () => onTap(MainNavigation._transactionsIndex),
              ),
              _NavItem(
                icon: Icons.settings_outlined,
                label: 'Pengaturan',
                isSelected: currentIndex == 3,
                onTap: () => onTap(3),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

// ─── Single Nav Item ─────────────────────────────────

class _NavItem extends StatelessWidget {
  final IconData icon;
  final String label;
  final bool isSelected;
  final VoidCallback onTap;

  const _NavItem({
    required this.icon,
    required this.label,
    required this.isSelected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final color = isSelected ? Colors.white : AppColors.subtle;

    return Expanded(
      child: GestureDetector(
        onTap: onTap,
        behavior: HitTestBehavior.opaque,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 180),
          curve: Curves.easeInOut,
          margin: const EdgeInsets.symmetric(horizontal: 4),
          padding: const EdgeInsets.symmetric(vertical: 8),
          decoration: BoxDecoration(
            color: Colors.transparent,
            borderRadius: BorderRadius.circular(14),
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(icon, size: 22, color: color),
              const SizedBox(height: 4),
              Text(
                label,
                style: TextStyle(
                  fontSize: 11,
                  fontWeight: isSelected ? FontWeight.w600 : FontWeight.w400,
                  color: color,
                ),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
            ],
          ),
        ),
      ),
    );
  }
}
