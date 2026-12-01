import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'config/supabase_config.dart';
import 'providers/session_provider.dart';
import 'theme/app_theme.dart';
import 'screens/splash_screen.dart';
import 'screens/login_screen.dart';
import 'screens/main_navigation.dart';
import 'screens/cart/cart_screen.dart';
import 'screens/payment/payment_screen.dart';
import 'screens/categories/categories_screen.dart';
import 'widgets/auth_guard.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  // Inisialisasi Supabase.
  // supabase_flutter otomatis menyimpan + me-refresh session
  // menggunakan secure storage, jadi login sekali bisa stay logged in.
  await Supabase.initialize(
    url: SupabaseConfig.url,
    anonKey: SupabaseConfig.anonKey,
  );

  SystemChrome.setPreferredOrientations([
    DeviceOrientation.portraitUp,
    DeviceOrientation.portraitDown,
  ]);

  runApp(const KaraApp());
}

class KaraApp extends StatefulWidget {
  const KaraApp({super.key});

  @override
  State<KaraApp> createState() => _KaraAppState();
}

class _KaraAppState extends State<KaraApp> {
  final _session = SessionNotifier();

  @override
  Widget build(BuildContext context) {
    return SessionScope(
      notifier: _session,
      child: MaterialApp(
        title: 'Kara Coffee',
        debugShowCheckedModeBanner: false,
        theme: AppTheme.light,
        home: const SplashScreen(),
        routes: {
          '/login': (context) => const LoginScreen(),
          '/main': (context) =>
              const AuthGuard(child: MainNavigation()),
          '/cart': (context) =>
              const AuthGuard(child: CartScreen()),
          '/payment': (context) =>
              const AuthGuard(child: PaymentScreen()),
          '/categories': (context) =>
              const AuthGuard(child: CategoriesScreen()),
        },
      ),
    );
  }
}
