import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../../services/auth_service.dart';
import '../../theme/app_theme.dart';
import '../../widgets/app_button.dart';
import '../../widgets/app_text_field.dart';

class ChangePasswordScreen extends StatefulWidget {
  const ChangePasswordScreen({super.key});

  @override
  State<ChangePasswordScreen> createState() => _ChangePasswordScreenState();
}

class _ChangePasswordScreenState extends State<ChangePasswordScreen> {
  final _currentCtrl = TextEditingController();
  final _newCtrl = TextEditingController();
  final _confirmCtrl = TextEditingController();

  bool _obscureCurrent = true;
  bool _obscureNew = true;
  bool _obscureConfirm = true;
  bool _saving = false;

  String? _currentError;
  String? _newError;
  String? _confirmError;

  @override
  void dispose() {
    _currentCtrl.dispose();
    _newCtrl.dispose();
    _confirmCtrl.dispose();
    super.dispose();
  }

  bool _validate() {
    String? cErr, nErr, cfErr;

    if (_currentCtrl.text.isEmpty) {
      cErr = 'Password saat ini tidak boleh kosong';
    }
    if (_newCtrl.text.length < 8) {
      nErr = 'Password baru minimal 8 karakter';
    }
    if (_confirmCtrl.text != _newCtrl.text) {
      cfErr = 'Konfirmasi password tidak cocok';
    }
    if (_newCtrl.text == _currentCtrl.text) {
      nErr = 'Password baru tidak boleh sama dengan yang lama';
    }

    setState(() {
      _currentError = cErr;
      _newError = nErr;
      _confirmError = cfErr;
    });

    return cErr == null && nErr == null && cfErr == null;
  }

  Future<void> _save() async {
    FocusScope.of(context).unfocus();
    if (!_validate()) return;

    setState(() => _saving = true);
    try {
      // Verifikasi password lama dengan re-login
      await AuthService.verifyCurrentPassword(_currentCtrl.text);
      // Ganti password
      await AuthService.updatePassword(_newCtrl.text);

      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Password berhasil diubah'),
          behavior: SnackBarBehavior.floating,
        ),
      );
      Navigator.pop(context);
    } on AuthException catch (e) {
      if (!mounted) return;
      // Supabase lempar error jika password lama salah
      setState(() => _currentError = e.message);
    } catch (_) {
      if (!mounted) return;
      _showError('Gagal mengubah password');
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  void _showError(String msg) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(msg),
        backgroundColor: const Color(0xFFB91C1C),
        behavior: SnackBarBehavior.floating,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(
        backgroundColor: AppColors.background,
        elevation: 0,
        surfaceTintColor: Colors.transparent,
        leading: IconButton(
          onPressed: () => Navigator.pop(context),
          icon: const Icon(Icons.arrow_back_ios_new_rounded,
              color: AppColors.primary, size: 20),
        ),
        title: const Text('Ubah Password',
            style: TextStyle(
                color: AppColors.primary,
                fontSize: 17,
                fontWeight: FontWeight.w600)),
        centerTitle: true,
      ),
      body: Column(
        children: [
          Expanded(
            child: SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(20, 24, 20, 20),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  _PasswordField(
                    label: 'Password Saat Ini',
                    controller: _currentCtrl,
                    obscure: _obscureCurrent,
                    error: _currentError,
                    onToggle: () =>
                        setState(() => _obscureCurrent = !_obscureCurrent),
                    onChanged: (_) {
                      if (_currentError != null)
                        setState(() => _currentError = null);
                    },
                    textInputAction: TextInputAction.next,
                  ),
                  const SizedBox(height: 20),
                  _PasswordField(
                    label: 'Password Baru',
                    controller: _newCtrl,
                    obscure: _obscureNew,
                    error: _newError,
                    onToggle: () =>
                        setState(() => _obscureNew = !_obscureNew),
                    onChanged: (_) {
                      if (_newError != null)
                        setState(() => _newError = null);
                    },
                    textInputAction: TextInputAction.next,
                  ),
                  const SizedBox(height: 20),
                  _PasswordField(
                    label: 'Konfirmasi Password Baru',
                    controller: _confirmCtrl,
                    obscure: _obscureConfirm,
                    error: _confirmError,
                    onToggle: () =>
                        setState(() => _obscureConfirm = !_obscureConfirm),
                    onChanged: (_) {
                      if (_confirmError != null)
                        setState(() => _confirmError = null);
                    },
                    textInputAction: TextInputAction.done,
                    onSubmitted: (_) => _save(),
                  ),
                ],
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 0, 20, 24),
            child: AppButton(
              label: 'Ubah Password',
              isLoading: _saving,
              onPressed: _saving ? null : _save,
            ),
          ),
        ],
      ),
    );
  }
}

// ─── Password Field ───────────────────────────────────────────────────────────

class _PasswordField extends StatelessWidget {
  final String label;
  final TextEditingController controller;
  final bool obscure;
  final String? error;
  final VoidCallback onToggle;
  final ValueChanged<String>? onChanged;
  final TextInputAction textInputAction;
  final ValueChanged<String>? onSubmitted;

  const _PasswordField({
    required this.label,
    required this.controller,
    required this.obscure,
    required this.onToggle,
    this.error,
    this.onChanged,
    this.textInputAction = TextInputAction.next,
    this.onSubmitted,
  });

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        AppTextField(
          label: label,
          hint: '••••••••',
          controller: controller,
          obscureText: obscure,
          textInputAction: textInputAction,
          prefixIcon: const Icon(Icons.lock_outline_rounded,
              size: 20, color: AppColors.subtle),
          suffixIcon: GestureDetector(
            onTap: onToggle,
            child: Icon(
              obscure
                  ? Icons.visibility_off_outlined
                  : Icons.visibility_outlined,
              size: 20,
              color: AppColors.subtle,
            ),
          ),
          onChanged: onChanged,
          onSubmitted: onSubmitted,
        ),
        if (error != null)
          Padding(
            padding: const EdgeInsets.only(top: 6, left: 4),
            child: Text(
              error!,
              style: const TextStyle(
                  fontSize: 12,
                  color: Color(0xFFB91C1C),
                  fontWeight: FontWeight.w400),
            ),
          ),
      ],
    );
  }
}
