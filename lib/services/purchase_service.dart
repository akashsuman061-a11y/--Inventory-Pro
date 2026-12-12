import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import '../core/database/database_helper.dart';
import '../models/purchase_model.dart';

class PurchaseService {
  final DatabaseHelper _dbHelper = DatabaseHelper.instance;

  Future<String> generateNextInvoiceNumber([DatabaseExecutor? executor]) async {
    final db = executor ?? await _dbHelper.database;
    final result = await db.rawQuery('SELECT COUNT(*) as count FROM purchases');
    final count = (result.first['count'] as int? ?? 0) + 1;
    return 'PUR-${count.toString().padLeft(5, '0')}';
  }

  Future<String> generateNextPurchaseNumber([DatabaseExecutor? executor]) async {
    final db = executor ?? await _dbHelper.database;
    final result = await db.rawQuery('SELECT COUNT(*) as count FROM purchases');
    final count = (result.first['count'] as int? ?? 0) + 1;
    return 'PO-${count.toString().padLeft(5, '0')}';
  }

  Future<List<PurchaseModel>> getAllPurchases({
    String? query,
    String? statusFilter,
    String? startDate,
    String? endDate,
    int? supplierId,
  }) async {
    final db = await _dbHelper.database;
    String whereClause = '1 = 1';
    List<dynamic> whereArgs = [];

    if (supplierId != null && supplierId > 0) {
      whereClause += ' AND p.supplier_id = ?';
      whereArgs.add(supplierId);
    }

    if (query != null && query.trim().isNotEmpty) {
      final search = '%${query.trim().toLowerCase()}%';
      whereClause += ' AND (LOWER(p.purchase_number) LIKE ? OR LOWER(p.invoice_number) LIKE ? OR LOWER(p.supplier_invoice_number) LIKE ? OR LOWER(s.name) LIKE ?)';
      whereArgs.addAll([search, search, search, search]);
    }

    if (statusFilter != null && statusFilter.isNotEmpty && statusFilter != 'All' && statusFilter != 'all') {
      whereClause += ' AND (LOWER(p.purchase_status) = ? OR LOWER(p.payment_status) = ?)';
      whereArgs.addAll([statusFilter.toLowerCase(), statusFilter.toLowerCase()]);
    }

    if (startDate != null && startDate.isNotEmpty) {
      whereClause += ' AND p.purchase_date >= ?';
      whereArgs.add(startDate);
    }

    if (endDate != null && endDate.isNotEmpty) {
      whereClause += ' AND p.purchase_date <= ?';
      whereArgs.add(endDate);
    }

    final maps = await db.rawQuery('''
      SELECT p.*, s.name as supplier_name, u.name as created_by_name
      FROM purchases p
      LEFT JOIN suppliers s ON p.supplier_id = s.id
      LEFT JOIN users u ON p.created_by = u.id
      WHERE $whereClause
      ORDER BY p.purchase_date DESC, p.id DESC
    ''', whereArgs);

    List<PurchaseModel> purchases = [];
    for (var map in maps) {
      final purchaseId = map['id'] as int;
      final itemMaps = await db.rawQuery('''
        SELECT pi.*, pr.name as product_name, pr.sku as product_sku, pr.barcode, pr.image_path
        FROM purchase_items pi
        LEFT JOIN products pr ON pi.product_id = pr.id
        WHERE pi.purchase_id = ?
      ''', [purchaseId]);

      final items = itemMaps.map((im) => PurchaseItemModel.fromMap(im)).toList();
      purchases.add(PurchaseModel.fromMap(map, items: items));
    }

    return purchases;
  }

  Future<PurchaseModel?> getPurchaseById(int id) async {
    final db = await _dbHelper.database;
    final maps = await db.rawQuery('''
      SELECT p.*, s.name as supplier_name, u.name as created_by_name
      FROM purchases p
      LEFT JOIN suppliers s ON p.supplier_id = s.id
      LEFT JOIN users u ON p.created_by = u.id
      WHERE p.id = ?
    ''', [id]);

    if (maps.isEmpty) return null;

    final itemMaps = await db.rawQuery('''
      SELECT pi.*, pr.name as product_name, pr.sku as product_sku, pr.barcode, pr.image_path
      FROM purchase_items pi
      LEFT JOIN products pr ON pi.product_id = pr.id
      WHERE pi.purchase_id = ?
    ''', [id]);

    final items = itemMaps.map((im) => PurchaseItemModel.fromMap(im)).toList();
    return PurchaseModel.fromMap(maps.first, items: items);
  }

