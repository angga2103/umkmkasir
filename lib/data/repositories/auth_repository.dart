import 'package:sqflite/sqflite.dart';
import 'package:uuid/uuid.dart';

import '../../domain/models/audit_log.dart';
import '../../domain/models/user_account.dart';
import '../../services/security/password_hasher.dart';
import '../database/app_database.dart';

class AuthRepository {
  static const _uuid = Uuid();
  static const String activeUserKey = 'activeUserId';

  Future<void> seedDefaultUsersIfEmpty() async {
    final db = await AppDatabase.instance;
    final existing = await db.query('users', limit: 1);
    if (existing.isNotEmpty) return;

    final now = DateTime.now().toIso8601String();
    await db.transaction((txn) async {
      // Admin starts without password until configured during first backup/security setup
      // (zero hardcoded plaintext passwords in source code!).
      await txn.insert('users', UserAccount(
        id: 'role_admin',
        username: 'admin',
        displayName: 'Admin / Pemilik',
        role: UserRole.admin,
        passwordHash: '',
        passwordSalt: '',
        createdAt: now,
        updatedAt: now,
      ).toMap());

      await txn.insert('users', UserAccount(
        id: 'role_kasir',
        username: 'kasir',
        displayName: 'Karyawan Kasir',
        role: UserRole.employee,
        passwordHash: '',
        passwordSalt: '',
        createdAt: now,
        updatedAt: now,
      ).toMap());

      await txn.insert(
        'settings',
        {'key': activeUserKey, 'value': 'role_admin'},
        conflictAlgorithm: ConflictAlgorithm.ignore,
      );
    });
  }

  Future<List<UserAccount>> getUsers() async {
    final db = await AppDatabase.instance;
    final rows = await db.query('users', orderBy: 'role ASC, displayName ASC');
    return rows.map(UserAccount.fromMap).toList();
  }

  Future<UserAccount?> getAdminUser() async {
    final db = await AppDatabase.instance;
    final rows = await db.query(
      'users',
      where: "role = 'admin' AND isActive = 1",
      limit: 1,
    );
    if (rows.isEmpty) return null;
    return UserAccount.fromMap(rows.first);
  }

  Future<UserAccount> getActiveUser() async {
    final db = await AppDatabase.instance;
    final settingRows = await db.query(
      'settings',
      where: 'key = ?',
      whereArgs: [activeUserKey],
      limit: 1,
    );
    final activeId = settingRows.isNotEmpty
        ? settingRows.first['value']?.toString()
        : null;

    if (activeId != null) {
      final rows = await db.query(
        'users',
        where: 'id = ?',
        whereArgs: [activeId],
        limit: 1,
      );
      if (rows.isNotEmpty) return UserAccount.fromMap(rows.first);
    }

    final users = await getUsers();
    if (users.isNotEmpty) return users.first;

    final now = DateTime.now().toIso8601String();
    return UserAccount(
      id: 'role_admin',
      username: 'admin',
      displayName: 'Admin / Pemilik',
      role: UserRole.admin,
      passwordHash: '',
      passwordSalt: '',
      createdAt: now,
      updatedAt: now,
    );
  }

  Future<void> setAdminPassword(String newPassword) async {
    if (newPassword.trim().length < 6) {
      throw ArgumentError('Password Admin minimal 6 karakter.');
    }
    final admin = await getAdminUser();
    if (admin == null) {
      throw StateError('Akun Admin tidak ditemukan');
    }
    final hashed = PasswordHasher.hash(newPassword);
    final db = await AppDatabase.instance;
    await db.update(
      'users',
      {
        'passwordHash': hashed.hashBase64,
        'passwordSalt': hashed.saltBase64,
        'updatedAt': DateTime.now().toIso8601String(),
      },
      where: 'id = ?',
      whereArgs: [admin.id],
    );
    await logAudit(
      actorName: admin.displayName,
      actorRole: admin.role.code,
      action: 'SET_ADMIN_PASSWORD',
      details: 'Password Admin diperbarui.',
      success: true,
    );
  }

  Future<bool> verifyAdminPassword(String password) async {
    final admin = await getAdminUser();
    if (admin == null || !admin.hasPasswordConfigured) return false;
    final ok = PasswordHasher.verify(
      password,
      hashBase64: admin.passwordHash,
      saltBase64: admin.passwordSalt,
    );
    if (!ok) {
      await logAudit(
        actorName: admin.displayName,
        actorRole: admin.role.code,
        action: 'AUTH_FAILED',
        details: 'Percobaan autentikasi Admin dengan password salah.',
        success: false,
      );
    }
    return ok;
  }

  Future<UserAccount> switchUserRole({
    required String targetUserId,
    String? adminPassword,
  }) async {
    final db = await AppDatabase.instance;
    final rows = await db.query(
      'users',
      where: 'id = ?',
      whereArgs: [targetUserId],
      limit: 1,
    );
    if (rows.isEmpty) throw StateError('Pengguna tidak ditemukan');
    final target = UserAccount.fromMap(rows.first);

    // Switching TO Admin requires verifying Admin password if configured
    if (target.role == UserRole.admin && target.hasPasswordConfigured) {
      final ok = PasswordHasher.verify(
        adminPassword ?? '',
        hashBase64: target.passwordHash,
        saltBase64: target.passwordSalt,
      );
      if (!ok) {
        await logAudit(
          actorName: target.displayName,
          actorRole: target.role.code,
          action: 'ROLE_SWITCH_DENIED',
          details: 'Gagal beralih ke Admin: password salah.',
          success: false,
        );
        throw StateError('Password Admin salah');
      }
    }

    await db.insert(
      'settings',
      {'key': activeUserKey, 'value': target.id},
      conflictAlgorithm: ConflictAlgorithm.replace,
    );
    await logAudit(
      actorName: target.displayName,
      actorRole: target.role.code,
      action: 'ROLE_SWITCH',
      details: 'Aktif sebagai ${target.displayName} (${target.role.label}).',
      success: true,
    );
    return target;
  }

  Future<void> logAudit({
    required String actorName,
    required String actorRole,
    required String action,
    required String details,
    required bool success,
  }) async {
    final db = await AppDatabase.instance;
    final entry = AuditLogEntry(
      id: _uuid.v4(),
      timestamp: DateTime.now().toIso8601String(),
      actorName: actorName,
      actorRole: actorRole,
      action: action,
      details: details,
      success: success,
    );
    await db.insert('audit_logs', entry.toMap());
  }

  Future<List<AuditLogEntry>> getAuditLogs({int limit = 50}) async {
    final db = await AppDatabase.instance;
    final rows = await db.query(
      'audit_logs',
      orderBy: 'timestamp DESC',
      limit: limit,
    );
    return rows.map(AuditLogEntry.fromMap).toList();
  }
}
