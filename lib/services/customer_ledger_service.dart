import '../core/database/database_helper.dart';
import '../models/customer_ledger_model.dart';

class CustomerLedgerService {
  final DatabaseHelper _dbHelper = DatabaseHelper.instance;

  Future<List<CustomerLedgerModel>> getLedgerForCustomer(int customerId) async {
    final db = await _dbHelper.database;
    final maps = await db.query(
      'customer_ledger',
      where: 'customer_id = ?',
      whereArgs: [customerId],
      orderBy: 'transaction_date DESC, id DESC',
    );
    return maps.map((m) => CustomerLedgerModel.fromMap(m)).toList();
  }

  Future<bool> recordCustomerPayment({
    required int customerId,
    required double amount,
    required String paymentMethod,
    String? description,
    required int userId,
  }) async {
    final db = await _dbHelper.database;

    return await db.transaction<bool>((txn) async {
      final custs = await txn.query('customers', where: 'id = ?', whereArgs: [customerId]);
      if (custs.isEmpty) throw Exception('Customer not found');

      final currentBalance = (custs.first['balance'] as num).toDouble();
      final newBalance = currentBalance - amount;
      final now = DateTime.now().toIso8601String();

      await txn.update(
        'customers',
        {'balance': newBalance, 'updated_at': now},
        where: 'id = ?',
        whereArgs: [customerId],
      );

      final ledgerId = await txn.insert('customer_ledger', {
        'customer_id': customerId,
        'transaction_type': 'Payment Received',
        'amount': amount,
        'description': description ?? 'Payment Received via $paymentMethod',
        'balance_after': newBalance,
        'transaction_date': now,
        'created_at': now,
      });

      await txn.insert('payment_transactions', {
        'reference_type': 'customer_due',
        'reference_id': ledgerId,
        'payment_method': paymentMethod,
        'amount': amount,
        'transaction_reference': description,
        'payment_date': now,
        'created_by': userId,
        'created_at': now,
      });

      if (paymentMethod == 'Cash') {
        final lastCashResult = await txn.rawQuery('SELECT running_cash_balance FROM cash_book ORDER BY id DESC LIMIT 1');
        final currentCash = lastCashResult.isNotEmpty ? (lastCashResult.first['running_cash_balance'] as num).toDouble() : 0.0;
        final newCash = currentCash + amount;

        await txn.insert('cash_book', {
          'entry_date': now,
          'entry_type': 'Cash Received',
          'amount': amount,
          'reference_type': 'customer_payment',
          'reference_id': ledgerId,
          'description': 'Payment from Customer ID #$customerId',
          'running_cash_balance': newCash,
          'created_by': userId,
          'created_at': now,
        });
      }

      return true;
    });
  }
}
