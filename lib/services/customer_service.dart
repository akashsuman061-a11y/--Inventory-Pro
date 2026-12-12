import '../core/database/database_helper.dart';
import '../models/customer_model.dart';

class CustomerService {
  final DatabaseHelper _dbHelper = DatabaseHelper.instance;

  Future<List<CustomerModel>> getAllCustomers({String? query}) async {
    final db = await _dbHelper.database;
    String whereClause = 'is_deleted = 0';
    List<dynamic> whereArgs = [];

    if (query != null && query.trim().isNotEmpty) {
      final search = '%${query.trim().toLowerCase()}%';
      whereClause += ' AND (LOWER(name) LIKE ? OR LOWER(phone) LIKE ? OR LOWER(email) LIKE ? OR LOWER(city) LIKE ?)';
      whereArgs.addAll([search, search, search, search]);
    }

    final maps = await db.query(
      'customers',
      where: whereClause,
      whereArgs: whereArgs,
      orderBy: 'name ASC',
    );

    return maps.map((m) => CustomerModel.fromMap(m)).toList();
  }

  Future<CustomerModel?> getCustomerById(int id) async {
    final db = await _dbHelper.database;
    final maps = await db.query(
      'customers',
      where: 'id = ? AND is_deleted = 0',
      whereArgs: [id],
    );
    if (maps.isEmpty) return null;
    return CustomerModel.fromMap(maps.first);
  }

  Future<int> insertCustomer(CustomerModel customer) async {
    final db = await _dbHelper.database;

    // Duplicate mobile validation
    if (customer.phone != null && customer.phone!.trim().isNotEmpty) {
      final existing = await db.query(
        'customers',
        where: 'phone = ? AND is_deleted = 0',
        whereArgs: [customer.phone!.trim()],
      );
      if (existing.isNotEmpty) {
        throw Exception('A customer with mobile number "${customer.phone}" already exists.');
      }
    }

    return await db.insert('customers', customer.toMap());
  }

  Future<bool> updateCustomer(CustomerModel customer) async {
    final db = await _dbHelper.database;

    // Duplicate mobile validation (excluding self)
    if (customer.phone != null && customer.phone!.trim().isNotEmpty) {
      final existing = await db.query(
        'customers',
        where: 'phone = ? AND id != ? AND is_deleted = 0',
        whereArgs: [customer.phone!.trim(), customer.id],
      );
      if (existing.isNotEmpty) {
        throw Exception('Another active customer with mobile number "${customer.phone}" already exists.');
      }
    }

    final rows = await db.update(
      'customers',
      customer.toMap(),
      where: 'id = ?',
      whereArgs: [customer.id],
    );
    return rows > 0;
  }

  Future<bool> deleteCustomer(int id) async {
    final db = await _dbHelper.database;
    final now = DateTime.now().toIso8601String();
    final rows = await db.update(
      'customers',
      {'is_deleted': 1, 'updated_at': now},
      where: 'id = ?',
      whereArgs: [id],
    );
    return rows > 0;
  }

  Future<bool> recordPaymentCollection({
    required int customerId,
    required double amount,
    required String paymentMethod,
    String? reference,
    String? notes,
    required int userId,
  }) async {
    if (amount <= 0) {
      throw Exception('Payment amount must be greater than zero.');
    }

    final db = await _dbHelper.database;
    return await db.transaction<bool>((txn) async {
      final custMaps = await txn.query('customers', where: 'id = ?', whereArgs: [customerId]);
      if (custMaps.isEmpty) throw Exception('Customer not found.');

      final currentBalance = (custMaps.first['balance'] as num).toDouble();
      final newBalance = (currentBalance - amount).clamp(0.0, double.infinity);
      final now = DateTime.now().toIso8601String();

      // Update customer balance
      await txn.update(
        'customers',
        {'balance': newBalance, 'updated_at': now},
        where: 'id = ?',
        whereArgs: [customerId],
      );

      // Record customer ledger entry
      await txn.insert('customer_ledger', {
        'customer_id': customerId,
        'transaction_type': 'Payment Received',
        'amount': amount,
        'description': notes ?? 'Payment Received via $paymentMethod',
        'balance_after': newBalance,
        'transaction_date': now,
        'created_at': now,
      });

      // Record payment transaction
      await txn.insert('payment_transactions', {
        'reference_type': 'customer_payment',
        'reference_id': customerId,
        'payment_method': paymentMethod,
        'amount': amount,
        'transaction_reference': reference,
        'payment_date': now,
        'created_by': userId,
        'created_at': now,
      });

      // Record in cash book if physical cash
      if (paymentMethod == 'Cash') {
        final lastCashResult = await txn.rawQuery(
          'SELECT running_cash_balance FROM cash_book ORDER BY id DESC LIMIT 1',
        );
        final currentCash = lastCashResult.isNotEmpty
            ? (lastCashResult.first['running_cash_balance'] as num).toDouble()
            : 0.0;
        final newCash = currentCash + amount;

        await txn.insert('cash_book', {
          'entry_date': now,
          'entry_type': 'Customer Payment',
          'amount': amount,
          'reference_type': 'customer',
          'reference_id': customerId,
          'description': 'Payment Collection from Customer #$customerId',
          'running_cash_balance': newCash,
          'created_by': userId,
          'created_at': now,
        });
      }

      return true;
    });
  }

  Future<List<Map<String, dynamic>>> getCustomerLedger(int customerId) async {
    final db = await _dbHelper.database;
    return await db.query(
      'customer_ledger',
      where: 'customer_id = ?',
      whereArgs: [customerId],
      orderBy: 'id DESC',
    );
  }

  Future<List<CustomerModel>> getOverdueCustomers() async {
    final db = await _dbHelper.database;
    final maps = await db.rawQuery('''
      SELECT * FROM customers
      WHERE is_deleted = 0 AND balance > 0
      ORDER BY balance DESC
    ''');
    return maps.map((m) => CustomerModel.fromMap(m)).toList();
  }
}
