import 'dart:math' as math;
import '../core/database/database_helper.dart';
import '../models/payment_transaction_model.dart';
import '../models/sale_model.dart';
import 'batch_service.dart';

class SaleService {
  final DatabaseHelper _dbHelper = DatabaseHelper.instance;
  final BatchService _batchService = BatchService();

  Future<List<SaleModel>> getAllSales({
    String? query,
    String? statusFilter,
    String? startDate,
    String? endDate,
    int? customerId,
    String? pricingTypeFilter,
  }) async {
    final db = await _dbHelper.database;
    String whereClause = '1 = 1';
    List<dynamic> whereArgs = [];

    if (query != null && query.trim().isNotEmpty) {
      final search = '%${query.trim().toLowerCase()}%';
      whereClause += ' AND (LOWER(s.invoice_number) LIKE ? OR LOWER(COALESCE(c.name,\'\')) LIKE ?)';
      whereArgs.addAll([search, search]);
    }

    if (statusFilter != null && statusFilter.isNotEmpty && statusFilter != 'All') {
      whereClause += ' AND s.payment_status = ?';
      whereArgs.add(statusFilter);
    }

    if (pricingTypeFilter != null && pricingTypeFilter.isNotEmpty && pricingTypeFilter != 'All') {
      whereClause += ' AND s.pricing_type = ?';
      whereArgs.add(pricingTypeFilter);
    }

    if (startDate != null && startDate.isNotEmpty) {
      whereClause += ' AND s.sale_date >= ?';
      whereArgs.add(startDate);
    }

    if (endDate != null && endDate.isNotEmpty) {
      whereClause += ' AND s.sale_date <= ?';
      whereArgs.add('${endDate}T23:59:59');
    }

    if (customerId != null) {
      whereClause += ' AND s.customer_id = ?';
      whereArgs.add(customerId);
    }

    final maps = await db.rawQuery('''
      SELECT s.*, c.name as customer_name, u.name as created_by_name
      FROM sales s
      LEFT JOIN customers c ON s.customer_id = c.id
      LEFT JOIN users u ON s.created_by = u.id
      WHERE $whereClause
      ORDER BY s.sale_date DESC, s.id DESC
    ''', whereArgs);

    List<SaleModel> sales = [];
    for (var map in maps) {
      final saleId = map['id'] as int;
      final itemMaps = await db.rawQuery('''
        SELECT si.*, pr.name as product_name, pr.sku as product_sku
        FROM sale_items si
        LEFT JOIN products pr ON si.product_id = pr.id
        WHERE si.sale_id = ?
      ''', [saleId]);

      final paymentMaps = await db.query(
        'payment_transactions',
        where: 'reference_type = ? AND reference_id = ?',
        whereArgs: ['sale', saleId],
        orderBy: 'id ASC',
      );

      final items = itemMaps.map((im) => SaleItemModel.fromMap(im)).toList();
      final payments = paymentMaps.map((pm) => PaymentTransactionModel.fromMap(pm)).toList();
      sales.add(SaleModel.fromMap(map, items: items, payments: payments));
    }

    return sales;
  }

  Future<SaleModel?> getSaleById(int saleId) async {
    final db = await _dbHelper.database;
    final maps = await db.rawQuery('''
      SELECT s.*, c.name as customer_name, u.name as created_by_name
      FROM sales s
      LEFT JOIN customers c ON s.customer_id = c.id
      LEFT JOIN users u ON s.created_by = u.id
      WHERE s.id = ?
    ''', [saleId]);

    if (maps.isEmpty) return null;

    final itemMaps = await db.rawQuery('''
      SELECT si.*, pr.name as product_name, pr.sku as product_sku
      FROM sale_items si
      LEFT JOIN products pr ON si.product_id = pr.id
      WHERE si.sale_id = ?
    ''', [saleId]);

    final paymentMaps = await db.query(
      'payment_transactions',
      where: 'reference_type = ? AND reference_id = ?',
      whereArgs: ['sale', saleId],
      orderBy: 'id ASC',
    );

    final items = itemMaps.map((im) => SaleItemModel.fromMap(im)).toList();
    final payments = paymentMaps.map((pm) => PaymentTransactionModel.fromMap(pm)).toList();
    return SaleModel.fromMap(maps.first, items: items, payments: payments);
  }

