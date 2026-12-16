import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../../models/app_user.dart';
import '../../providers/session_provider.dart';
import '../../services/auth_service.dart';
import '../../theme/app_theme.dart';
import '../../widgets/app_button.dart';
import '../../widgets/app_text_field.dart';

class ProfileScreen extends StatefulWidget {
  const ProfileScreen({super.key});

  @override
  State<ProfileScreen> createState() => _ProfileScreenState();
}

class _ProfileScreenState extends State<ProfileScreen> {
  final _usernameCtrl = TextEditingController();
  final _emailCtrl = TextEditingController();
  final _nameCtrl = TextEditingController();
  final _phoneCtrl = TextEditingController();

  bool _saving = false;
  bool _uploadingAvatar = false;
  bool _changed = false;

  String _originalName = '';
  String _originalPhone = '';

  bool _initialized = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final user = SessionScope.userOf(context);
    _usernameCtrl.text = user?.username ?? '';
    _emailCtrl.text = user?.email ?? '';
    if (!_initialized) {
      _initialized = true;
      _originalName = user?.displayName ?? '';
      _originalPhone = user?.phone ?? '';
      _nameCtrl.text = _originalName;
      _phoneCtrl.text = _originalPhone;

      void checkChanged() {
        final diff = _nameCtrl.text.trim() != _originalName ||
            _phoneCtrl.text.trim() != _originalPhone;
        if (diff != _changed) setState(() => _changed = diff);
      }

      _nameCtrl.addListener(checkChanged);
      _phoneCtrl.addListener(checkChanged);
    }
  }

  @override
  void dispose() {
    _usernameCtrl.dispose();
    _emailCtrl.dispose();
    _nameCtrl.dispose();
    _phoneCtrl.dispose();
    super.dispose();
  }

  // ── Pick & upload avatar ──────────────────────────────────────────────────

  Future<void> _pickAvatar() async {
    final picker = ImagePicker();
    final file = await picker.pickImage(
      source: ImageSource.gallery,
      maxWidth: 512,
      maxHeight: 512,
      imageQuality: 85,
    );
    if (file == null || !mounted) return;

    setState(() => _uploadingAvatar = true);
    try {
      final bytes = await file.readAsBytes();
      final ext = file.path.split('.').last.toLowerCase();
      final safeExt = (ext == 'png') ? 'png' : 'jpg';

      final updatedUser =
          await AuthService.uploadAvatarBytes(bytes, safeExt);
      if (!mounted) return;
      SessionScope.of(context).setUser(updatedUser);
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Foto profil berhasil diperbarui'),
          behavior: SnackBarBehavior.floating,
        ),
      );
    } on AuthException catch (e) {
      if (!mounted) return;
      _showError(e.message);
    } catch (_) {
      if (!mounted) return;
      _showError('Gagal mengunggah foto');
    } finally {
      if (mounted) setState(() => _uploadingAvatar = false);
    }
  }

  // ── Save profile ──────────────────────────────────────────────────────────

  Future<void> _save() async {
    if (!_changed) return;
    setState(() => _saving = true);
    try {
      final updatedUser = await AuthService.updateProfile(
        displayName: _nameCtrl.text.trim(),
        phone: _phoneCtrl.text.trim(),
      );
      if (!mounted) return;
      SessionScope.of(context).setUser(updatedUser);
      // Update original values
      _originalName = _nameCtrl.text.trim();
      _originalPhone = _phoneCtrl.text.trim();
      setState(() => _changed = false);
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Profil berhasil diperbarui'),
          behavior: SnackBarBehavior.floating,
        ),
      );
      Navigator.pop(context);
    } on AuthException catch (e) {
      if (!mounted) return;
      _showError(e.message);
    } catch (_) {
      if (!mounted) return;
      _showError('Gagal memperbarui profil');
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

  // ── Build ─────────────────────────────────────────────────────────────────

  @override
  Widget build(BuildContext context) {
    final user = SessionScope.userOf(context);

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
        title: const Text('Profil',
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
                  // ── Avatar ─────────────────────────────────────────
                  Center(
                    child: GestureDetector(
                      onTap: _uploadingAvatar ? null : _pickAvatar,
                      child: Stack(
                        children: [
                          AvatarWidget(
                            user: user,
                            size: 90,
                            loading: _uploadingAvatar,
                          ),
                          Positioned(
                            right: 0,
                            bottom: 0,
                            child: Container(
                              width: 28,
                              height: 28,
                              decoration: BoxDecoration(
                                color: AppColors.primary,
                                shape: BoxShape.circle,
                                border: Border.all(
                                    color: AppColors.background, width: 2),
                              ),
                              child: const Icon(
                                Icons.camera_alt_outlined,
                                color: Colors.white,
                                size: 14,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(height: 6),
                  Center(
                    child: Text(
                      user?.role.label ?? '',
                      style: const TextStyle(
                          fontSize: 13, color: AppColors.subtle),
                    ),
                  ),

                  const SizedBox(height: 32),

                  // ── Fields ─────────────────────────────────────────
                  if (AuthService.useUsername) ...[
                    AppTextField(
                      label: 'Username',
                      hint: 'Belum ditetapkan',
                      controller: _usernameCtrl,
                      readOnly: true,
                      suffixIcon: const Icon(Icons.lock_outline,
                          size: 16, color: AppColors.subtle),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      user?.username == null
                          ? 'Hubungi manajer untuk menetapkan username.'
                          : 'Username tidak dapat diubah.',
                      style: const TextStyle(fontSize: 13, color: AppColors.primaryLight),
                    ),
                    const SizedBox(height: 16),
                  ],
                  AppTextField(
                    label: 'Nama Tampil',
                    hint: 'Nama yang ditampilkan di aplikasi',
                    controller: _nameCtrl,
                    textInputAction: TextInputAction.next,
                  ),

                  const SizedBox(height: 16),

                  AppTextField(
                    label: 'Nomor HP',
                    hint: 'cth. 08123456789',
                    controller: _phoneCtrl,
                    keyboardType: TextInputType.phone,
                    textInputAction: TextInputAction.done,
                    prefixIcon: const Icon(Icons.phone_outlined,
                        size: 20, color: AppColors.subtle),
                    onSubmitted: (_) => _save(),
                  ),

                  const SizedBox(height: 16),

                  AppTextField(
                    label: 'Email',
                    controller: _emailCtrl,
                    readOnly: true,
                    suffixIcon: const Icon(Icons.lock_outline,
                        size: 16, color: AppColors.border),
                  ),
                ],
              ),
            ),
          ),

          Padding(
            padding: const EdgeInsets.fromLTRB(20, 0, 20, 24),
            child: AppButton(
              label: 'Simpan Perubahan',
              isLoading: _saving,
              onPressed: _changed && !_saving ? _save : null,
            ),
          ),
        ],
      ),
    );
  }
}

// ─── Avatar Widget (public — dipakai juga di SettingsScreen) ─────────────────

class AvatarWidget extends StatelessWidget {
  final AppUser? user;
  final double size;
  final bool loading;

  const AvatarWidget({super.key, this.user, required this.size, this.loading = false});

  @override
  Widget build(BuildContext context) {
    final avatarUrl = user?.avatarUrl;
    final initial = (user?.name ?? '?')[0].toUpperCase();

    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        color: AppColors.primary,
        shape: BoxShape.circle,
        image: avatarUrl != null && !loading
            ? DecorationImage(
                image: NetworkImage(avatarUrl),
                fit: BoxFit.cover,
              )
            : null,
      ),
      child: loading
          ? const Center(
              child: CircularProgressIndicator(
                  color: Colors.white, strokeWidth: 2),
            )
          : avatarUrl == null
              ? Center(
                  child: Text(
                    initial,
                    style: TextStyle(
                      color: Colors.white,
                      fontSize: size * 0.36,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                )
              : null,
    );
  }
}
