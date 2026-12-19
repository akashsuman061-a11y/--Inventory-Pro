import 'package:sqflite/sqflite.dart';
import '../core/database/database_helper.dart';
import '../models/batch_model.dart';

class BatchService {
  final DatabaseHelper _dbHelper = DatabaseHelper.instance;

  Future<List<BatchModel>> getBatchesForProduct(int productId, [DatabaseExecutor? executor]) async {
    final db = executor ?? await _dbHelper.database;
    final maps = await db.query(
      'product_batches',
      where: "product_id = ? AND status = 'active'",
      whereArgs: [productId],
      orderBy: "expiry_date ASC, id ASC",
    );
    return maps.map((m) => BatchModel.fromMap(m)).toList();
  }

  Future<List<BatchModel>> getEligibleBatchesForSale(int productId, [DatabaseExecutor? executor]) async {
    final db = executor ?? await _dbHelper.database;
    final nowStr = DateTime.now().toIso8601String().substring(0, 10);

    final maps = await db.rawQuery('''
      SELECT * FROM product_batches
      WHERE product_id = ? 
        AND status = 'active'
        AND available_quantity > 0
        AND (expiry_date IS NULL OR expiry_date = '' OR expiry_date >= ?)
      ORDER BY 
        CASE WHEN expiry_date IS NULL THEN 1 ELSE 0 END,
        expiry_date ASC,
        id ASC
    ''', [productId, nowStr]);

    return maps.map((m) => BatchModel.fromMap(m)).toList();
  }

  Future<List<BatchModel>> getNearExpiryBatches({int daysLimit = 30}) async {
    final db = await _dbHelper.database;
    final maps = await db.rawQuery('''
      SELECT pb.*, p.name as product_name
      FROM product_batches pb
      INNER JOIN products p ON pb.product_id = p.id
      WHERE pb.expiry_date IS NOT NULL 
        AND pb.expiry_date != '' 
        AND pb.available_quantity > 0 
        AND pb.status = 'active'
        AND p.is_deleted = 0
      ORDER BY pb.expiry_date ASC
    ''');

    final now = DateTime.now();
    return maps.map((m) => BatchModel.fromMap(m)).where((b) {
      if (b.expiryDate == null) return false;
      final exp = DateTime.tryParse(b.expiryDate!);
      if (exp == null) return false;
      final diff = exp.difference(now).inDays;
      return diff >= 0 && diff <= daysLimit;
    }).toList();
  }

  Future<List<BatchModel>> getExpiredBatches() async {
    final db = await _dbHelper.database;
    final maps = await db.rawQuery('''
      SELECT pb.*, p.name as product_name
      FROM product_batches pb
      INNER JOIN products p ON pb.product_id = p.id
      WHERE pb.expiry_date IS NOT NULL 
        AND pb.expiry_date != '' 
        AND pb.available_quantity > 0 
        AND pb.status = 'active'
        AND p.is_deleted = 0
      ORDER BY pb.expiry_date ASC
    ''');

    final now = DateTime.now();
    return maps.map((m) => BatchModel.fromMap(m)).where((b) {
      if (b.expiryDate == null) return false;
      final exp = DateTime.tryParse(b.expiryDate!);
      if (exp == null) return false;
      return exp.isBefore(now);
    }).toList();
  }

  Future<int> createBatch(BatchModel batch, [DatabaseExecutor? executor]) async {
    final db = executor ?? await _dbHelper.database;
    return await db.insert('product_batches', batch.toMap());
  }

  Future<void> deductFifoStock(int productId, double quantityNeeded, [DatabaseExecutor? executor]) async {
    final db = executor ?? await _dbHelper.database;
    var batches = await getEligibleBatchesForSale(productId, db);

    if (batches.isEmpty) {
      final prodRows = await db.query('products', where: 'id = ?', whereArgs: [productId]);
      if (prodRows.isNotEmpty) {
        final currentStock = (prodRows.first['current_stock'] as num? ?? 0.0).toDouble();
        final purchasePrice = (prodRows.first['purchase_price'] as num? ?? 0.0).toDouble();
        final sellingPrice = (prodRows.first['selling_price'] as num? ?? 0.0).toDouble();
        final now = DateTime.now().toIso8601String();

        if (currentStock > 0) {
          await db.insert('product_batches', {
            'product_id': productId,
            'batch_number': 'DEFAULT-BATCH',
            'manufacturing_date': null,
            'expiry_date': null,
            'purchase_price': purchasePrice,
            'wholesale_price': sellingPrice * 0.9,
            'retail_price': sellingPrice,
            'available_quantity': currentStock,
            'status': 'active',
            'created_at': now,
            'updated_at': now,
          });
          batches = await getEligibleBatchesForSale(productId, db);
        }
      }
    }

    double remainingToDeduct = quantityNeeded;
    final now = DateTime.now().toIso8601String();

    for (var batch in batches) {
      if (remainingToDeduct <= 0) break;
      if (batch.availableQuantity <= 0) continue;

      final double qtyFromThisBatch = batch.availableQuantity >= remainingToDeduct
          ? remainingToDeduct
          : batch.availableQuantity;

      final double newQty = batch.availableQuantity - qtyFromThisBatch;
      remainingToDeduct -= qtyFromThisBatch;

      await db.update(
        'product_batches',
        {
          'available_quantity': newQty,
          'status': newQty <= 0 ? 'depleted' : 'active',
          'updated_at': now,
        },
        where: 'id = ?',
        whereArgs: [batch.id],
      );
    }
  }

  Future<void> deductFefoStock(int productId, double quantityNeeded, [DatabaseExecutor? executor]) async {
    await deductFifoStock(productId, quantityNeeded, executor);
  }
}