  Future<int> createPurchase(PurchaseModel purchase, List<PurchaseItemModel> items) async {
    final db = await _dbHelper.database;

    return await db.transaction<int>((txn) async {
      final now = DateTime.now().toIso8601String();
      final purNum = purchase.purchaseNumber.isNotEmpty ? purchase.purchaseNumber : await generateNextPurchaseNumber(txn);
      final invNum = purchase.invoiceNumber.isNotEmpty ? purchase.invoiceNumber : await generateNextInvoiceNumber(txn);

      final isReceivingNow = purchase.purchaseStatus == 'Received' || purchase.purchaseStatus == 'Partially Received';

      // 1. Insert Purchase
      final purchaseMap = purchase.toMap();
      purchaseMap['purchase_number'] = purNum;
      purchaseMap['invoice_number'] = invNum;

      final purchaseId = await txn.insert('purchases', purchaseMap);

      // 2. Process Items
      for (var item in items) {
        final double qtyToReceive = isReceivingNow
            ? (purchase.purchaseStatus == 'Received' ? item.quantityOrdered : item.quantityReceived)
            : 0.0;

        final itemMap = item.toMap();
        itemMap['purchase_id'] = purchaseId;
        itemMap['quantity_ordered'] = item.quantityOrdered;
        itemMap['quantity_received'] = qtyToReceive;

        await txn.insert('purchase_items', itemMap);

        // Update product-supplier relationship table
        await _updateProductSupplierRelation(txn, item.productId, purchase.supplierId, item.purchasePrice, now);

        // If receiving now, update stock and batches!
        if (qtyToReceive > 0) {
          await _processReceivedStockItem(
            txn: txn,
            purchaseId: purchaseId,
            purchaseNumber: purNum,
            supplierId: purchase.supplierId,
            productId: item.productId,
            receivedQty: qtyToReceive,
            purchasePrice: item.purchasePrice,
            wholesalePrice: item.wholesalePrice,
            batchNumber: item.batchNumber,
            manufacturingDate: item.manufacturingDate,
            expiryDate: item.expiryDate,
            createdBy: purchase.createdBy,
            now: now,
          );
        }
      }

      // 3. Record Payment Transaction if paid
      if (purchase.paidAmount > 0) {
        final paymentNum = 'SPAY-${DateTime.now().millisecondsSinceEpoch.toString().substring(6)}';
        await txn.insert('supplier_payments', {
          'payment_number': paymentNum,
          'supplier_id': purchase.supplierId,
          'purchase_id': purchaseId,
          'payment_date': purchase.purchaseDate,
          'amount': purchase.paidAmount,
          'payment_method': purchase.paymentMethod,
          'transaction_reference': 'Purchase Order #$purNum Payment',
          'notes': 'Recorded during Purchase Creation',
          'created_by': purchase.createdBy,
          'created_at': now,
        });

        await txn.insert('payment_transactions', {
          'reference_type': 'purchase',
          'reference_id': purchaseId,
          'payment_method': purchase.paymentMethod,
          'amount': purchase.paidAmount,
          'transaction_reference': 'Purchase Order #$purNum',
          'payment_date': now,
          'created_by': purchase.createdBy,
          'created_at': now,
        });

        if (purchase.paymentMethod == 'Cash') {
          final lastCashResult = await txn.rawQuery('SELECT running_cash_balance FROM cash_book ORDER BY id DESC LIMIT 1');
          final currentCash = lastCashResult.isNotEmpty ? (lastCashResult.first['running_cash_balance'] as num).toDouble() : 0.0;
          final newCash = currentCash - purchase.paidAmount;

          await txn.insert('cash_book', {
            'entry_date': now,
            'entry_type': 'Cash Out',
            'amount': purchase.paidAmount,
            'reference_type': 'purchase',
            'reference_id': purchaseId,
            'description': 'Purchase Payment #$purNum',
            'running_cash_balance': newCash,
            'created_by': purchase.createdBy,
            'created_at': now,
          });
        }
      }

      // 4. Supplier Ledger Entry for due amount
      final dueAmount = purchase.grandTotal - purchase.paidAmount;
      if (dueAmount > 0 && purchase.purchaseStatus != 'Draft' && purchase.purchaseStatus != 'Cancelled') {
        final suppResult = await txn.query('suppliers', where: 'id = ?', whereArgs: [purchase.supplierId]);
        if (suppResult.isNotEmpty) {
          final currentSuppBalance = (suppResult.first['balance'] as num).toDouble();
          final newSuppBalance = currentSuppBalance + dueAmount;

          await txn.update(
            'suppliers',
            {'balance': newSuppBalance, 'updated_at': now},
            where: 'id = ?',
            whereArgs: [purchase.supplierId],
          );

          await txn.insert('supplier_ledger', {
            'supplier_id': purchase.supplierId,
            'transaction_type': 'Purchase Credit',
            'amount': dueAmount,
            'reference_id': purchaseId,
            'description': 'Credit Purchase #$purNum',
            'balance_after': newSuppBalance,
            'transaction_date': now,
            'created_at': now,
          });
        }
      }

      return purchaseId;
    });
  }

