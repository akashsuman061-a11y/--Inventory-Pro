import 'package:flutter/foundation.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import '../core/database/database_helper.dart';
import '../core/utils/password_hasher.dart';
import '../models/user_model.dart';

class AuthService {
  final DatabaseHelper _dbHelper = DatabaseHelper.instance;

  Future<UserModel?> login(String email, String password) async {
    final db = await _dbHelper.database;
    final normalizedEmail = email.trim().toLowerCase();
    final cleanPassword = password.trim();

    List<Map<String, dynamic>> maps = await db.rawQuery('''
      SELECT u.*, r.name as role_name 
      FROM users u
      LEFT JOIN roles r ON u.role_id = r.id
      WHERE LOWER(u.email) = ? AND (LOWER(u.status) = 'active' OR u.status IS NULL OR u.status = '')
    ''', [normalizedEmail]);

    if (maps.isEmpty) {
      await _ensureDefaultAdminSeeded(db);
      maps = await db.rawQuery('''
        SELECT u.*, r.name as role_name 
        FROM users u
        LEFT JOIN roles r ON u.role_id = r.id
        WHERE LOWER(u.email) = ? AND (LOWER(u.status) = 'active' OR u.status IS NULL OR u.status = '')
      ''', [normalizedEmail]);
    }

    if (maps.isEmpty) return null;

    final userMap = maps.first;
    final salt = userMap['salt'] as String? ?? '';
    final storedHash = userMap['password_hash'] as String? ?? '';

    final isCorrect = PasswordHasher.verifyPassword(cleanPassword, salt, storedHash) ||
        PasswordHasher.verifyPassword(password, salt, storedHash);
    if (!isCorrect) return null;

    return UserModel.fromMap(userMap);
  }

  Future<void> _ensureDefaultAdminSeeded(Database db) async {
    try {
      final now = DateTime.now().toIso8601String();
      await db.execute("INSERT OR IGNORE INTO roles (id, name, description, created_at) VALUES (1, 'Admin', 'Full system access', '$now')");
      await db.execute("INSERT OR IGNORE INTO roles (id, name, description, created_at) VALUES (2, 'Manager', 'Manage inventory', '$now')");
      await db.execute("INSERT OR IGNORE INTO roles (id, name, description, created_at) VALUES (3, 'Staff', 'Process sales', '$now')");

      const salt = 'stockmaster_salt_2025';

      // 1. Ensure Admin user
      final adminHash = PasswordHasher.hashPassword('admin123', salt);
      final adminUser = await db.query('users', where: 'LOWER(email) = ?', whereArgs: ['admin@stockmaster.com']);
      if (adminUser.isEmpty) {
        await db.insert('users', {
          'name': 'AKASH SUMAN',
          'email': 'admin@stockmaster.com',
          'password_hash': adminHash,
          'salt': salt,
          'role_id': 1,
          'phone': '1234567890',
          'status': 'active',
          'created_at': now,
          'updated_at': now,
        });
      } else {
        await db.update('users', {
          'password_hash': adminHash,
          'salt': salt,
          'role_id': 1,
          'status': 'active',
          'updated_at': now,
        }, where: 'LOWER(email) = ?', whereArgs: ['admin@stockmaster.com']);
      }

      // 2. Ensure Staff user
      final staffHash = PasswordHasher.hashPassword('staff123', salt);
      final staffUser = await db.query('users', where: 'LOWER(email) = ?', whereArgs: ['staff@stockmaster.com']);
      if (staffUser.isEmpty) {
        await db.insert('users', {
          'name': 'Store Staff',
          'email': 'staff@stockmaster.com',
          'password_hash': staffHash,
          'salt': salt,
          'role_id': 3,
          'phone': '0987654321',
          'status': 'active',
          'created_at': now,
          'updated_at': now,
        });
      } else {
        await db.update('users', {
          'password_hash': staffHash,
          'salt': salt,
          'role_id': 3,
          'status': 'active',
          'updated_at': now,
        }, where: 'LOWER(email) = ?', whereArgs: ['staff@stockmaster.com']);
      }
    } catch (e) {
      debugPrint('Admin/Staff seeding error: $e');
    }
  }

  Future<UserModel> registerUser({
    required String name,
    required String email,
    required String password,
    required int roleId,
    String? phone,
  }) async {
    final db = await _dbHelper.database;

    // Check duplicate email
    final existing = await db.query(
      'users',
      where: 'LOWER(email) = ?',
      whereArgs: [email.trim().toLowerCase()],
    );
    if (existing.isNotEmpty) {
      throw Exception('A user with email "$email" already exists.');
    }

    final salt = DateTime.now().millisecondsSinceEpoch.toString();
    final passwordHash = PasswordHasher.hashPassword(password, salt);
    final now = DateTime.now().toIso8601String();

    final id = await db.insert('users', {
      'name': name.trim(),
      'email': email.trim().toLowerCase(),
      'password_hash': passwordHash,
      'salt': salt,
      'role_id': roleId,
      'phone': phone?.trim(),
      'status': 'active',
      'created_at': now,
      'updated_at': now,
    });

    final roles = await db.query('roles', where: 'id = ?', whereArgs: [roleId]);
    final roleName = roles.isNotEmpty ? roles.first['name'] as String? : 'Staff';

    return UserModel(
      id: id,
      name: name.trim(),
      email: email.trim().toLowerCase(),
      roleId: roleId,
      roleName: roleName,
      phone: phone?.trim(),
      status: 'active',
      createdAt: now,
      updatedAt: now,
    );
  }

  Future<List<UserModel>> getAllUsers() async {
    final db = await _dbHelper.database;
    final maps = await db.rawQuery('''
      SELECT u.*, r.name as role_name 
      FROM users u
      LEFT JOIN roles r ON u.role_id = r.id
      ORDER BY u.created_at DESC
    ''');
    return maps.map((m) => UserModel.fromMap(m)).toList();
  }

  Future<bool> changePassword(int userId, String oldPassword, String newPassword) async {
    final db = await _dbHelper.database;
    final maps = await db.query('users', where: 'id = ?', whereArgs: [userId]);
    if (maps.isEmpty) return false;

    final userMap = maps.first;
    final salt = userMap['salt'] as String? ?? '';
    final storedHash = userMap['password_hash'] as String? ?? '';

    if (!PasswordHasher.verifyPassword(oldPassword, salt, storedHash)) {
      throw Exception('Current password is incorrect.');
    }

    final newSalt = DateTime.now().millisecondsSinceEpoch.toString();
    final newHash = PasswordHasher.hashPassword(newPassword, newSalt);
    final now = DateTime.now().toIso8601String();

    final rows = await db.update(
      'users',
      {
        'password_hash': newHash,
        'salt': newSalt,
        'updated_at': now,
      },
      where: 'id = ?',
      whereArgs: [userId],
    );

    return rows > 0;
  }

  Future<bool> updateProfile(int userId, String name, String email, String? phone) async {
    final db = await _dbHelper.database;

    final existing = await db.query(
      'users',
      where: 'LOWER(email) = ? AND id != ?',
      whereArgs: [email.trim().toLowerCase(), userId],
    );
    if (existing.isNotEmpty) {
      throw Exception('Email is already taken by another account.');
    }

    final now = DateTime.now().toIso8601String();
    final rows = await db.update(
      'users',
      {
        'name': name.trim(),
        'email': email.trim().toLowerCase(),
        'phone': phone?.trim(),
        'updated_at': now,
      },
      where: 'id = ?',
      whereArgs: [userId],
    );

    return rows > 0;
  }
}
