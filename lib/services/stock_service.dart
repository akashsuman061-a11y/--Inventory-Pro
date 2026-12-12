import '../core/database/database_helper.dart';
import '../models/stock_transaction_model.dart';

class LowStockReorderItem {
  final int productId;
  final String productName;
  final String sku;
  final String categoryName;
  final double currentStock;
  final double minStock;
  final double suggestedReorderQty;
  final String unit;
  final String? imagePath;

  LowStockReorderItem({
    required this.productId,
    required this.productName,
    required this.sku,
    required this.categoryName,
    required this.currentStock,
    required this.minStock,
    required this.suggestedReorderQty,
    required this.unit,
    this.imagePath,
  });
}

class StockService {
  final DatabaseHelper _dbHelper = DatabaseHelper.instance;

  Future<List<StockTransactionModel>> getStockTransactions({
    int? productId,
    String? typeFilter,
    String? startDate,
    String? endDate,
  }) async {
    final db = await _dbHelper.database;
    String whereClause = '1 = 1';
    List<dynamic> whereArgs = [];

    if (productId != null && productId > 0) {
      whereClause += ' AND st.product_id = ?';
      whereArgs.add(productId);
    }

    if (typeFilter != null && typeFilter != 'All') {
      whereClause += ' AND st.transaction_type = ?';
      whereArgs.add(typeFilter);
    }

    if (startDate != null && startDate.isNotEmpty) {
      whereClause += ' AND date(st.created_at) >= date(?)';
      whereArgs.add(startDate);
    }

    if (endDate != null && endDate.isNotEmpty) {
      whereClause += ' AND date(st.created_at) <= date(?)';
      whereArgs.add(endDate);
    }

    final maps = await db.rawQuery('''
      SELECT st.*, p.name as product_name, p.sku, p.image_path, b.batch_number
      FROM stock_transactions st
      LEFT JOIN products p ON st.product_id = p.id
      LEFT JOIN product_batches b ON st.batch_id = b.id
      WHERE $whereClause
      ORDER BY st.created_at DESC, st.id DESC
    ''', whereArgs);

    return maps.map((m) => StockTransactionModel.fromMap(m)).toList();
  }

  Future<bool> addStockIn({
    required int productId,
    int? batchId,
    String? batchNumber,
    String? manufacturingDate,
    String? expiryDate,
    required double quantity,
    double? purchaseCost,
    int? supplierId,
    required String reason,
    String? notes,
    required int userId,
  }) async {
    if (quantity <= 0) throw Exception('Quantity must be greater than zero.');
    final db = await _dbHelper.database;

    return await db.transaction<bool>((txn) async {
      final productMap = await txn.query('products', where: 'id = ?', whereArgs: [productId]);
      if (productMap.isEmpty) throw Exception('Product not found.');
      final p = productMap.first;
      final currentStock = (p['current_stock'] as num).toDouble();
      final cost = purchaseCost ?? (p['purchase_price'] as num).toDouble();

      int targetBatchId = batchId ?? 0;
      if (targetBatchId == 0 && batchNumber != null && batchNumber.trim().isNotEmpty) {
        final existingBatch = await txn.query('product_batches', where: 'product_id = ? AND batch_number = ?', whereArgs: [productId, batchNumber.trim()]);
        if (existingBatch.isNotEmpty) {
          targetBatchId = existingBatch.first['id'] as int;
          final currentBatchQty = (existingBatch.first['available_quantity'] as num).toDouble();
          await txn.update('product_batches', {'available_quantity': currentBatchQty + quantity, 'updated_at': DateTime.now().toIso8601String()}, where: 'id = ?', whereArgs: [targetBatchId]);
        } else {
          targetBatchId = await txn.insert('product_batches', {
            'product_id': productId,
            'batch_number': batchNumber.trim(),
            'manufacturing_date': manufacturingDate,
            'expiry_date': expiryDate,
            'available_quantity': quantity,
            'purchase_price': cost,
            'retail_price': p['selling_price'],
            'wholesale_price': p['wholesale_price'],
            'created_at': DateTime.now().toIso8601String(),
            'updated_at': DateTime.now().toIso8601String(),
          });
        }
      } else if (targetBatchId > 0) {
        final batchMap = await txn.query('product_batches', where: 'id = ?', whereArgs: [targetBatchId]);
        if (batchMap.isNotEmpty) {
          final currentBatchQty = (batchMap.first['available_quantity'] as num).toDouble();
          await txn.update('product_batches', {'available_quantity': currentBatchQty + quantity, 'updated_at': DateTime.now().toIso8601String()}, where: 'id = ?', whereArgs: [targetBatchId]);
        }
      }

      final newStock = currentStock + quantity;
      await txn.update('products', {'current_stock': newStock, 'updated_at': DateTime.now().toIso8601String()}, where: 'id = ?', whereArgs: [productId]);

      final now = DateTime.now().toIso8601String();
      await txn.insert('stock_transactions', {
        'product_id': productId,
        'batch_id': targetBatchId > 0 ? targetBatchId : null,
        'transaction_type': 'Stock In',
        'previous_balance': currentStock,
        'quantity': quantity,
        'new_balance': newStock,
        'reference_type': 'manual_stock_in',
        'notes': '$reason: ${notes ?? ""}',
        'warehouse_id': 1,
        'created_by': userId,
        'created_at': now,
      });

      return true;
    });
  }