  Future<bool> receivePurchaseItems({
    required int purchaseId,
    required Map<int, double> itemReceivedQtyMap,
    required int userId,
  }) async {
    final db = await _dbHelper.database;

    return await db.transaction<bool>((txn) async {
      final purchaseResult = await txn.rawQuery('SELECT p.*, s.name as supplier_name FROM purchases p LEFT JOIN suppliers s ON p.supplier_id = s.id WHERE p.id = ?', [purchaseId]);
      if (purchaseResult.isEmpty) throw Exception('Purchase not found.');

      final purchase = PurchaseModel.fromMap(purchaseResult.first);
      if (purchase.isCancelled) throw Exception('Cannot receive items on a cancelled purchase.');

      final now = DateTime.now().toIso8601String();
      final itemMaps = await txn.query('purchase_items', where: 'purchase_id = ?', whereArgs: [purchaseId]);

      bool allReceived = true;
      bool anyReceived = false;

      for (var im in itemMaps) {
        final item = PurchaseItemModel.fromMap(im);
        final newQtyReceived = itemReceivedQtyMap[item.id] ?? item.quantityReceived;

        final clampedQtyReceived = newQtyReceived > item.quantityOrdered ? item.quantityOrdered : newQtyReceived;
        final newlyReceivedQty = clampedQtyReceived - item.quantityReceived;

        if (newlyReceivedQty > 0) {
          anyReceived = true;
          await _processReceivedStockItem(
            txn: txn,
            purchaseId: purchaseId,
            purchaseNumber: purchase.purchaseNumber,
            supplierId: purchase.supplierId,
            productId: item.productId,
            receivedQty: newlyReceivedQty,
            purchasePrice: item.purchasePrice,
            wholesalePrice: item.wholesalePrice,
            batchNumber: item.batchNumber,
            manufacturingDate: item.manufacturingDate,
            expiryDate: item.expiryDate,
            createdBy: userId,
            now: now,
          );

          await _updateProductSupplierRelation(txn, item.productId, purchase.supplierId, item.purchasePrice, now);
        }

        await txn.update(
          'purchase_items',
          {'quantity_received': clampedQtyReceived},
          where: 'id = ?',
          whereArgs: [item.id],
        );

        if (clampedQtyReceived < item.quantityOrdered) {
          allReceived = false;
        }
      }

      final String newStatus = allReceived ? 'Received' : (anyReceived || purchase.isPartiallyReceived ? 'Partially Received' : purchase.purchaseStatus);

      await txn.update(
        'purchases',
        {
          'purchase_status': newStatus,
          'received_date': now,
          'updated_at': now,
        },
        where: 'id = ?',
        whereArgs: [purchaseId],
      );

      return true;
    });
  }

  Future<bool> cancelPurchase(int purchaseId, int userId) async {
    final db = await _dbHelper.database;

    return await db.transaction<bool>((txn) async {
      final purchaseResult = await txn.query('purchases', where: 'id = ?', whereArgs: [purchaseId]);
      if (purchaseResult.isEmpty) throw Exception('Purchase not found.');

      final purchase = PurchaseModel.fromMap(purchaseResult.first);
      if (purchase.isCancelled) return true;

      final now = DateTime.now().toIso8601String();
      final itemMaps = await txn.query('purchase_items', where: 'purchase_id = ?', whereArgs: [purchaseId]);

      for (var im in itemMaps) {
        final item = PurchaseItemModel.fromMap(im);
        if (item.quantityReceived > 0) {
          final products = await txn.query('products', where: 'id = ?', whereArgs: [item.productId]);
          if (products.isNotEmpty) {
            final currentStock = (products.first['current_stock'] as num).toDouble();
            final newStock = currentStock - item.quantityReceived;

            await txn.update(
              'products',
              {'current_stock': newStock < 0 ? 0 : newStock, 'updated_at': now},
              where: 'id = ?',
              whereArgs: [item.productId],
            );

            await txn.insert('stock_transactions', {
              'product_id': item.productId,
              'transaction_type': 'Purchase Cancellation',
              'quantity': -item.quantityReceived,
              'quantity_in': 0.0,
              'quantity_out': item.quantityReceived,
              'previous_balance': currentStock,
              'new_balance': newStock < 0 ? 0 : newStock,
              'reference_type': 'purchase_cancellation',
              'reference_id': purchaseId,
              'notes': 'Cancelled Purchase #${purchase.purchaseNumber}',
              'warehouse_id': 1,
              'created_by': userId,
              'created_at': now,
            });
          }
        }
      }

      final dueAmount = purchase.grandTotal - purchase.paidAmount;
      if (dueAmount > 0) {
        final supps = await txn.query('suppliers', where: 'id = ?', whereArgs: [purchase.supplierId]);
        if (supps.isNotEmpty) {
          final currentBal = (supps.first['balance'] as num).toDouble();
          final newBal = currentBal - dueAmount;

          await txn.update('suppliers', {'balance': newBal, 'updated_at': now}, where: 'id = ?', whereArgs: [purchase.supplierId]);

          await txn.insert('supplier_ledger', {
            'supplier_id': purchase.supplierId,
            'transaction_type': 'Purchase Cancellation',
            'amount': -dueAmount,
            'reference_id': purchaseId,
            'description': 'Cancelled Purchase #${purchase.purchaseNumber}',
            'balance_after': newBal,
            'transaction_date': now,
            'created_at': now,
          });
        }
      }

      await txn.update(
        'purchases',
        {'purchase_status': 'Cancelled', 'payment_status': 'Cancelled', 'updated_at': now},
        where: 'id = ?',
        whereArgs: [purchaseId],
      );

      return true;
    });
  }

