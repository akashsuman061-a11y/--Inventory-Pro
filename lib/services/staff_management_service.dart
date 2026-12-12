import 'dart:math';
import '../core/database/database_helper.dart';

class StaffManagementService {
  final DatabaseHelper _dbHelper = DatabaseHelper.instance;

  // Generate unique staff invitation QR token
  Future<String> createStaffInvitation(int staffId) async {
    final db = await _dbHelper.database;
    final random = Random.secure();
    final values = List<int>.generate(16, (i) => random.nextInt(256));
    final token = values.map((b) => b.toRadixString(16).padLeft(2, '0')).join();

    final expiresAt = DateTime.now().add(const Duration(days: 7)).toIso8601String();
    final now = DateTime.now().toIso8601String();

    await db.insert('staff_invitations', {
      'staff_id': staffId,
      'qr_token': token,
      'expires_at': expiresAt,
      'is_used': 0,
      'created_at': now,
    });

    return token;
  }

  // Activate staff account via QR token
  Future<bool> activateStaffAccount(String qrToken) async {
    final db = await _dbHelper.database;
    final invites = await db.query(
      'staff_invitations',
      where: 'qr_token = ? AND is_used = 0',
      whereArgs: [qrToken],
    );

    if (invites.isEmpty) {
      throw Exception('Invalid or expired invitation token.');
    }

    final invite = invites.first;
    final expiresAt = DateTime.tryParse(invite['expires_at'] as String? ?? '');
    if (expiresAt != null && expiresAt.isBefore(DateTime.now())) {
      throw Exception('This invitation has expired.');
    }

    final staffId = invite['staff_id'] as int;
    final now = DateTime.now().toIso8601String();

    await db.transaction((txn) async {
      await txn.update(
        'users',
        {
          'status': 'active',
          'updated_at': now,
        },
        where: 'id = ?',
        whereArgs: [staffId],
      );

      await txn.update(
        'staff_invitations',
        {'is_used': 1},
        where: 'id = ?',
        whereArgs: [invite['id']],
      );
    });

    return true;
  }

  Future<void> updateStaffStatus(int staffId, String status) async {
    final db = await _dbHelper.database;
    await db.update(
      'users',
      {'status': status, 'updated_at': DateTime.now().toIso8601String()},
      where: 'id = ?',
      whereArgs: [staffId],
    );
  }
}
