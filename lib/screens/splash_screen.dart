import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../services/auth_service.dart';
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
    final user = await AuthService.restoreSession();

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
