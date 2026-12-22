import '../../core/security/password_hasher.dart';
import '../../core/utils/db_parsers.dart';
import '../../domain/models/app_user.dart';
import '../services/database_service.dart';

class AuthRepository {
  const AuthRepository(this._db);

  final DatabaseService _db;

  AppUser _mapUser(Map<String, dynamic> r) {
    return AppUser(
      id: parseDbString(r['id']),
      email: parseDbString(r['email']),
      fullName: parseDbString(r['full_name']),
      role: parseDbString(r['role'], 'super_admin'),
      isActive: parseDbBool(r['is_active'], true),
      lastLoginAt: parseDbNullableDateTime(r['last_login_at']),
      createdAt: parseDbDateTime(r['created_at']),
    );
  }

  Future<bool> hasAnySuperUser() async {
    final rows = await _db.query(
      'SELECT COUNT(*)::int AS cnt FROM app_users WHERE is_active = TRUE',
    );
    return parseDbInt(rows.firstOrNull?['cnt']) > 0;
  }

  Future<AppUser> createSuperUser({
    required String fullName,
    required String email,
    required String password,
  }) async {
    final alreadyExists = await hasAnySuperUser();
    if (alreadyExists) {
      throw StateError('A super admin account already exists. Please sign in.');
    }
    final emailErr = PasswordHasher.validateEmail(email);
    if (emailErr != null) throw ArgumentError(emailErr);
    final passErr = PasswordHasher.validateNewPassword(password);
    if (passErr != null) throw ArgumentError(passErr);

    final normalizedEmail = email.trim().toLowerCase();
    final hash = PasswordHasher.hashPassword(password);

    final rows = await _db.query(
      '''
      INSERT INTO app_users (email, full_name, password_hash, role, is_active, last_login_at)
      VALUES (@email, @full_name, @password_hash, 'super_admin', TRUE, NOW())
      RETURNING id, email, full_name, role, is_active, last_login_at, created_at
      ''',
      params: {
        'email': normalizedEmail,
        'full_name': fullName.trim(),
        'password_hash': hash,
      },
    );
    return _mapUser(rows.first);
  }

  Future<AppUser?> authenticate({
    required String email,
    required String password,
  }) async {
    final normalizedEmail = email.trim().toLowerCase();
    if (normalizedEmail.isEmpty || password.isEmpty) return null;

    final rows = await _db.query(
      '''
      SELECT id, email, full_name, password_hash, role, is_active, last_login_at, created_at
      FROM app_users
      WHERE LOWER(email) = @email
      LIMIT 1
      ''',
      params: {'email': normalizedEmail},
    );
    if (rows.isEmpty) return null;

    final row = rows.first;
    final isActive = parseDbBool(row['is_active'], true);
    if (!isActive) return null;

    final storedHash = parseDbString(row['password_hash']);
    if (!PasswordHasher.verifyPassword(password, storedHash)) return null;

    final id = parseDbString(row['id']);
    final updatedRows = await _db.query(
      '''
      UPDATE app_users
      SET last_login_at = NOW(), updated_at = NOW()
      WHERE id = @id::uuid
      RETURNING id, email, full_name, role, is_active, last_login_at, created_at
      ''',
      params: {'id': id},
    );
    return _mapUser(updatedRows.first);
  }

  Future<AppUser?> findActiveUserById(String id) async {
    final rows = await _db.query(
      '''
      UPDATE app_users
      SET last_login_at = NOW(), updated_at = NOW()
      WHERE id = @id::uuid AND is_active = TRUE
      RETURNING id, email, full_name, role, is_active, last_login_at, created_at
      ''',
      params: {'id': id},
    );
    if (rows.isEmpty) return null;
    return _mapUser(rows.first);
  }

  Future<void> changePassword({
    required String userId,
    required String currentPassword,
    required String newPassword,
  }) async {
    final passErr = PasswordHasher.validateNewPassword(newPassword);
    if (passErr != null) throw ArgumentError(passErr);

    final rows = await _db.query(
      'SELECT password_hash FROM app_users WHERE id = @id::uuid LIMIT 1',
      params: {'id': userId},
    );
    if (rows.isEmpty) {
      throw StateError('Account not found.');
    }
    final storedHash = parseDbString(rows.first['password_hash']);
    if (!PasswordHasher.verifyPassword(currentPassword, storedHash)) {
      throw ArgumentError('Current password is incorrect.');
    }

    final nextHash = PasswordHasher.hashPassword(newPassword);
    await _db.execute(
      '''
      UPDATE app_users
      SET password_hash = @hash, updated_at = NOW()
      WHERE id = @id::uuid
      ''',
      params: {'id': userId, 'hash': nextHash},
    );
  }

  Future<void> deleteUser(String id) async {
    await _db.execute(
      'DELETE FROM app_users WHERE id = @id::uuid',
      params: {'id': id},
    );
  }
}
