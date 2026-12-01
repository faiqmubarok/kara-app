import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import '../models/app_user.dart';

/// Menyimpan user yang sedang login dan notify widget ketika berubah.
class SessionNotifier extends ChangeNotifier {
  AppUser? _user;

  AppUser? get user => _user;
  bool get isLoggedIn => _user != null;

  /// Set user setelah login berhasil.
  void setUser(AppUser user) {
    _user = user;
    notifyListeners();
  }

  /// Clear user saat logout.
  void clear() {
    _user = null;
    notifyListeners();
  }
}

/// InheritedWidget wrapper untuk akses SessionNotifier dari widget tree.
///
/// Penggunaan:
/// ```dart
/// // Ambil user
/// final user = SessionScope.of(context).user;
///
/// // Cek RBAC
/// if (SessionScope.of(context).user?.can('manage_products') == true) { ... }
/// ```
class SessionScope extends InheritedNotifier<SessionNotifier> {
  const SessionScope({
    super.key,
    required SessionNotifier notifier,
    required super.child,
  }) : super(notifier: notifier);

  static SessionNotifier of(BuildContext context) {
    final scope =
        context.dependOnInheritedWidgetOfExactType<SessionScope>();
    assert(scope != null, 'SessionScope not found in widget tree');
    return scope!.notifier!;
  }

  /// Convenience — langsung ambil AppUser.
  static AppUser? userOf(BuildContext context) => of(context).user;
}
