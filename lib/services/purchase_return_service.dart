import 'dart:math' as math;
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import '../core/database/database_helper.dart';
import '../models/purchase_return_model.dart';

class PurchaseReturnService {
  final DatabaseHelper _dbHelper = DatabaseHelper.instance;

  Future<String> generateNextReturnNumber([DatabaseExecutor? executor]) async {
    final db = executor ?? await _dbHelper.database;
    final result = await db.rawQuery('SELECT COUNT(*) as count FROM purchase_returns');
    final count = (result.first['count'] as int? ?? 0) + 1;
    return 'PRET-${count.toString().padLeft(5, '0')}';
  }

  Future<List<PurchaseReturnModel>> getReturnsForSupplier(int supplierId) async {
    final db = await _dbHelper.database;
    final maps = await db.rawQuery('''
      SELECT pr.*, s.name as supplier_name, p.purchase_number
      FROM purchase_returns pr
      LEFT JOIN suppliers s ON pr.supplier_id = s.id
      LEFT JOIN purchases p ON pr.purchase_id = p.id
      WHERE pr.supplier_id = ?
      ORDER BY pr.return_date DESC, pr.id DESC
    ''', [supplierId]);

    List<PurchaseReturnModel> returnsList = [];
    for (var m in maps) {
      final returnId = m['id'] as int;
      final itemMaps = await db.rawQuery('''
        SELECT pri.*, p.name as product_name, p.sku as product_sku
        FROM purchase_return_items pri
        LEFT JOIN products p ON pri.product_id = p.id
        WHERE pri.return_id = ?
      ''', [returnId]);

      final items = itemMaps.map((im) => PurchaseReturnItemModel.fromMap(im)).toList();
      returnsList.add(PurchaseReturnModel.fromMap(m, items: items));
    }

    return returnsList;
  }

  Future<List<PurchaseReturnModel>> getAllReturns({
    String? query,
    String? startDate,
    String? endDate,
  }) async {
    final db = await _dbHelper.database;
    String whereClause = '1 = 1';
    List<dynamic> whereArgs = [];

    if (query != null && query.trim().isNotEmpty) {
      final search = '%${query.trim().toLowerCase()}%';
      whereClause += ' AND (LOWER(pr.return_number) LIKE ? OR LOWER(s.name) LIKE ? OR LOWER(p.purchase_number) LIKE ?)';
      whereArgs.addAll([search, search, search]);
    }

    if (startDate != null && startDate.isNotEmpty) {
      whereClause += ' AND pr.return_date >= ?';
      whereArgs.add(startDate);
    }

    if (endDate != null && endDate.isNotEmpty) {
      whereClause += ' AND pr.return_date <= ?';
      whereArgs.add(endDate);
    }

    final maps = await db.rawQuery('''
      SELECT pr.*, s.name as supplier_name, p.purchase_number
      FROM purchase_returns pr
      LEFT JOIN suppliers s ON pr.supplier_id = s.id
      LEFT JOIN purchases p ON pr.purchase_id = p.id
      WHERE $whereClause
      ORDER BY pr.return_date DESC, pr.id DESC
    ''', whereArgs);

    List<PurchaseReturnModel> returnsList = [];
    for (var m in maps) {
      final returnId = m['id'] as int;
      final itemMaps = await db.rawQuery('''
        SELECT pri.*, p.name as product_name, p.sku as product_sku
        FROM purchase_return_items pri
        LEFT JOIN products p ON pri.product_id = p.id
        WHERE pri.return_id = ?
      ''', [returnId]);

      final items = itemMaps.map((im) => PurchaseReturnItemModel.fromMap(im)).toList();
      returnsList.add(PurchaseReturnModel.fromMap(m, items: items));
    }

    return returnsList;
  }

