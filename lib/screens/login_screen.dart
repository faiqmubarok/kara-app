import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../services/auth_service.dart';
import '../providers/session_provider.dart';
import '../theme/app_theme.dart';
import '../widgets/app_button.dart';
import '../widgets/app_text_field.dart';
import '../widgets/kara_logo.dart';
import 'main_navigation.dart';

class LoginScreen extends StatefulWidget {
  const LoginScreen({super.key});

  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen> with SingleTickerProviderStateMixin {
  final _identifierCtrl = TextEditingController();
  final _passwordCtrl = TextEditingController();
  final _identifierFocus = FocusNode();
  final _passwordFocus = FocusNode();

  bool get _useUsername => AuthService.useUsername;
  String get _identifierLabel => _useUsername ? 'Username' : 'Email';

  bool _obscurePassword = true;
  bool _isLoading = false;

  String? _identifierError;
  String? _passwordError;

  late final AnimationController _animCtrl;
  late final Animation<double> _fadeAnim;
  late final Animation<Offset> _slideAnim;

  @override
  void initState() {
    super.initState();
    _animCtrl = AnimationController(vsync: this, duration: const Duration(milliseconds: 600));
    _fadeAnim = CurvedAnimation(parent: _animCtrl, curve: Curves.easeOut);
    _slideAnim = Tween<Offset>(
      begin: const Offset(0, 0.08),
      end: Offset.zero,
    ).animate(CurvedAnimation(parent: _animCtrl, curve: Curves.easeOut));

    Future.delayed(const Duration(milliseconds: 100), () {
      if (mounted) _animCtrl.forward();
    });

    SystemChrome.setSystemUIOverlayStyle(
      const SystemUiOverlayStyle(
        statusBarColor: Colors.transparent,
        statusBarIconBrightness: Brightness.dark,
        statusBarBrightness: Brightness.light,
      ),
    );
  }

  @override
  void dispose() {
    _animCtrl.dispose();
    _identifierCtrl.dispose();
    _passwordCtrl.dispose();
    _identifierFocus.dispose();
    _passwordFocus.dispose();
    super.dispose();
  }

  // ── Validation ────────────────────────────────────────────────────────────

  bool _validate() {
    final identifier = _identifierCtrl.text.trim();
    final passwordVal = _passwordCtrl.text;
    String? identifierError, passwordError;

    if (identifier.isEmpty) {
      identifierError = '$_identifierLabel wajib diisi';
    } else if (_useUsername) {
      if (!RegExp(r'^[a-zA-Z][a-zA-Z0-9_]{2,23}$').hasMatch(identifier)) {
        identifierError = 'Gunakan 3–24 huruf, angka, atau garis bawah. Awali dengan huruf.';
      }
    } else if (!RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$').hasMatch(identifier)) {
      identifierError = 'Format email tidak valid';
    }

    if (passwordVal.isEmpty) {
      passwordError = 'Password wajib diisi';
    } else if (passwordVal.length < 6) {
      passwordError = 'Password minimal 6 karakter';
    }

    setState(() {
      _identifierError = identifierError;
      _passwordError = passwordError;
    });

    return identifierError == null && passwordError == null;
  }

  // ── Login ─────────────────────────────────────────────────────────────────

  Future<void> _onLogin() async {
    if (_isLoading) return;
    FocusScope.of(context).unfocus();
    if (!_validate()) return;

    setState(() => _isLoading = true);

    try {
      final user = await AuthService.signIn(
        identifier: _identifierCtrl.text,
        password: _passwordCtrl.text,
      );

      if (!mounted) return;

      SessionScope.of(context).setUser(user);

      Navigator.of(context).pushReplacement(
        PageRouteBuilder(
          transitionDuration: const Duration(milliseconds: 400),
          pageBuilder: (_, anim, _) => const MainNavigation(),
          transitionsBuilder: (_, anim, _, child) => FadeTransition(opacity: anim, child: child),
        ),
      );
    } on LoginFailure catch (failure) {
      if (!mounted) return;
      _showError(switch (failure) {
        LoginFailure.invalidCredentials => '$_identifierLabel atau password salah.',
        LoginFailure.rateLimited => 'Terlalu banyak percobaan. Coba lagi nanti.',
        LoginFailure.network => 'Koneksi terputus atau terlalu lambat. Periksa internet dan coba lagi.',
        LoginFailure.unavailable => 'Tidak dapat masuk saat ini. Silakan coba lagi.',
      });
    } catch (_) {
      if (!mounted) return;
      _showError('Tidak dapat masuk saat ini. Silakan coba lagi.');
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  void _showError(String message) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Row(
          children: [
            const Icon(Icons.error_outline, color: Colors.white, size: 18),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                message,
                style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w500),
              ),
            ),
          ],
        ),
        backgroundColor: const Color(0xFFB91C1C),
        behavior: SnackBarBehavior.floating,
        margin: const EdgeInsets.all(16),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
        duration: const Duration(seconds: 4),
      ),
    );
  }

  // ── Build ─────────────────────────────────────────────────────────────────

  @override
  Widget build(BuildContext context) {
    final compact = MediaQuery.sizeOf(context).height < 700;

    return Scaffold(
      backgroundColor: AppColors.background,
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            physics: const BouncingScrollPhysics(),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 480),
              child: Padding(
                padding: EdgeInsets.symmetric(horizontal: 28, vertical: compact ? 20 : 32),
                child: FadeTransition(
                  opacity: _fadeAnim,
                  child: SlideTransition(
                    position: _slideAnim,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Center(child: KaraLogo(width: compact ? 152 : 192)),
                        SizedBox(height: compact ? 24 : 40),
                        _buildHeader(),
                        SizedBox(height: compact ? 20 : 28),
                        AutofillGroup(
                          child: Column(
                            children: [
                              _buildIdentifierField(),
                              const SizedBox(height: 16),
                              _buildPasswordField(),
                            ],
                          ),
                        ),
                        const SizedBox(height: 10),
                        _buildForgotPassword(),
                        SizedBox(height: compact ? 20 : 32),
                        _buildLoginButton(),
                        SizedBox(height: compact ? 28 : 48),
                        _buildFooter(compact: compact),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildHeader() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text(
          'Masuk ke akun',
          style: TextStyle(
            color: AppColors.primary,
            fontSize: 30,
            fontWeight: FontWeight.w700,
            letterSpacing: -1.0,
            height: 1.2,
          ),
        ),
        const SizedBox(height: 8),
        const Text(
          'Gunakan akun kasir dari manajer.',
          style: TextStyle(color: AppColors.primaryLight, fontSize: 14, height: 1.5),
        ),
      ],
    );
  }

  Widget _buildIdentifierField() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        AppTextField(
          label: _identifierLabel,
          hint: _useUsername ? 'Masukkan username' : 'contoh@email.com',
          controller: _identifierCtrl,
          focusNode: _identifierFocus,
          keyboardType: _useUsername ? TextInputType.text : TextInputType.emailAddress,
          autofillHints: [_useUsername ? AutofillHints.username : AutofillHints.email],
          autocorrect: false,
          enableSuggestions: false,
          textInputAction: TextInputAction.next,
          prefixIcon: Icon(
            _useUsername ? Icons.person_outline_rounded : Icons.email_outlined,
            size: 20,
            color: AppColors.subtle,
          ),
          onSubmitted: (_) => FocusScope.of(context).requestFocus(_passwordFocus),
          onChanged: (_) {
            if (_identifierError != null) setState(() => _identifierError = null);
          },
        ),
        if (_identifierError != null) _errorText(_identifierError!),
      ],
    );
  }

  Widget _buildPasswordField() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        AppTextField(
          label: 'Password',
          hint: 'Masukkan password',
          controller: _passwordCtrl,
          focusNode: _passwordFocus,
          obscureText: _obscurePassword,
          autofillHints: const [AutofillHints.password],
          autocorrect: false,
          enableSuggestions: false,
          textInputAction: TextInputAction.done,
          prefixIcon: const Icon(Icons.lock_outline_rounded, size: 20, color: AppColors.subtle),
          suffixIcon: IconButton(
            tooltip: _obscurePassword ? 'Tampilkan password' : 'Sembunyikan password',
            onPressed: () => setState(() => _obscurePassword = !_obscurePassword),
            icon: Icon(
              _obscurePassword ? Icons.visibility_off_outlined : Icons.visibility_outlined,
              size: 20,
              color: AppColors.subtle,
            ),
          ),
          onSubmitted: (_) => _onLogin(),
          onChanged: (_) {
            if (_passwordError != null) setState(() => _passwordError = null);
          },
        ),
        if (_passwordError != null) _errorText(_passwordError!),
      ],
    );
  }

  Widget _errorText(String msg) => Padding(
    padding: const EdgeInsets.only(top: 6, left: 4),
    child: Text(
      msg,
      style: const TextStyle(fontSize: 12, color: Color(0xFFB91C1C), fontWeight: FontWeight.w400),
    ),
  );

  Widget _buildForgotPassword() {
    return Align(
      alignment: Alignment.centerRight,
      child: TextButton(
        onPressed: () {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: const Text('Hubungi manager untuk reset password.'),
              backgroundColor: AppColors.primaryLight,
              behavior: SnackBarBehavior.floating,
              margin: const EdgeInsets.all(16),
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
            ),
          );
        },
        style: TextButton.styleFrom(
          padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 4),
          minimumSize: Size.zero,
          tapTargetSize: MaterialTapTargetSize.shrinkWrap,
        ),
        child: const Text(
          'Lupa password?',
          style: TextStyle(color: AppColors.subtle, fontSize: 13, fontWeight: FontWeight.w500),
        ),
      ),
    );
  }

  Widget _buildLoginButton() {
    return AppButton(
      label: 'Masuk',
      size: AppButtonSize.lg,
      isLoading: _isLoading,
      onPressed: _isLoading ? null : _onLogin,
    );
  }

  Widget _buildFooter({required bool compact}) {
    return Center(
      child: Column(
        children: [
          if (!compact) ...[
            Container(width: 40, height: 1, color: AppColors.border),
            const SizedBox(height: 20),
          ],
          const Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(Icons.shield_outlined, size: 13, color: AppColors.subtle),
              SizedBox(width: 6),
              Flexible(
                child: Text(
                  'Kara Coffee POS v1.0.0',
                  textAlign: TextAlign.center,
                  style: TextStyle(color: AppColors.subtle, fontSize: 12, letterSpacing: 0.3),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
