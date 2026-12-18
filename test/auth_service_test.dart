import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:kara_app/models/app_user.dart';
import 'package:kara_app/services/auth_service.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

class _TestStorage extends Fake implements GotrueAsyncStorage {
  @override
  Future<void> removeItem({required String key}) async {}
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const user = {
    'id': '00000000-0000-0000-0000-000000000001',
    'email': 'staff@example.invalid',
    'user_metadata': {'role': 'admin', 'username': 'ignored', 'display_name': 'Staff'},
  };
  final usernameLogin = AuthService.useUsername;
  final requests = <http.Request>[];
  var profileUsername = 'staff_01';
  var loginStatus = 200;
  var offline = false;

  setUpAll(() async {
    final now = DateTime.now().millisecondsSinceEpoch ~/ 1000;
    String part(Object data) => base64Url.encode(utf8.encode(jsonEncode(data))).replaceAll('=', '');
    final header = part({'alg': 'HS256'});
    final payload = part({'sub': user['id'], 'iat': now, 'exp': now + 3600});
    final tokens = {'access_token': '$header.$payload.dGVzdA', 'refresh_token': 'test-refresh'};
    await Supabase.initialize(
      url: 'https://test.invalid',
      publishableKey: 'sb_publishable_test',
      authOptions: FlutterAuthClientOptions(
        autoRefreshToken: false,
        detectSessionInUri: false,
        persistSession: false,
        pkceAsyncStorage: _TestStorage(),
      ),
      httpClient: MockClient((request) async {
        requests.add(request);
        if (offline) throw http.ClientException('Tidak tersambung');
        http.Response json(Object body, [int status = 200]) => http.Response(
          jsonEncode(body),
          status,
          request: request,
          headers: {'content-type': 'application/json'},
        );

        switch (request.url.path) {
          case '/functions/v1/login-username':
            if (loginStatus != 200) {
              return json({'code': 'invalid_credentials', 'message': user['email']}, loginStatus);
            }
            return json(tokens);
          case '/auth/v1/user':
            return json(user);
          case '/auth/v1/token':
            return json({...tokens, 'user': user, 'token_type': 'bearer', 'expires_in': 3600});
          case '/rest/v1/profiles':
            return json({
              'id': user['id'],
              'role': 'cashier',
              if (usernameLogin) 'username': profileUsername,
            });
          case '/auth/v1/logout':
            return json({});
          default:
            throw StateError('Request tidak dikenal: ${request.url.path}');
        }
      }),
    );
  });

  tearDownAll(() => Supabase.instance.dispose());
  setUp(() {
    requests.clear();
    loginStatus = 200;
    offline = false;
    profileUsername = 'staff_01';
  });

  Future<AppUser> signIn() => AuthService.signIn(
    identifier: usernameLogin ? ' Staff_01 ' : ' STAFF@example.invalid ',
    password: ' my password ',
  );

  test('Login, profil berdasarkan UUID, refresh, restore dan logout memakai SDK', () async {
    final profile = await signIn();
    expect(requests.first.url.path,
        usernameLogin ? '/functions/v1/login-username' : '/auth/v1/token');
    expect(jsonDecode(requests.first.body), containsPair('password', ' my password '));
    if (usernameLogin) {
      expect(jsonDecode(requests.first.body), {'username': 'staff_01', 'password': ' my password '});
    }
    expect(requests.last.url.queryParameters['id'], 'eq.${user['id']}');
    expect(requests.last.url.queryParameters['select']!.contains('username'), usernameLogin);
    expect(profile.email, user['email']);
    expect(profile.username, usernameLogin ? 'staff_01' : isNull);
    expect(profile.role, UserRole.cashier);
    expect(profile.displayName, 'Staff');
    expect(AuthService.currentSession?.refreshToken, 'test-refresh');
    await Supabase.instance.client.auth.refreshSession();
    expect(requests.last.url.queryParameters['grant_type'], 'refresh_token');
    expect((await AuthService.restoreSession())?.id, profile.id);
    await AuthService.signOut();
    expect(await AuthService.restoreSession(), isNull);
  });

  if (usernameLogin) {
    test('Koneksi putus dibedakan dari kredensial salah dan pemulihan bisa diulang', () async {
      offline = true;
      await expectLater(signIn(), throwsA(LoginFailure.network));
      offline = false;
      final user = await signIn();
      offline = true;
      await expectLater(AuthService.restoreSession(), throwsA(LoginFailure.unavailable));
      offline = false;
      expect((await AuthService.restoreSession())?.id, user.id);
      await AuthService.signOut();
    });

    test('Respons gagal tetap generik dan tidak mencoba login email', () async {
      for (final status in [401, 429, 503]) {
        loginStatus = status;
        final failure = switch (status) {
          401 => LoginFailure.invalidCredentials,
          429 => LoginFailure.rateLimited,
          _ => LoginFailure.unavailable,
        };
        await expectLater(signIn(), throwsA(failure));
      }
      expect(requests.map((r) => r.url.path), everyElement('/functions/v1/login-username'));
      expect(AuthService.currentSession, isNull);
    });

    test('Profil tidak cocok membatalkan sesi yang baru dibuat', () async {
      profileUsername = 'different';
      await expectLater(signIn(), throwsA(LoginFailure.unavailable));
      expect(AuthService.currentSession, isNull);
      expect(requests.last.url.path, '/auth/v1/logout');
    });
  }
}
