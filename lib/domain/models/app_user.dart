class AppUser {
  const AppUser({
    required this.id,
    required this.email,
    required this.fullName,
    this.role = 'super_admin',
    this.isActive = true,
    this.lastLoginAt,
    required this.createdAt,
  });

  final String id;
  final String email;
  final String fullName;
  final String role;
  final bool isActive;
  final DateTime? lastLoginAt;
  final DateTime createdAt;

  String get roleLabel =>
      role == 'super_admin' ? 'Super Admin' : role.toUpperCase();
}
