import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import '../core/database/database_helper.dart';
import '../models/supplier_payment_model.dart';

class SupplierPaymentService {
  final DatabaseHelper _dbHelper = DatabaseHelper.instance;

  Future<String> generateNextPaymentNumber([DatabaseExecutor? executor]) async {
    final db = executor ?? await _dbHelper.database;
    final result = await db.rawQuery('SELECT COUNT(*) as count FROM supplier_payments');
    final count = (result.first['count'] as int? ?? 0) + 1;
    return 'SPAY-${count.toString().padLeft(5, '0')}';
  }

  Future<List<SupplierPaymentModel>> getPaymentsForSupplier(int supplierId) async {
    final db = await _dbHelper.database;
    final maps = await db.rawQuery('''
      SELECT sp.*, s.name as supplier_name, p.purchase_number
      FROM supplier_payments sp
      LEFT JOIN suppliers s ON sp.supplier_id = s.id
      LEFT JOIN purchases p ON sp.purchase_id = p.id
      WHERE sp.supplier_id = ?
      ORDER BY sp.payment_date DESC, sp.id DESC
    ''', [supplierId]);

    return maps.map((m) => SupplierPaymentModel.fromMap(m)).toList();
  }

  Future<List<SupplierPaymentModel>> getAllPayments({
    String? query,
    String? startDate,
    String? endDate,
  }) async {
    final db = await _dbHelper.database;
    String whereClause = '1 = 1';
    List<dynamic> whereArgs = [];

    if (query != null && query.trim().isNotEmpty) {
      final search = '%${query.trim().toLowerCase()}%';
      whereClause += ' AND (LOWER(sp.payment_number) LIKE ? OR LOWER(s.name) LIKE ? OR LOWER(p.purchase_number) LIKE ?)';
      whereArgs.addAll([search, search, search]);
    }

    if (startDate != null && startDate.isNotEmpty) {
      whereClause += ' AND sp.payment_date >= ?';
      whereArgs.add(startDate);
    }

    if (endDate != null && endDate.isNotEmpty) {
      whereClause += ' AND sp.payment_date <= ?';
      whereArgs.add(endDate);
    }

    final maps = await db.rawQuery('''
      SELECT sp.*, s.name as supplier_name, p.purchase_number
      FROM supplier_payments sp
      LEFT JOIN suppliers s ON sp.supplier_id = s.id
      LEFT JOIN purchases p ON sp.purchase_id = p.id
      WHERE $whereClause
      ORDER BY sp.payment_date DESC, sp.id DESC
    ''', whereArgs);

    return maps.map((m) => SupplierPaymentModel.fromMap(m)).toList();
  }