  static Future<void> _processReceivedStockItem({
    required DatabaseExecutor txn,
    required int purchaseId,
    required String purchaseNumber,
    required int supplierId,
    required int productId,
    required double receivedQty,
    required double purchasePrice,
    double? wholesalePrice,
    String? batchNumber,
    String? manufacturingDate,
    String? expiryDate,
    required int createdBy,
    required String now,
  }) async {
    final products = await txn.query('products', where: 'id = ? AND is_deleted = 0', whereArgs: [productId]);
    if (products.isEmpty) return;

    final prevStock = (products.first['current_stock'] as num).toDouble();
    final newStock = prevStock + receivedQty;

    await txn.update(
      'products',
      {
        'current_stock': newStock,
        'purchase_price': purchasePrice,
        'updated_at': now,
      },
      where: 'id = ?',
      whereArgs: [productId],
    );

    final batchNum = (batchNumber != null && batchNumber.trim().isNotEmpty)
        ? batchNumber.trim()
        : 'BATCH-${DateTime.now().millisecondsSinceEpoch.toString().substring(7)}';

    final batchId = await txn.insert('product_batches', {
      'product_id': productId,
      'batch_number': batchNum,
      'manufacturing_date': manufacturingDate,
      'expiry_date': expiryDate,
      'purchase_price': purchasePrice,
      'wholesale_price': wholesalePrice ?? (purchasePrice * 1.15),
      'retail_price': purchasePrice * 1.3,
      'available_quantity': receivedQty,
      'status': 'active',
      'created_at': now,
      'updated_at': now,
    });

    await txn.insert('stock_transactions', {
      'product_id': productId,
      'batch_id': batchId,
      'batch_number': batchNum,
      'transaction_type': 'Purchase Receiving',
      'quantity': receivedQty,
      'quantity_in': receivedQty,
      'quantity_out': 0.0,
      'previous_balance': prevStock,
      'new_balance': newStock,
      'reference_type': 'purchase',
      'reference_id': purchaseId,
      'notes': 'Purchase #$purchaseNumber (Received $receivedQty pcs)',
      'warehouse_id': 1,
      'created_by': createdBy,
      'created_at': now,
    });
  }

  static Future<void> _updateProductSupplierRelation(
    DatabaseExecutor txn,
    int productId,
    int supplierId,
    double purchasePrice,
    String now,
  ) async {
    final existing = await txn.query(
      'product_suppliers',
      where: 'product_id = ? AND supplier_id = ?',
      whereArgs: [productId, supplierId],
    );

    if (existing.isNotEmpty) {
      final lastPrice = (existing.first['last_purchase_price'] as num? ?? 0.0).toDouble();
      await txn.update(
        'product_suppliers',
        {
          'previous_purchase_price': lastPrice,
          'last_purchase_price': purchasePrice,
          'last_purchase_date': now,
          'updated_at': now,
        },
        where: 'id = ?',
        whereArgs: [existing.first['id']],
      );
    } else {
      await txn.insert('product_suppliers', {
        'product_id': productId,
        'supplier_id': supplierId,
        'last_purchase_price': purchasePrice,
        'previous_purchase_price': purchasePrice,
        'preferred_supplier': 1,
        'min_order_quantity': 1.0,
        'last_purchase_date': now,
        'created_at': now,
        'updated_at': now,
      });
    }
  }
}
