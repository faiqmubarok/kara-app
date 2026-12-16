/// Role yang tersedia untuk user aplikasi.
enum UserRole { cashier, admin }

extension UserRoleX on UserRole {
  String get label => this == UserRole.admin ? 'Admin' : 'Kasir';
  bool get isAdmin => this == UserRole.admin;
}

/// Data profil yang diambil dari Supabase auth + table `profiles`.
class AppUser {
  final String id;
  final String email;
  final String? username; // profiles.username, ditetapkan sekali oleh owner
  final String? displayName; // user_metadata.display_name
  final String? phone;       // user_metadata.phone
  final String? avatarUrl;   // user_metadata.avatar_url
  final UserRole role;

  const AppUser({
    required this.id,
    required this.email,
    this.username,
    this.displayName,
    this.phone,
    this.avatarUrl,
    required this.role,
  });

  /// Nama tampil — display_name kalau ada, fallback ke bagian sebelum @
  String get name => displayName?.isNotEmpty == true
      ? displayName!
      : email.split('@').first;

  factory AppUser.fromJson(Map<String, dynamic> json) {
    final roleStr = (json['role'] as String? ?? 'cashier').toLowerCase();
    return AppUser(
      id: json['id'] as String,
      email: json['email'] as String? ?? '',
      username: json['username'] as String?,
      displayName: json['display_name'] as String?,
      phone: json['phone'] as String?,
      avatarUrl: json['avatar_url'] as String?,
      role: roleStr == 'admin' ? UserRole.admin : UserRole.cashier,
    );
  }

  bool can(String action) {
    const adminOnly = {
      'manage_products',
      'manage_categories',
      'view_reports',
      'manage_users',
    };
    if (role.isAdmin) return true;
    return !adminOnly.contains(action);
  }

  @override
  String toString() => 'AppUser($email, $role)';
}
