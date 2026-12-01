import 'dart:typed_data';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../models/app_user.dart';

/// Semua operasi auth dan session lewat sini.
class AuthService {
  AuthService._();

  static final _sb = Supabase.instance.client;

  // ── Current session ───────────────────────────────────────────────────────

  static Session? get currentSession => _sb.auth.currentSession;
  static bool get isLoggedIn => currentSession != null;

  // ── Sign in ───────────────────────────────────────────────────────────────

  static Future<AppUser> signIn({
    required String email,
    required String password,
  }) async {
    final res = await _sb.auth.signInWithPassword(
      email: email.trim().toLowerCase(),
      password: password,
    );
    final userId = res.user?.id;
    final resolvedEmail = res.user?.email ?? '';
    final meta = res.user?.userMetadata;
    if (userId == null) {
      throw const AuthException('Login gagal. Periksa email dan password.');
    }
    return _fetchProfile(userId, resolvedEmail, meta);
  }

  // ── Sign out ──────────────────────────────────────────────────────────────

  static Future<void> signOut() async => _sb.auth.signOut();

  // ── Restore session ───────────────────────────────────────────────────────

  static Future<AppUser?> restoreSession() async {
    final session = currentSession;
    if (session == null) return null;
    try {
      final u = session.user;
      return await _fetchProfile(u.id, u.email ?? '', u.userMetadata);
    } catch (_) {
      return null;
    }
  }

  // ── Update profile ────────────────────────────────────────────────────────

  /// Update display_name dan/atau phone di user_metadata.
  static Future<AppUser> updateProfile({
    String? displayName,
    String? phone,
  }) async {
    final current = Map<String, dynamic>.from(
        currentSession?.user.userMetadata ?? {});
    if (displayName != null) current['display_name'] = displayName;
    if (phone != null) current['phone'] = phone;

    final res = await _sb.auth.updateUser(UserAttributes(data: current));
    final u = res.user;
    if (u == null) throw const AuthException('Gagal memperbarui profil.');
    return _fetchProfile(u.id, u.email ?? '', u.userMetadata);
  }

  // ── Upload avatar ─────────────────────────────────────────────────────────

  /// Upload foto profil (bytes) ke Supabase Storage bucket "avatars".
  /// Simpan URL publik ke user_metadata.avatar_url.
  static Future<AppUser> uploadAvatarBytes(List<int> bytes, String ext) async {
    final userId = currentSession?.user.id;
    if (userId == null) throw const AuthException('Tidak ada sesi aktif.');

    final contentType = ext == 'png' ? 'image/png' : 'image/jpeg';
    final storagePath = '$userId.$ext';
    final uint8bytes = Uint8List.fromList(bytes);

    await _sb.storage.from('avatars').uploadBinary(
          storagePath,
          uint8bytes,
          fileOptions: FileOptions(contentType: contentType, upsert: true),
        );

    // Tambah cache-buster supaya URL tidak di-cache browser
    final baseUrl =
        _sb.storage.from('avatars').getPublicUrl(storagePath);
    final avatarUrl =
        '$baseUrl?t=${DateTime.now().millisecondsSinceEpoch}';

    final current = Map<String, dynamic>.from(
        currentSession?.user.userMetadata ?? {});
    current['avatar_url'] = avatarUrl;

    final res = await _sb.auth.updateUser(UserAttributes(data: current));
    final u = res.user;
    if (u == null) throw const AuthException('Gagal menyimpan avatar.');
    return _fetchProfile(u.id, u.email ?? '', u.userMetadata);
  }

  // ── Password ──────────────────────────────────────────────────────────────

  static Future<void> updatePassword(String newPassword) async {
    await _sb.auth.updateUser(UserAttributes(password: newPassword));
  }

  static Future<void> verifyCurrentPassword(String password) async {
    final email = currentSession?.user.email ?? '';
    await _sb.auth.signInWithPassword(email: email, password: password);
  }

  // ── Stream ────────────────────────────────────────────────────────────────

  static Stream<AuthState> get authStateChanges =>
      _sb.auth.onAuthStateChange;

  // ── Private helpers ───────────────────────────────────────────────────────

  static Future<AppUser> _fetchProfile(
    String userId,
    String email,
    Map<String, dynamic>? meta,
  ) async {
    final data = await _sb
        .from('profiles')
        .select('id, role')
        .eq('id', userId)
        .single();

    return AppUser.fromJson({
      ...data,
      'email': email,
      'display_name': meta?['display_name'],
      'phone': meta?['phone'],
      'avatar_url': meta?['avatar_url'],
    });
  }
}
