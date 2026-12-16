import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kara_app/models/app_user.dart';
import 'package:kara_app/providers/session_provider.dart';
import 'package:kara_app/screens/login_screen.dart';
import 'package:kara_app/screens/settings/profile_screen.dart';
import 'package:kara_app/services/auth_service.dart';
import 'package:kara_app/theme/app_theme.dart';
import 'package:kara_app/widgets/app_button.dart';
import 'package:kara_app/widgets/app_text_field.dart';

void main() {
  final usernameLogin = AuthService.useUsername;

  testWidgets('Validasi login dan bantuan reset tetap bisa diakses di layar kecil', (tester) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(375, 640);
    addTearDown(tester.view.reset);
    await tester.pumpWidget(MaterialApp(theme: AppTheme.light, home: const LoginScreen()));
    await tester.pump(const Duration(milliseconds: 150));
    await tester.pumpAndSettle();
    final field = find.byType(TextField).first;
    final input = tester.widget<TextField>(field);
    expect(input.keyboardType, usernameLogin ? TextInputType.text : TextInputType.emailAddress);
    expect(input.autocorrect, isFalse);
    expect(input.autofillHints, contains(usernameLogin ? AutofillHints.username : AutofillHints.email));
    expect(find.text(usernameLogin ? 'Username' : 'Email'), findsOneWidget);
    await tester.enterText(field, usernameLogin ? 'kasir@example.invalid' : 'kasir01');
    await tester.ensureVisible(find.text('Masuk'));
    await tester.tap(find.text('Masuk'));
    await tester.pumpAndSettle();
    expect(find.textContaining(usernameLogin ? 'Awali dengan huruf' : 'Format email'), findsOneWidget);
    expect(find.text('Password wajib diisi'), findsOneWidget);
    await tester.ensureVisible(find.text('Lupa password?'));
    await tester.tap(find.text('Lupa password?'));
    await tester.pumpAndSettle();
    expect(find.text('Hubungi manager untuk reset password.'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('Identitas dikunci di profil, nama dan nomor HP tetap dapat diedit', (tester) async {
    final session = SessionNotifier()..setUser(const AppUser(
      id: 'test',
      username: 'kasir01',
      email: 'kasir@example.invalid',
      role: UserRole.cashier,
    ));
    addTearDown(session.dispose);
    await tester.pumpWidget(SessionScope(
      notifier: session,
      child: MaterialApp(theme: AppTheme.light, home: const ProfileScreen()),
    ));
    final fields = tester.widgetList<AppTextField>(find.byType(AppTextField));
    final byLabel = {for (final field in fields) field.label: field};
    if (usernameLogin) {
      expect(byLabel['Username']!.readOnly, isTrue);
      expect(byLabel['Username']!.controller.text, 'kasir01');
    }
    expect(byLabel['Email']!.readOnly, isTrue);
    expect(byLabel['Nomor HP']!.readOnly, isFalse);
    expect(byLabel['Nama Tampil']!.readOnly, isFalse);
    expect(tester.widget<AppButton>(find.byType(AppButton)).onPressed, isNull);
    byLabel['Nama Tampil']!.controller.text = 'Kasir';
    await tester.pump();
    expect(tester.widget<AppButton>(find.byType(AppButton)).onPressed, isNotNull);
    expect(tester.takeException(), isNull);
  });
}
