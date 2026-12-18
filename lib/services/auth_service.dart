import 'dart:async';
import 'dart:typed_data';
import 'package:http/http.dart' show ClientException;
import 'package:supabase_flutter/supabase_flutter.dart';
import '../models/app_user.dart';

enum LoginFailure implements Exception { invalidCredentials, rateLimited, unavailable, network }

/// Semua operasi auth dan session lewat sini.
class AuthService {
  AuthService._();

  static final _sb = Supabase.instance.client;

  // Hanya build rollback yang memakai login email.
  static bool get useUsername =>
      const bool.fromEnvironment('KARA_USERNAME_LOGIN', defaultValue: true);

  // ── Current session ───────────────────────────────────────────────────────

  static Session? get currentSession => _sb.auth.currentSession;
  static bool get isLoggedIn => currentSession != null;

  // ── Sign in ───────────────────────────────────────────────────────────────

  static Future<AppUser> signIn({
    required String identifier,
    required String password,
  }) async {
    final normalized = identifier.trim().toLowerCase();
    final AuthResponse response;
    try {
      response = useUsername
          ? await _signInWithUsername(normalized, password)
          : await _sb.auth.signInWithPassword(email: normalized, password: password);
    } on ClientException {
      throw LoginFailure.network;
    } on TimeoutException {
      throw LoginFailure.network;
    } on AuthRetryableFetchException {
      throw LoginFailure.network;
    } on AuthException catch (e) {
      if (e.statusCode == '429') throw LoginFailure.rateLimited;
      if (!useUsername && ['400', '401', '403', '422'].contains(e.statusCode)) {
        throw LoginFailure.invalidCredentials;
      }
      throw LoginFailure.unavailable;
    }

    final user = response.session?.user;
    if (user == null) throw LoginFailure.unavailable;
    try {
      final profile = await _fetchProfile(user.id, user.email ?? '', user.userMetadata);
      if (useUsername && profile.username != normalized) {
        throw LoginFailure.unavailable;
      }
      return profile;
    } catch (_) {
      // Jangan biarkan sesi login baru aktif tanpa profil yang sesuai.
      await _sb.auth.signOut(scope: SignOutScope.local);
      rethrow;
    }
  }

  static Future<AuthResponse> _signInWithUsername(String username, String password) async {
    final FunctionResponse response;
    try {
      response = await _sb.functions.invoke(
        'login-username',
        body: {'username': username, 'password': password},
      ).timeout(const Duration(seconds: 15));
    } on FunctionsFetchException {
      throw LoginFailure.network;
    } on FunctionException catch (e) {
      if (e.status == 429) throw LoginFailure.rateLimited;
      if (e.details case {'code': 'invalid_credentials'} when e.status == 401) {
        throw LoginFailure.invalidCredentials;
      }
      throw LoginFailure.unavailable;
    }

    if (response.data case {
      'access_token': String accessToken,
      'refresh_token': String refreshToken,
    }) {
      return _sb.auth.setSession(refreshToken, accessToken: accessToken);
    }
    throw LoginFailure.unavailable;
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
      if (currentSession == null) return null;
      throw LoginFailure.unavailable;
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
    final Map<String, dynamic> data;
    try {
      data = await _sb
          .from('profiles')
          .select(useUsername ? 'id, role, username' : 'id, role')
          .eq('id', userId)
          .single()
          .timeout(const Duration(seconds: 15));
    } on ClientException {
      throw LoginFailure.network;
    } on TimeoutException {
      throw LoginFailure.network;
    }

    return AppUser.fromJson({
      ...data,
      'email': email,
      'display_name': meta?['display_name'],
      'phone': meta?['phone'],
      'avatar_url': meta?['avatar_url'],
    });
  }
}
