import 'dart:io';
import 'package:flutter/foundation.dart';
import 'package:sqflite/sqflite.dart';
import '../core/database/database_helper.dart';
import '../core/constants/app_constants.dart';
import '../core/utils/password_hasher.dart';

class SettingsService {
  final DatabaseHelper _dbHelper = DatabaseHelper.instance;

  Future<Map<String, String>> getAllSettings() async {
    final db = await _dbHelper.database;
    final maps = await db.query('app_settings');
    final Map<String, String> settings = {};
    for (var m in maps) {
      final k = m['key'] as String;
      final v = m['value'] as String? ?? '';
      settings[k] = v;
    }
    return settings;
  }

  Future<void> updateSetting(String key, String value) async {
    final db = await _dbHelper.database;
    await db.insert(
      'app_settings',
      {'key': key, 'value': value},
      conflictAlgorithm: ConflictAlgorithm.replace,
    );
  }

  Future<void> updateBusinessInfo({
    required String name,
    required String email,
    required String phone,
    required String address,
    required String gst,
    required String currency,
  }) async {
    await updateSetting(AppConstants.keyBusinessName, name);
    await updateSetting(AppConstants.keyBusinessEmail, email);
    await updateSetting(AppConstants.keyBusinessPhone, phone);
    await updateSetting(AppConstants.keyBusinessAddress, address);
    await updateSetting(AppConstants.keyBusinessGst, gst);
    await updateSetting(AppConstants.keyCurrency, currency);
  }

  Future<String> backupDatabase(String destinationPath) async {
    final db = await _dbHelper.database;
    final dbPath = db.path;
    await db.close();

    final sourceFile = File(dbPath);
    final destFile = File(destinationPath);
    await sourceFile.copy(destFile.path);

    // Reopen database
    await _dbHelper.database;
    return destFile.path;
  }

  Future<bool> resetApplication() async {
    try {
      final db = await _dbHelper.database;
      // Temporarily disable foreign keys during wipe to prevent constraint errors
      await db.execute('PRAGMA foreign_keys = OFF');

      await db.transaction((txn) async {
        await txn.delete('sale_items');
        await txn.delete('sales');
        await txn.delete('purchase_items');
        await txn.delete('purchases');
        await txn.delete('purchase_orders');
        await txn.delete('purchase_order_items');
        await txn.delete('receiving_records');
        await txn.delete('stock_transactions');
        await txn.delete('payment_transactions');
        await txn.delete('customer_ledger');
        await txn.delete('supplier_ledger');
        await txn.delete('cash_book');
        await txn.delete('products');
        await txn.delete('product_batches');
        await txn.delete('categories');
        await txn.delete('suppliers');
        await txn.delete('customers');
        await txn.delete('expenses');
        await txn.delete('expense_categories');
        await txn.delete('users');
        await txn.delete('roles');
        await txn.delete('notifications');
        await txn.delete('damaged_stock_logs');

        final now = DateTime.now().toIso8601String();
        await txn.insert('roles', {'id': 1, 'name': 'Admin', 'description': 'Full system access', 'created_at': now});
        await txn.insert('roles', {'id': 2, 'name': 'Manager', 'description': 'Manage inventory', 'created_at': now});
        await txn.insert('roles', {'id': 3, 'name': 'Staff', 'description': 'Process sales', 'created_at': now});

        const salt = 'stockmaster_salt_2025';
        final passwordHash = PasswordHasher.hashPassword('admin123', salt);
        await txn.insert('users', {
          'id': 1,
          'name': 'System Admin',
          'email': 'admin@stockmaster.com',
          'password_hash': passwordHash,
          'salt': salt,
          'role_id': 1,
          'phone': '1234567890',
          'status': 'active',
          'created_at': now,
          'updated_at': now,
        });

        await txn.insert('categories', {'id': 1, 'name': 'General', 'description': 'General Products', 'icon_name': 'inventory_2', 'is_deleted': 0, 'created_at': now, 'updated_at': now});
        await txn.insert('expense_categories', {'id': 1, 'name': 'Utilities', 'description': 'Electricity, Water, Internet', 'created_at': now});
      });

      // Re-enable foreign keys
      await db.execute('PRAGMA foreign_keys = ON');

      return true;
    } catch (e) {
      debugPrint('Error resetting application: $e');
      return false;
    }
  }
}