  /// Atomically generate the next invoice number using the invoice_sequence table.
  /// This prevents duplicate numbers even with concurrent access.
  Future<String> generateNextInvoiceNumber() async {
    final db = await _dbHelper.database;
    return await db.transaction<String>((txn) async {
      // Try the sequence table first (Phase 7 schema)
      try {
        final rows = await txn.rawQuery('SELECT id, prefix, last_number FROM invoice_sequence WHERE id = 1');
        if (rows.isNotEmpty) {
          final prefix = rows.first['prefix'] as String? ?? 'INV';
          final lastNum = (rows.first['last_number'] as int? ?? 0) + 1;
          await txn.rawUpdate('UPDATE invoice_sequence SET last_number = ? WHERE id = 1', [lastNum]);
          return '$prefix-${lastNum.toString().padLeft(5, '0')}';
        }
      } catch (_) {}

      // Fallback: count-based (pre-Phase 7 databases)
      final result = await txn.rawQuery('SELECT COUNT(*) as count FROM sales');
      final count = (result.first['count'] as int? ?? 0) + 1;
      return 'INV-${count.toString().padLeft(5, '0')}';
    });
  }

  Future<int> createSale(SaleModel sale, List<SaleItemModel> items) async {
    final db = await _dbHelper.database;

    return await db.transaction<int>((txn) async {
      // 1. Duplicate invoice number guard
      final dupCheck = await txn.query(
        'sales',
        where: 'invoice_number = ?',
        whereArgs: [sale.invoiceNumber],
      );
      if (dupCheck.isNotEmpty) {
        throw Exception('Invoice #${sale.invoiceNumber} already exists. Duplicate checkout prevented.');
      }

      // 2. Stock availability validation (non-expired, non-damaged batches)
      for (var item in items) {
        final productMap = await txn.query(
          'products',
          where: 'id = ? AND is_deleted = 0',
          whereArgs: [item.productId],
        );
        if (productMap.isEmpty) {
          throw Exception('Product ID ${item.productId} not found.');
        }
        final productName = productMap.first['name'] as String;
        final currentStock = (productMap.first['current_stock'] as num).toDouble();

        if (currentStock < item.quantity) {
          throw Exception(
            'Insufficient stock for "$productName". Available: $currentStock, Required: ${item.quantity}',
          );
        }

        // Verify eligible (non-expired) batch stock is sufficient
        final nowStr = DateTime.now().toIso8601String().substring(0, 10);
        final batchRows = await txn.rawQuery('''
          SELECT SUM(available_quantity) as eligible_stock
          FROM product_batches
          WHERE product_id = ?
            AND status = 'active'
            AND available_quantity > 0
            AND (expiry_date IS NULL OR expiry_date = '' OR expiry_date >= ?)
        ''', [item.productId, nowStr]);

        final eligibleStockFromBatches = (batchRows.first['eligible_stock'] as num? ?? 0.0).toDouble();
        final eligibleStock = math.max(eligibleStockFromBatches, currentStock);
        if (eligibleStock < item.quantity) {
          throw Exception(
            'Insufficient stock for "$productName". '
            'Available: $eligibleStock, Required: ${item.quantity}',
          );
        }
      }

      // 3. Insert Sale Invoice
      final saleId = await txn.insert('sales', sale.toMap());
      final now = DateTime.now().toIso8601String();

      // 4. Process each line item
      for (var item in items) {
        final itemMap = item.toMap();
        itemMap['sale_id'] = saleId;
        await txn.insert('sale_items', itemMap);

        // Deduct overall stock
        await txn.rawUpdate('''
          UPDATE products 
          SET current_stock = current_stock - ?, updated_at = ?
          WHERE id = ?
        ''', [item.quantity, now, item.productId]);

        // Deduct FIFO/FEFO batch stock (excludes expired batches)
        await _batchService.deductFifoStock(item.productId, item.quantity, txn);

        // Record stock transaction log
        await txn.insert('stock_transactions', {
          'product_id': item.productId,
          'transaction_type': 'Sale',
          'quantity': -item.quantity,
          'quantity_out': item.quantity,
          'reference_type': 'sale',
          'reference_id': saleId,
          'notes': 'Sale Invoice #${sale.invoiceNumber}',
          'warehouse_id': 1,
          'created_by': sale.createdBy,
          'created_at': now,
        });
      }

      // 5. Record Payment Transactions
      double totalCashPaid = 0.0;
      if (sale.payments.isNotEmpty) {
        for (var p in sale.payments) {
          if (p.paymentMethod == 'Cash') totalCashPaid += p.amount;
          await txn.insert('payment_transactions', {
            'reference_type': 'sale',
            'reference_id': saleId,
            'payment_method': p.paymentMethod,
            'amount': p.amount,
            'transaction_reference': p.transactionReference?.isEmpty == true
                ? 'Invoice #${sale.invoiceNumber}'
                : (p.transactionReference ?? 'Invoice #${sale.invoiceNumber}'),
            'payment_date': now,
            'created_by': sale.createdBy,
            'created_at': now,
          });
        }
      } else if (sale.paidAmount > 0) {
        if (sale.paymentMethod == 'Cash') totalCashPaid = sale.paidAmount;
        await txn.insert('payment_transactions', {
          'reference_type': 'sale',
          'reference_id': saleId,
          'payment_method': sale.paymentMethod,
          'amount': sale.paidAmount,
          'transaction_reference': 'Invoice #${sale.invoiceNumber}',
          'payment_date': now,
          'created_by': sale.createdBy,
          'created_at': now,
        });
      }

      // 6. Customer Ledger – record outstanding as credit
      if (sale.customerId != null) {
        final dueAmount = sale.grandTotal - sale.paidAmount;
        if (dueAmount > 0.001) {
          final custResult = await txn.query('customers', where: 'id = ?', whereArgs: [sale.customerId]);
          if (custResult.isNotEmpty) {
            final currentCustBalance = (custResult.first['balance'] as num).toDouble();
            final newCustBalance = currentCustBalance + dueAmount;

            await txn.update(
              'customers',
              {'balance': newCustBalance, 'updated_at': now},
              where: 'id = ?',
              whereArgs: [sale.customerId],
            );

            await txn.insert('customer_ledger', {
              'customer_id': sale.customerId,
              'transaction_type': 'Credit Sale',
              'amount': dueAmount,
              'reference_id': saleId,
              'description': 'Credit Sale Invoice #${sale.invoiceNumber}',
              'balance_after': newCustBalance,
              'transaction_date': now,
              'created_at': now,
            });
          }
        }
      }

      // 7. Cash Book Entry (physical cash only)
      if (totalCashPaid > 0.001) {
        final lastCashResult = await txn.rawQuery(
          'SELECT running_cash_balance FROM cash_book ORDER BY id DESC LIMIT 1',
        );
        final currentCash = lastCashResult.isNotEmpty
            ? (lastCashResult.first['running_cash_balance'] as num).toDouble()
            : 0.0;
        final newCash = currentCash + totalCashPaid;

        await txn.insert('cash_book', {
          'entry_date': now,
          'entry_type': 'Cash Sale',
          'amount': totalCashPaid,
          'reference_type': 'sale',
          'reference_id': saleId,
          'description': 'Cash Sale Invoice #${sale.invoiceNumber}',
          'running_cash_balance': newCash,
          'created_by': sale.createdBy,
          'created_at': now,
        });
      }

      return saleId;
    });
  }