  Future<int> recordPayment({
    required int supplierId,
    int? purchaseId,
    required double amount,
    required String paymentMethod,
    String? transactionReference,
    String? notes,
    required int userId,
    bool isAdvance = false,
  }) async {
    if (amount <= 0) {
      throw Exception('Payment amount must be greater than zero.');
    }

    final db = await _dbHelper.database;

    return await db.transaction<int>((txn) async {
      final supps = await txn.query('suppliers', where: 'id = ? AND is_deleted = 0', whereArgs: [supplierId]);
      if (supps.isEmpty) throw Exception('Supplier not found.');

      final supplierName = supps.first['name'] as String? ?? 'Supplier';
      final currentBalance = (supps.first['balance'] as num).toDouble();

      double maxAllowed = currentBalance;
      if (purchaseId != null) {
        final purMap = await txn.query('purchases', where: 'id = ?', whereArgs: [purchaseId]);
        if (purMap.isNotEmpty) {
          final grandTotal = (purMap.first['grand_total'] as num).toDouble();
          final paidAmount = (purMap.first['paid_amount'] as num).toDouble();
          final due = grandTotal - paidAmount;
          maxAllowed = due > 0 ? due : 0.0;
        }
      }

      // Check max allowed constraint unless explicitly recorded as an Advance
      if (!isAdvance && purchaseId != null && amount > maxAllowed + 0.01) {
        throw Exception('Payment amount (${amount.toStringAsFixed(2)}) exceeds the purchase due amount (${maxAllowed.toStringAsFixed(2)}). Record as Advance Payment if intended.');
      }

      final now = DateTime.now().toIso8601String();
      final paymentNum = await generateNextPaymentNumber(txn);

      // 1. Insert Supplier Payment Record
      final paymentId = await txn.insert('supplier_payments', {
        'payment_number': paymentNum,
        'supplier_id': supplierId,
        'purchase_id': purchaseId,
        'payment_date': now,
        'amount': amount,
        'payment_method': paymentMethod,
        'transaction_reference': transactionReference,
        'notes': notes,
        'created_by': userId,
        'created_at': now,
      });

      // 2. Update Supplier Balance
      final newBalance = currentBalance - amount;
      await txn.update(
        'suppliers',
        {'balance': newBalance, 'updated_at': now},
        where: 'id = ?',
        whereArgs: [supplierId],
      );

      // 3. Update Purchase Paid Amount if linked to specific purchase or auto-allocate FIFO for general payments
      if (purchaseId != null) {
        final purMap = await txn.query('purchases', where: 'id = ?', whereArgs: [purchaseId]);
        if (purMap.isNotEmpty) {
          final currentPaid = (purMap.first['paid_amount'] as num).toDouble();
          final grandTotal = (purMap.first['grand_total'] as num).toDouble();
          final newPaid = currentPaid + amount;

          String paymentStatus = 'Unpaid';
          if (newPaid >= grandTotal - 0.01) {
            paymentStatus = 'Paid';
          } else if (newPaid > 0) {
            paymentStatus = 'Partially Paid';
          }

          await txn.update(
            'purchases',
            {
              'paid_amount': newPaid,
              'payment_status': paymentStatus,
              'updated_at': now,
            },
            where: 'id = ?',
            whereArgs: [purchaseId],
          );
        }
      } else if (!isAdvance) {
        double remainingPayment = amount;
        final unpaidPurchases = await txn.query(
          'purchases',
          where: "supplier_id = ? AND payment_status NOT IN (?, ?) AND COALESCE(purchase_status, '') NOT IN (?, ?)",
          whereArgs: [supplierId, 'Paid', 'Cancelled', 'Cancelled', 'Draft'],
          orderBy: 'purchase_date ASC, id ASC',
        );

        for (var pur in unpaidPurchases) {
          if (remainingPayment <= 0.001) break;

          final purId = pur['id'] as int;
          final grandTotal = (pur['grand_total'] as num).toDouble();
          final currentPaid = (pur['paid_amount'] as num).toDouble();
          final due = grandTotal - currentPaid;

          if (due <= 0.001) continue;

          final allocAmount = remainingPayment >= due ? due : remainingPayment;
          final newPaid = currentPaid + allocAmount;
          remainingPayment -= allocAmount;

          String paymentStatus = 'Unpaid';
          if (newPaid >= grandTotal - 0.01) {
            paymentStatus = 'Paid';
          } else if (newPaid > 0) {
            paymentStatus = 'Partially Paid';
          }

          await txn.update(
            'purchases',
            {
              'paid_amount': newPaid,
              'payment_status': paymentStatus,
              'updated_at': now,
            },
            where: 'id = ?',
            whereArgs: [purId],
          );
        }
      }

      // 4. Supplier Ledger Entry
      await txn.insert('supplier_ledger', {
        'supplier_id': supplierId,
        'transaction_type': isAdvance ? 'Supplier Advance Payment' : 'Supplier Payment',
        'amount': amount,
        'reference_id': paymentId,
        'description': notes ?? 'Payment via $paymentMethod ($paymentNum)',
        'balance_after': newBalance,
        'transaction_date': now,
        'created_at': now,
      });

      // 5. Payment Transactions
      await txn.insert('payment_transactions', {
        'reference_type': 'supplier_payment',
        'reference_id': paymentId,
        'payment_method': paymentMethod,
        'amount': amount,
        'transaction_reference': transactionReference ?? paymentNum,
        'payment_date': now,
        'created_by': userId,
        'created_at': now,
      });

      // 6. Cash Book Entry if Cash
      if (paymentMethod == 'Cash') {
        final lastCashResult = await txn.rawQuery('SELECT running_cash_balance FROM cash_book ORDER BY id DESC LIMIT 1');
        final currentCash = lastCashResult.isNotEmpty ? (lastCashResult.first['running_cash_balance'] as num).toDouble() : 0.0;
        final newCash = currentCash - amount;

        await txn.insert('cash_book', {
          'entry_date': now,
          'entry_type': 'Cash Out',
          'amount': amount,
          'reference_type': 'supplier_payment',
          'reference_id': paymentId,
          'description': 'Supplier Payment to $supplierName (#$paymentNum)',
          'running_cash_balance': newCash,
          'created_by': userId,
          'created_at': now,
        });
      }

      return paymentId;
    });
  }
}
