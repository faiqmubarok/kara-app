import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../services/auth_service.dart';
import '../models/app_user.dart';
import '../providers/session_provider.dart';
import '../theme/app_theme.dart';
import '../widgets/kara_logo.dart';
import 'login_screen.dart';
import 'main_navigation.dart';

class SplashScreen extends StatefulWidget {
  const SplashScreen({super.key});

  @override
  State<SplashScreen> createState() => _SplashScreenState();
}

class _SplashScreenState extends State<SplashScreen> with SingleTickerProviderStateMixin {
  late final AnimationController _logoController;
  late final Timer _navigationTimer;
  bool _restoreFailed = false;

  @override
  void initState() {
    super.initState();
    _logoController = AnimationController(vsync: this, duration: const Duration(milliseconds: 700))
      ..forward();
    _navigationTimer = Timer(const Duration(milliseconds: 2600), _navigateToLogin);
    SystemChrome.setSystemUIOverlayStyle(
      const SystemUiOverlayStyle(
        statusBarColor: Colors.transparent,
        statusBarIconBrightness: Brightness.light,
        statusBarBrightness: Brightness.dark,
      ),
    );
  }

  Future<void> _navigateToLogin() async {
    // Coba restore session yang tersimpan di device.
    if (_restoreFailed) setState(() => _restoreFailed = false);
    final AppUser? user;
    try {
      user = await AuthService.restoreSession();
    } on LoginFailure {
      if (mounted) setState(() => _restoreFailed = true);
      return;
    }

    if (!mounted) return;

    if (user != null) {
      // Session valid — inject ke SessionScope lalu langsung ke main.
      SessionScope.of(context).setUser(user);
      Navigator.of(context).pushReplacement(
        PageRouteBuilder(
          transitionDuration: const Duration(milliseconds: 500),
          pageBuilder: (ctx, anim, secAnim) => const MainNavigation(),
          transitionsBuilder: (ctx, animation, secAnim, child) =>
              FadeTransition(opacity: animation, child: child),
        ),
      );
    } else {
      // Tidak ada session — ke halaman login.
      Navigator.of(context).pushReplacement(
        PageRouteBuilder(
          transitionDuration: const Duration(milliseconds: 500),
          pageBuilder: (ctx, anim, secAnim) => const LoginScreen(),
          transitionsBuilder: (ctx, animation, secAnim, child) =>
              FadeTransition(opacity: animation, child: child),
        ),
      );
    }
  }

  @override
  void dispose() {
    _navigationTimer.cancel();
    _logoController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (_restoreFailed) {
      return Scaffold(
        body: SafeArea(
          child: Center(
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(24),
              child: Column(
                children: [
                  const Text('Profil belum bisa dimuat. Periksa koneksi internet.'),
                  const SizedBox(height: 16),
                  ElevatedButton(onPressed: _navigateToLogin, child: const Text('Coba Lagi')),
                  TextButton(
                    onPressed: () => Navigator.pushReplacementNamed(context, '/login'),
                    child: const Text('Masuk ulang'),
                  ),
                ],
              ),
            ),
          ),
        ),
      );
    }
    final reveal = _logoController.drive(CurveTween(curve: Curves.easeOutCubic));
    return Scaffold(
      backgroundColor: AppColors.primary,
      body: SafeArea(
        child: Center(
          child: FadeTransition(
            opacity: reveal,
            child: ScaleTransition(
              scale: reveal.drive(Tween(begin: 0.92, end: 1.0)),
              child: KaraLogo(
                width: math.min(MediaQuery.sizeOf(context).shortestSide * 0.68, 284.0),
                color: AppColors.onPrimary,
              ),
            ),
          ),
        ),
      ),
    );
  }
}