  Future<bool> cancelSale(int saleId, int userId) async {
    final db = await _dbHelper.database;

    return await db.transaction<bool>((txn) async {
      final sales = await txn.query('sales', where: 'id = ?', whereArgs: [saleId]);
      if (sales.isEmpty) return false;

      final sale = sales.first;
      if (sale['payment_status'] == 'Cancelled') {
        throw Exception('Sale is already cancelled.');
      }

      final items = await txn.query('sale_items', where: 'sale_id = ?', whereArgs: [saleId]);
      final now = DateTime.now().toIso8601String();

      for (var item in items) {
        final productId = item['product_id'] as int;
        final qty = (item['quantity'] as num).toDouble();
        final batchId = item['batch_id'] as int?;

        // Restore overall product stock
        await txn.rawUpdate('''
          UPDATE products 
          SET current_stock = current_stock + ?, updated_at = ?
          WHERE id = ?
        ''', [qty, now, productId]);

        // Restore batch stock (exact batch if recorded, else FIFO-restore using most recent depleted)
        if (batchId != null) {
          await txn.rawUpdate('''
            UPDATE product_batches
            SET available_quantity = available_quantity + ?,
                status = 'active',
                updated_at = ?
            WHERE id = ?
          ''', [qty, now, batchId]);
        } else {
          // Restore to the most recently depleted/reduced batch for this product
          final recentBatch = await txn.rawQuery('''
            SELECT id FROM product_batches
            WHERE product_id = ?
            ORDER BY id DESC
            LIMIT 1
          ''', [productId]);
          if (recentBatch.isNotEmpty) {
            final rbId = recentBatch.first['id'] as int;
            await txn.rawUpdate('''
              UPDATE product_batches
              SET available_quantity = available_quantity + ?,
                  status = 'active',
                  updated_at = ?
              WHERE id = ?
            ''', [qty, now, rbId]);
          }
        }

        // Stock audit log
        await txn.insert('stock_transactions', {
          'product_id': productId,
          'transaction_type': 'Returned',
          'quantity': qty,
          'quantity_in': qty,
          'reference_type': 'sale_cancel',
          'reference_id': saleId,
          'notes': 'Sale Cancelled Invoice #${sale['invoice_number']}',
          'warehouse_id': 1,
          'created_by': userId,
          'created_at': now,
        });
      }

      // Reverse customer ledger credit
      final customerId = sale['customer_id'] as int?;
      if (customerId != null) {
        final grandTotal = (sale['grand_total'] as num).toDouble();
        final paidAmount = (sale['paid_amount'] as num).toDouble();
        final due = grandTotal - paidAmount;
        if (due > 0.001) {
          final custResult = await txn.query('customers', where: 'id = ?', whereArgs: [customerId]);
          if (custResult.isNotEmpty) {
            final currentBalance = (custResult.first['balance'] as num).toDouble();
            final newBalance = (currentBalance - due).clamp(0.0, double.infinity);

            await txn.update(
              'customers',
              {'balance': newBalance, 'updated_at': now},
              where: 'id = ?',
              whereArgs: [customerId],
            );

            await txn.insert('customer_ledger', {
              'customer_id': customerId,
              'transaction_type': 'Refund',
              'amount': due,
              'reference_id': saleId,
              'description': 'Cancelled Invoice #${sale['invoice_number']}',
              'balance_after': newBalance,
              'transaction_date': now,
              'created_at': now,
            });
          }
        }
      }

      // Reverse cash book entries
      final cashPayments = await txn.rawQuery('''
        SELECT SUM(amount) as cash_paid FROM payment_transactions
        WHERE reference_type = 'sale' AND reference_id = ? AND payment_method = 'Cash'
      ''', [saleId]);
      final cashPaid = (cashPayments.first['cash_paid'] as num? ?? 0.0).toDouble();
      if (cashPaid > 0.001) {
        final lastCashResult = await txn.rawQuery(
          'SELECT running_cash_balance FROM cash_book ORDER BY id DESC LIMIT 1',
        );
        final currentCash = lastCashResult.isNotEmpty
            ? (lastCashResult.first['running_cash_balance'] as num).toDouble()
            : 0.0;
        await txn.insert('cash_book', {
          'entry_date': now,
          'entry_type': 'Sale Cancelled',
          'amount': -cashPaid,
          'reference_type': 'sale_cancel',
          'reference_id': saleId,
          'description': 'Cancelled Sale Invoice #${sale['invoice_number']}',
          'running_cash_balance': currentCash - cashPaid,
          'created_by': userId,
          'created_at': now,
        });
      }

      await txn.update(
        'sales',
        {'payment_status': 'Cancelled', 'updated_at': now},
        where: 'id = ?',
        whereArgs: [saleId],
      );

      return true;
    });
  }
}
