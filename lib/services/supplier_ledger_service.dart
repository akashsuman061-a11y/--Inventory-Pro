import '../core/database/database_helper.dart';
import '../models/supplier_ledger_model.dart';

class SupplierLedgerService {
  final DatabaseHelper _dbHelper = DatabaseHelper.instance;

  Future<List<SupplierLedgerModel>> getLedgerForSupplier(int supplierId) async {
    final db = await _dbHelper.database;
    final maps = await db.query(
      'supplier_ledger',
      where: 'supplier_id = ?',
      whereArgs: [supplierId],
      orderBy: 'transaction_date DESC, id DESC',
    );
    return maps.map((m) => SupplierLedgerModel.fromMap(m)).toList();
  }

  Future<bool> recordSupplierPayment({
    required int supplierId,
    required double amount,
    required String paymentMethod,
    String? description,
    required int userId,
  }) async {
    final db = await _dbHelper.database;

    return await db.transaction<bool>((txn) async {
      final supps = await txn.query('suppliers', where: 'id = ?', whereArgs: [supplierId]);
      if (supps.isEmpty) throw Exception('Supplier not found');

      final currentBalance = (supps.first['balance'] as num).toDouble();
      final newBalance = currentBalance - amount;
      final now = DateTime.now().toIso8601String();

      await txn.update(
        'suppliers',
        {'balance': newBalance, 'updated_at': now},
        where: 'id = ?',
        whereArgs: [supplierId],
      );

      final ledgerId = await txn.insert('supplier_ledger', {
        'supplier_id': supplierId,
        'transaction_type': 'Supplier Payment',
        'amount': amount,
        'description': description ?? 'Payment to Supplier via $paymentMethod',
        'balance_after': newBalance,
        'transaction_date': now,
        'created_at': now,
      });

      await txn.insert('payment_transactions', {
        'reference_type': 'supplier_due',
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
        final newCash = currentCash - amount;

        await txn.insert('cash_book', {
          'entry_date': now,
          'entry_type': 'Cash Out',
          'amount': amount,
          'reference_type': 'supplier_payment',
          'reference_id': ledgerId,
          'description': 'Payment to Supplier ID #$supplierId',
          'running_cash_balance': newCash,
          'created_by': userId,
          'created_at': now,
        });
      }

      return true;
    });
  }
}