  Future<bool> addStockOut({
    required int productId,
    int? batchId,
    required double quantity,
    required String reason,
    String? notes,
    required int userId,
  }) async {
    if (quantity <= 0) throw Exception('Quantity must be greater than zero.');
    final db = await _dbHelper.database;

    return await db.transaction<bool>((txn) async {
      final productMap = await txn.query('products', where: 'id = ?', whereArgs: [productId]);
      if (productMap.isEmpty) throw Exception('Product not found.');
      final currentStock = (productMap.first['current_stock'] as num).toDouble();

      if (quantity > currentStock) {
        throw Exception('Deduction quantity ($quantity) exceeds current available stock ($currentStock).');
      }

      if (batchId != null && batchId > 0) {
        final batchMap = await txn.query('product_batches', where: 'id = ?', whereArgs: [batchId]);
        if (batchMap.isNotEmpty) {
          final batchQty = (batchMap.first['available_quantity'] as num).toDouble();
          if (quantity > batchQty) {
            throw Exception('Deduction quantity exceeds selected batch available quantity ($batchQty).');
          }
          await txn.update('product_batches', {'available_quantity': batchQty - quantity, 'updated_at': DateTime.now().toIso8601String()}, where: 'id = ?', whereArgs: [batchId]);
        }
      }

      final newStock = currentStock - quantity;
      await txn.update('products', {'current_stock': newStock, 'updated_at': DateTime.now().toIso8601String()}, where: 'id = ?', whereArgs: [productId]);

      final now = DateTime.now().toIso8601String();
      await txn.insert('stock_transactions', {
        'product_id': productId,
        'batch_id': batchId,
        'transaction_type': 'Stock Out',
        'previous_balance': currentStock,
        'quantity': -quantity,
        'new_balance': newStock,
        'reference_type': 'manual_stock_out',
        'notes': '$reason: ${notes ?? ""}',
        'warehouse_id': 1,
        'created_by': userId,
        'created_at': now,
      });

      return true;
    });
  }

  Future<bool> addStockAdjustment({
    required int productId,
    int? batchId,
    required double adjustedQuantity,
    required String reason,
    String? notes,
    required int userId,
  }) async {
    final db = await _dbHelper.database;

    return await db.transaction<bool>((txn) async {
      final productMap = await txn.query('products', where: 'id = ?', whereArgs: [productId]);
      if (productMap.isEmpty) throw Exception('Product not found.');
      final currentStock = (productMap.first['current_stock'] as num).toDouble();
      final diff = adjustedQuantity - currentStock;

      if (diff == 0) return true;

      if (batchId != null && batchId > 0) {
        final batchMap = await txn.query('product_batches', where: 'id = ?', whereArgs: [batchId]);
        if (batchMap.isNotEmpty) {
          final batchQty = (batchMap.first['available_quantity'] as num).toDouble();
          final newBatchQty = batchQty + diff;
          await txn.update('product_batches', {'available_quantity': newBatchQty < 0 ? 0 : newBatchQty, 'updated_at': DateTime.now().toIso8601String()}, where: 'id = ?', whereArgs: [batchId]);
        }
      }

      await txn.update('products', {'current_stock': adjustedQuantity, 'updated_at': DateTime.now().toIso8601String()}, where: 'id = ?', whereArgs: [productId]);

      final now = DateTime.now().toIso8601String();
      await txn.insert('stock_transactions', {
        'product_id': productId,
        'batch_id': batchId,
        'transaction_type': 'Stock Adjustment',
        'previous_balance': currentStock,
        'quantity': diff,
        'new_balance': adjustedQuantity,
        'reference_type': 'manual_adjustment',
        'notes': '$reason: ${notes ?? "Physical count adjustment"}',
        'warehouse_id': 1,
        'created_by': userId,
        'created_at': now,
      });

      return true;
    });
  }

  Future<List<LowStockReorderItem>> getLowStockReorderSuggestions() async {
    final db = await _dbHelper.database;
    final maps = await db.rawQuery('''
      SELECT p.id, p.name, p.sku, COALESCE(c.name, 'General') as cat_name, p.current_stock, p.min_stock, p.unit, p.image_path
      FROM products p
      LEFT JOIN categories c ON p.category_id = c.id
      WHERE p.is_deleted = 0 AND p.current_stock <= p.min_stock
      ORDER BY p.current_stock ASC
    ''');

    return maps.map((m) {
      final minStk = (m['min_stock'] as num? ?? 5.0).toDouble();
      final currStk = (m['current_stock'] as num? ?? 0.0).toDouble();
      final suggested = (minStk * 2) - currStk;

      return LowStockReorderItem(
        productId: m['id'] as int,
        productName: m['name'] as String? ?? 'Product',
        sku: m['sku'] as String? ?? '',
        categoryName: m['cat_name'] as String? ?? 'General',
        currentStock: currStk,
        minStock: minStk,
        suggestedReorderQty: suggested > 0 ? suggested : 10.0,
        unit: m['unit'] as String? ?? 'pcs',
        imagePath: m['image_path'] as String?,
      );
    }).toList();
  }
}
