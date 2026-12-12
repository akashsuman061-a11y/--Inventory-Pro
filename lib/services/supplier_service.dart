import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import '../core/database/database_helper.dart';
import '../models/supplier_model.dart';

class SupplierService {
  final DatabaseHelper _dbHelper = DatabaseHelper.instance;

  static final RegExp _emailRegex = RegExp(r'^[\w-.]+@([\w-]+\.)+[\w-]{2,4}$');

  void validateSupplierData(SupplierModel supplier) {
    if (supplier.name.trim().isEmpty) {
      throw Exception('Supplier Name is required.');
    }

    final phone = supplier.effectivePhone.trim();
    if (phone.isNotEmpty && !RegExp(r'^\+?[\d\s\-()]{7,15}$').hasMatch(phone)) {
      throw Exception('Enter a valid phone number.');
    }

    final email = (supplier.email ?? '').trim();
    if (email.isNotEmpty && !_emailRegex.hasMatch(email)) {
      throw Exception('Enter a valid email address.');
    }
  }

  Future<String> generateNextSupplierCode([DatabaseExecutor? executor]) async {
    final db = executor ?? await _dbHelper.database;
    final result = await db.rawQuery('SELECT COUNT(*) as count FROM suppliers');
    final count = (result.first['count'] as int? ?? 0) + 1;
    return 'SUP-${count.toString().padLeft(5, '0')}';
  }

  Future<List<SupplierModel>> getAllSuppliers({
    String? query,
    String? statusFilter,
    String? sortBy = 'name_asc',
  }) async {
    final db = await _dbHelper.database;
    String whereClause = 's.is_deleted = 0';
    List<dynamic> whereArgs = [];

    if (query != null && query.trim().isNotEmpty) {
      final search = '%${query.trim().toLowerCase()}%';
      whereClause += ' AND (LOWER(s.name) LIKE ? OR LOWER(s.company_name) LIKE ? OR LOWER(s.phone) LIKE ? OR LOWER(s.supplier_code) LIKE ? OR LOWER(s.gstin) LIKE ?)';
      whereArgs.addAll([search, search, search, search, search]);
    }

    if (statusFilter != null && statusFilter.isNotEmpty && statusFilter != 'all') {
      whereClause += ' AND LOWER(s.status) = ?';
      whereArgs.add(statusFilter.toLowerCase());
    }

    String orderByClause = 's.name ASC';
    if (sortBy == 'name_desc') {
      orderByClause = 's.name DESC';
    } else if (sortBy == 'balance_desc') {
      orderByClause = 's.balance DESC';
    } else if (sortBy == 'balance_asc') {
      orderByClause = 's.balance ASC';
    } else if (sortBy == 'last_purchase') {
      orderByClause = 'last_purchase_date DESC';
    }

    final maps = await db.rawQuery('''
      SELECT 
        s.*,
        COALESCE(SUM(p.grand_total), 0.0) as total_purchases,
        COALESCE(SUM(p.paid_amount), 0.0) as total_paid,
        COALESCE(SUM(p.grand_total - p.paid_amount), 0.0) as outstanding_balance,
        MAX(p.purchase_date) as last_purchase_date,
        (SELECT COALESCE(SUM(pr.refund_amount), 0.0) FROM purchase_returns pr WHERE pr.supplier_id = s.id) as total_returns
      FROM suppliers s
      LEFT JOIN purchases p ON s.id = p.supplier_id AND p.purchase_status != 'Cancelled'
      WHERE $whereClause
      GROUP BY s.id
      ORDER BY $orderByClause
    ''', whereArgs);

    return maps.map((m) => SupplierModel.fromMap(m)).toList();
  }

  Future<SupplierModel?> getSupplierById(int id) async {
    final db = await _dbHelper.database;
    final maps = await db.rawQuery('''
      SELECT 
        s.*,
        COALESCE(SUM(p.grand_total), 0.0) as total_purchases,
        COALESCE(SUM(p.paid_amount), 0.0) as total_paid,
        COALESCE(SUM(p.grand_total - p.paid_amount), 0.0) as outstanding_balance,
        MAX(p.purchase_date) as last_purchase_date,
        (SELECT COALESCE(SUM(pr.refund_amount), 0.0) FROM purchase_returns pr WHERE pr.supplier_id = s.id) as total_returns
      FROM suppliers s
      LEFT JOIN purchases p ON s.id = p.supplier_id AND p.purchase_status != 'Cancelled'
      WHERE s.id = ? AND s.is_deleted = 0
      GROUP BY s.id
    ''', [id]);

    if (maps.isEmpty) return null;
    return SupplierModel.fromMap(maps.first);
  }

  Future<int> insertSupplier(SupplierModel supplier) async {
    validateSupplierData(supplier);
    final db = await _dbHelper.database;

    return await db.transaction<int>((txn) async {
      final suppCode = (supplier.supplierCode != null && supplier.supplierCode!.trim().isNotEmpty)
          ? supplier.supplierCode!.trim()
          : await generateNextSupplierCode(txn);

      final supplierToInsert = supplier.copyWith(
        supplierCode: suppCode,
        balance: supplier.openingBalance,
      );

      final now = DateTime.now().toIso8601String();
      final id = await txn.insert('suppliers', supplierToInsert.toMap());

      if (supplier.openingBalance != 0.0) {
        await txn.insert('supplier_ledger', {
          'supplier_id': id,
          'transaction_type': 'Opening Balance',
          'amount': supplier.openingBalance,
          'description': 'Opening Balance recorded',
          'balance_after': supplier.openingBalance,
          'transaction_date': now,
          'created_at': now,
        });
      }

      return id;
    });
  }

  Future<bool> updateSupplier(SupplierModel supplier) async {
    validateSupplierData(supplier);
    final db = await _dbHelper.database;
    final rows = await db.update(
      'suppliers',
      supplier.toMap(),
      where: 'id = ?',
      whereArgs: [supplier.id],
    );
    return rows > 0;
  }

  Future<bool> deleteSupplier(int id) async {
    final db = await _dbHelper.database;

    final purchases = await db.query('purchases', where: 'supplier_id = ?', whereArgs: [id]);
    if (purchases.isNotEmpty) {
      final now = DateTime.now().toIso8601String();
      await db.update(
        'suppliers',
        {'status': 'archived', 'updated_at': now},
        where: 'id = ?',
        whereArgs: [id],
      );
      throw Exception('Supplier is linked to ${purchases.length} purchase record(s). Supplier status has been changed to "Archived" instead of deletion.');
    }

    final now = DateTime.now().toIso8601String();
    final rows = await db.update(
      'suppliers',
      {'is_deleted': 1, 'status': 'archived', 'updated_at': now},
      where: 'id = ?',
      whereArgs: [id],
    );
    return rows > 0;
  }

  Future<bool> archiveSupplier(int id) async {
    final db = await _dbHelper.database;
    final now = DateTime.now().toIso8601String();
    final rows = await db.update(
      'suppliers',
      {'status': 'archived', 'updated_at': now},
      where: 'id = ?',
      whereArgs: [id],
    );
    return rows > 0;
  }
}