  Future<int> createPurchaseReturn({
    required int purchaseId,
    required int supplierId,
    required String returnDate,
    required List<PurchaseReturnItemModel> returnItems,
    String? creditNoteNumber,
    String? notes,
    required int userId,
    String refundMethod = 'Account Credit',
  }) async {
    if (returnItems.isEmpty) {
      throw Exception('Select at least one product to return.');
    }

    final db = await _dbHelper.database;

    return await db.transaction<int>((txn) async {
      final purResult = await txn.query('purchases', where: 'id = ?', whereArgs: [purchaseId]);
      if (purResult.isEmpty) throw Exception('Purchase not found.');

      final purMap = purResult.first;
      final purNumber = purMap['purchase_number'] as String? ?? 'PUR';

      final prevReturnedMaps = await txn.rawQuery('''
        SELECT pri.product_id, SUM(pri.return_quantity) as total_returned
        FROM purchase_return_items pri
        JOIN purchase_returns pr ON pri.return_id = pr.id
        WHERE pr.purchase_id = ?
        GROUP BY pri.product_id
      ''', [purchaseId]);

      final prevReturnedMap = <int, double>{};
      for (var r in prevReturnedMaps) {
        prevReturnedMap[r['product_id'] as int] = (r['total_returned'] as num? ?? 0.0).toDouble();
      }

      final purItemsMap = await txn.query('purchase_items', where: 'purchase_id = ?', whereArgs: [purchaseId]);
      final purItemQtyMap = <int, double>{};

      for (var pi in purItemsMap) {
        final qtyRec = (pi['quantity_received'] as num? ?? 0.0).toDouble();
        final qtyOrd = (pi['quantity_ordered'] as num? ?? pi['quantity'] as num? ?? 0.0).toDouble();
        final effectiveRec = (qtyRec > 0) ? qtyRec : (qtyOrd > 0 ? qtyOrd : 0.0);
        final prodId = pi['product_id'] as int;
        purItemQtyMap[prodId] = (purItemQtyMap[prodId] ?? 0.0) + effectiveRec;
      }

      double totalRefund = 0.0;

      for (var rItem in returnItems) {
        if (rItem.returnQuantity <= 0) continue;

        final receivedQty = purItemQtyMap[rItem.productId] ?? 0.0;
        final alreadyReturned = prevReturnedMap[rItem.productId] ?? 0.0;
        final eligible = (receivedQty - alreadyReturned) > 0 ? (receivedQty - alreadyReturned) : 0.0;

        if (eligible <= 0) {
          throw Exception('No remaining eligible purchased quantity to return for product ID ${rItem.productId}.');
        }

        final prods = await txn.query('products', where: 'id = ?', whereArgs: [rItem.productId]);
        if (prods.isEmpty) throw Exception('Product ID ${rItem.productId} not found.');
        final currentStock = (prods.first['current_stock'] as num).toDouble();
        final maxAllowed = math.min(eligible, currentStock);

        if (rItem.returnQuantity > maxAllowed + 0.001) {
          throw Exception('Return quantity (${rItem.returnQuantity}) exceeds available stock ($maxAllowed). Items already sold to customers cannot be returned.');
        }

        totalRefund += rItem.totalAmount;
      }

      final now = DateTime.now().toIso8601String();
      final retNumber = await generateNextReturnNumber(txn);

      final returnId = await txn.insert('purchase_returns', {
        'return_number': retNumber,
        'purchase_id': purchaseId,
        'supplier_id': supplierId,
        'return_date': returnDate,
        'refund_amount': totalRefund,
        'credit_note_number': creditNoteNumber,
        'notes': notes,
        'created_by': userId,
        'created_at': now,
      });

      for (var rItem in returnItems) {
        if (rItem.returnQuantity <= 0) continue;

        await txn.insert('purchase_return_items', {
          'return_id': returnId,
          'product_id': rItem.productId,
          'return_quantity': rItem.returnQuantity,
          'unit_price': rItem.unitPrice,
          'tax_amount': rItem.taxAmount,
          'total_amount': rItem.totalAmount,
          'return_reason': rItem.returnReason,
        });

        final prods = await txn.query('products', where: 'id = ?', whereArgs: [rItem.productId]);
        if (prods.isNotEmpty) {
          final currentStock = (prods.first['current_stock'] as num).toDouble();
          final newStock = currentStock - rItem.returnQuantity;

          await txn.update(
            'products',
            {'current_stock': newStock < 0 ? 0 : newStock, 'updated_at': now},
            where: 'id = ?',
            whereArgs: [rItem.productId],
          );

          await txn.insert('stock_transactions', {
            'product_id': rItem.productId,
            'transaction_type': 'Purchase Return',
            'quantity': -rItem.returnQuantity,
            'quantity_in': 0.0,
            'quantity_out': rItem.returnQuantity,
            'previous_balance': currentStock,
            'new_balance': newStock < 0 ? 0 : newStock,
            'reference_type': 'purchase_return',
            'reference_id': returnId,
            'notes': 'Purchase Return #$retNumber for Purchase #$purNumber (${rItem.returnReason ?? ''})',
            'warehouse_id': 1,
            'created_by': userId,
            'created_at': now,
          });
        }
      }

      final supps = await txn.query('suppliers', where: 'id = ?', whereArgs: [supplierId]);
      if (supps.isNotEmpty) {
        final currentBal = (supps.first['balance'] as num).toDouble();
        final newBal = currentBal - totalRefund;

        await txn.update(
          'suppliers',
          {'balance': newBal, 'updated_at': now},
          where: 'id = ?',
          whereArgs: [supplierId],
        );

        await txn.insert('supplier_ledger', {
          'supplier_id': supplierId,
          'transaction_type': 'Purchase Return',
          'amount': -totalRefund,
          'reference_id': returnId,
          'description': 'Purchase Return #$retNumber ($refundMethod Refund / Credit Note: ${creditNoteNumber ?? 'N/A'})',
          'balance_after': newBal,
          'transaction_date': now,
          'created_at': now,
        });
      }

      if (refundMethod == 'Cash' || refundMethod == 'Bank') {
        await txn.insert('payment_transactions', {
          'payment_type': 'Purchase Return Refund',
          'amount': totalRefund,
          'payment_method': refundMethod,
          'payment_date': now,
          'supplier_id': supplierId,
          'reference_id': returnId,
          'notes': 'Refund received for Purchase Return #$retNumber',
          'created_at': now,
        });

        if (refundMethod == 'Cash') {
          final cbRes = await txn.rawQuery('SELECT running_cash_balance FROM cash_book ORDER BY id DESC LIMIT 1');
          final currentCash = cbRes.isNotEmpty ? (cbRes.first['running_cash_balance'] as num? ?? 0.0).toDouble() : 0.0;
          final newCash = currentCash + totalRefund;
          await txn.insert('cash_book', {
            'transaction_type': 'Purchase Return Refund',
            'cash_in': totalRefund,
            'cash_out': 0.0,
            'running_cash_balance': newCash,
            'description': 'Cash refund received for Purchase Return #$retNumber',
            'transaction_date': now,
            'created_at': now,
          });
        }
      }

      return returnId;
    });
  }
}
