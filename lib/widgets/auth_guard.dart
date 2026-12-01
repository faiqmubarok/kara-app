import 'package:flutter/material.dart';
import '../providers/session_provider.dart';
import '../screens/login_screen.dart';

/// Membungkus screen yang butuh auth.
/// Jika belum login → redirect ke LoginScreen.
/// Jika sudah login → tampilkan [child].
///
/// Gunakan sebagai wrapper di dalam `routes`:
/// ```dart
/// '/categories': (context) => const AuthGuard(child: CategoriesScreen()),
/// ```
class AuthGuard extends StatelessWidget {
  final Widget child;

  const AuthGuard({super.key, required this.child});

  @override
  Widget build(BuildContext context) {
    final isLoggedIn = SessionScope.of(context).isLoggedIn;

    if (!isLoggedIn) {
      // Redirect ke login — pakai post-frame untuk menghindari error
      // "setState called during build".
      WidgetsBinding.instance.addPostFrameCallback((_) {
        Navigator.of(context).pushAndRemoveUntil(
          MaterialPageRoute(builder: (_) => const LoginScreen()),
          (_) => false,
        );
      });
      return const SizedBox.shrink();
    }

    return child;
  }
}
