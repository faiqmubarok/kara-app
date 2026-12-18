import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'config/supabase_config.dart';
import 'providers/cart_provider.dart';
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
  try {
    await Supabase.initialize(url: SupabaseConfig.url, publishableKey: SupabaseConfig.anonKey);
  } catch (_) {
    runApp(
      MaterialApp(
        theme: AppTheme.light,
        home: Scaffold(
          body: Center(
            child: Padding(
              padding: const EdgeInsets.all(24),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Text('Aplikasi belum bisa dimulai. Periksa koneksi dan coba lagi.'),
                  const SizedBox(height: 16),
                  ElevatedButton(onPressed: main, child: const Text('Coba Lagi')),
                ],
              ),
            ),
          ),
        ),
      ),
    );
    return;
  }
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
  final _cart = CartProvider();

  @override
  void dispose() {
    _cart.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return SessionScope(
      notifier: _session,
      child: CartScope(
        notifier: _cart,
        child: MaterialApp(
          title: 'Kara Coffee',
          debugShowCheckedModeBanner: false,
          theme: AppTheme.light,
          localizationsDelegates: const [
            GlobalMaterialLocalizations.delegate,
            GlobalWidgetsLocalizations.delegate,
            GlobalCupertinoLocalizations.delegate,
          ],
          supportedLocales: const [Locale('id', 'ID'), Locale('en', 'US')],
          locale: const Locale('id', 'ID'),
          home: const SplashScreen(),
          routes: {
            '/login': (context) => const LoginScreen(),
            '/main': (context) => const AuthGuard(child: MainNavigation()),
            '/transactions': (context) => const AuthGuard(child: MainNavigation.transactions()),
            '/cart': (context) => const AuthGuard(child: CartScreen()),
            '/payment': (context) => const AuthGuard(child: PaymentScreen()),
            '/categories': (context) => const AuthGuard(child: CategoriesScreen()),
          },
        ),
      ),
    );
  }
}
