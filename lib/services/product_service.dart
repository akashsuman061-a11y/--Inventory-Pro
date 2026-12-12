import 'package:flutter/foundation.dart';
import '../core/database/database_helper.dart';
import '../models/batch_model.dart';
import '../models/product_model.dart';

class ProductService {
  final DatabaseHelper _dbHelper = DatabaseHelper.instance;

  Future<List<ProductModel>> getAllProducts({
    String? searchQuery,
    int? categoryId,
    int? subcategoryId,
    String? brand,
    String? stockFilter,
    String? statusFilter,
    String? sortBy,
  }) async {
    final db = await _dbHelper.database;
    String whereClause = 'p.is_deleted = 0 AND p.parent_product_id IS NULL';
    List<dynamic> whereArgs = [];

    if (searchQuery != null && searchQuery.trim().isNotEmpty) {
      final query = '%${searchQuery.trim().toLowerCase()}%';
      whereClause += ' AND (LOWER(p.name) LIKE ? OR LOWER(p.sku) LIKE ? OR LOWER(p.barcode) LIKE ? OR LOWER(COALESCE(p.brand, "")) LIKE ?)';
      whereArgs.addAll([query, query, query, query]);
    }

    if (categoryId != null && categoryId > 0) {
      whereClause += ' AND p.category_id = ?';
      whereArgs.add(categoryId);
    }

    if (subcategoryId != null && subcategoryId > 0) {
      whereClause += ' AND p.subcategory_id = ?';
      whereArgs.add(subcategoryId);
    }

    if (brand != null && brand.trim().isNotEmpty && brand != 'All Brands') {
      whereClause += ' AND p.brand = ?';
      whereArgs.add(brand.trim());
    }

    if (stockFilter == 'low') {
      whereClause += ' AND p.current_stock <= p.min_stock AND p.current_stock > 0';
    } else if (stockFilter == 'out') {
      whereClause += ' AND p.current_stock <= 0';
    } else if (stockFilter == 'in_stock') {
      whereClause += ' AND p.current_stock > 0';
    }

    if (statusFilter == 'active') {
      whereClause += " AND p.status = 'active'";
    } else if (statusFilter == 'inactive') {
      whereClause += " AND p.status = 'inactive'";
    }

    String orderBy = 'p.name ASC';
    if (sortBy == 'stock_low') {
      orderBy = 'p.current_stock ASC';
    } else if (sortBy == 'stock_high') {
      orderBy = 'p.current_stock DESC';
    } else if (sortBy == 'price_low') {
      orderBy = 'p.selling_price ASC';
    } else if (sortBy == 'price_high') {
      orderBy = 'p.selling_price DESC';
    } else if (sortBy == 'newest') {
      orderBy = 'p.created_at DESC';
    }

    final maps = await db.rawQuery('''
      SELECT p.*, c.name as category_name, scat.name as subcategory_name
      FROM products p
      LEFT JOIN categories c ON p.category_id = c.id
      LEFT JOIN categories scat ON p.subcategory_id = scat.id
      WHERE $whereClause
      ORDER BY $orderBy
    ''', whereArgs);

    return maps.map((m) => ProductModel.fromMap(m)).toList();
  }

  Future<List<ProductModel>> getProductVariants(int parentProductId) async {
    final db = await _dbHelper.database;
    final maps = await db.rawQuery('''
      SELECT p.*, c.name as category_name
      FROM products p
      LEFT JOIN categories c ON p.category_id = c.id
      WHERE p.parent_product_id = ? AND p.is_deleted = 0
      ORDER BY p.id ASC
    ''', [parentProductId]);
    return maps.map((m) => ProductModel.fromMap(m)).toList();
  }

  Future<List<String>> getAllBrands() async {
    final db = await _dbHelper.database;
    final maps = await db.rawQuery('''
      SELECT DISTINCT brand FROM products WHERE brand IS NOT NULL AND brand != '' AND is_deleted = 0 ORDER BY brand ASC
    ''');
    return maps.map((m) => m['brand'] as String).toList();
  }

  Future<ProductModel?> getProductById(int id) async {
    final db = await _dbHelper.database;
    final maps = await db.rawQuery('''
      SELECT p.*, c.name as category_name, scat.name as subcategory_name
      FROM products p
      LEFT JOIN categories c ON p.category_id = c.id
      LEFT JOIN categories scat ON p.subcategory_id = scat.id
      WHERE p.id = ? AND p.is_deleted = 0
    ''', [id]);

    if (maps.isEmpty) return null;

    final batchMaps = await db.query(
      'product_batches',
      where: "product_id = ? AND status = 'active'",
      whereArgs: [id],
      orderBy: 'expiry_date ASC',
    );
    final batches = batchMaps.map((bm) => BatchModel.fromMap(bm)).toList();

    return ProductModel.fromMap(maps.first, batches: batches);
  }

  Future<ProductModel?> getProductByBarcode(String barcode) async {
    final db = await _dbHelper.database;
    final code = barcode.trim();
    if (code.isEmpty) return null;

    debugPrint('[SQLite Barcode Search] Searching database for barcode or SKU: "$code"');

    final maps = await db.rawQuery('''
      SELECT p.*, c.name as category_name, scat.name as subcategory_name
      FROM products p
      LEFT JOIN categories c ON p.category_id = c.id
      LEFT JOIN categories scat ON p.subcategory_id = scat.id
      WHERE (LOWER(p.barcode) = LOWER(?) OR LOWER(p.sku) = LOWER(?)) AND p.is_deleted = 0
    ''', [code, code]);

    debugPrint('[SQLite Barcode Search] Found ${maps.length} matching product(s) for "$code"');

    if (maps.isEmpty) return null;

    final prod = ProductModel.fromMap(maps.first);
    final batchMaps = await db.query(
      'product_batches',
      where: "product_id = ? AND status = 'active'",
      whereArgs: [prod.id],
      orderBy: 'expiry_date ASC',
    );
    final batches = batchMaps.map((bm) => BatchModel.fromMap(bm)).toList();

    return ProductModel.fromMap(maps.first, batches: batches);
  }

  Future<int> insertProduct(ProductModel product) async {
    final db = await _dbHelper.database;

    final existingSku = await db.query(
      'products',
      where: 'LOWER(sku) = ? AND is_deleted = 0',
      whereArgs: [product.sku.trim().toLowerCase()],
    );
    if (existingSku.isNotEmpty) {
      throw Exception('A product with SKU "${product.sku}" already exists.');
    }

    if (product.barcode != null && product.barcode!.trim().isNotEmpty) {
      final existingBarcode = await db.query(
        'products',
        where: 'LOWER(barcode) = ? AND is_deleted = 0',
        whereArgs: [product.barcode!.trim().toLowerCase()],
      );
      if (existingBarcode.isNotEmpty) {
        throw Exception('A product with Barcode "${product.barcode}" already exists.');
      }
    }

    return await db.insert('products', product.toMap());
  }

  Future<bool> updateProduct(ProductModel product) async {
    final db = await _dbHelper.database;

    final existingSku = await db.query(
      'products',
      where: 'LOWER(sku) = ? AND id != ? AND is_deleted = 0',
      whereArgs: [product.sku.trim().toLowerCase(), product.id],
    );
    if (existingSku.isNotEmpty) {
      throw Exception('A product with SKU "${product.sku}" already exists.');
    }

    if (product.barcode != null && product.barcode!.trim().isNotEmpty) {
      final existingBarcode = await db.query(
        'products',
        where: 'LOWER(barcode) = ? AND id != ? AND is_deleted = 0',
        whereArgs: [product.barcode!.trim().toLowerCase(), product.id],
      );
      if (existingBarcode.isNotEmpty) {
        throw Exception('A product with Barcode "${product.barcode}" already exists.');
      }
    }

    final rows = await db.update(
      'products',
      product.toMap(),
      where: 'id = ?',
      whereArgs: [product.id],
    );

    return rows > 0;
  }

  Future<bool> deleteProduct(int id) async {
    final db = await _dbHelper.database;

    final sales = await db.query('sale_items', where: 'product_id = ?', whereArgs: [id]);
    final purchases = await db.query('purchase_items', where: 'product_id = ?', whereArgs: [id]);

    final now = DateTime.now().toIso8601String();
    if (sales.isNotEmpty || purchases.isNotEmpty) {
      await db.update('products', {'is_deleted': 1, 'updated_at': now}, where: 'id = ?', whereArgs: [id]);
    } else {
      await db.update('products', {'is_deleted': 1, 'updated_at': now}, where: 'id = ?', whereArgs: [id]);
    }
    return true;
  }

  // Bulk Operations
  Future<void> bulkAssignCategory(List<int> productIds, int categoryId) async {
    if (productIds.isEmpty) return;
    final db = await _dbHelper.database;
    final now = DateTime.now().toIso8601String();

    await db.transaction((txn) async {
      for (var id in productIds) {
        await txn.update(
          'products',
          {'category_id': categoryId, 'updated_at': now},
          where: 'id = ?',
          whereArgs: [id],
        );
      }
    });
  }

  Future<void> bulkUpdateStatus(List<int> productIds, String status) async {
    if (productIds.isEmpty) return;
    final db = await _dbHelper.database;
    final now = DateTime.now().toIso8601String();

    await db.transaction((txn) async {
      for (var id in productIds) {
        await txn.update(
          'products',
          {'status': status, 'updated_at': now},
          where: 'id = ?',
          whereArgs: [id],
        );
      }
    });
  }

  Future<void> bulkUpdateGst(List<int> productIds, double gstRate) async {
    if (productIds.isEmpty) return;
    final db = await _dbHelper.database;
    final now = DateTime.now().toIso8601String();

    await db.transaction((txn) async {
      for (var id in productIds) {
        await txn.update(
          'products',
          {'gst_rate': gstRate, 'updated_at': now},
          where: 'id = ?',
          whereArgs: [id],
        );
      }
    });
  }

  Future<void> bulkDelete(List<int> productIds) async {
    if (productIds.isEmpty) return;
    final db = await _dbHelper.database;
    final now = DateTime.now().toIso8601String();

    await db.transaction((txn) async {
      for (var id in productIds) {
        await txn.update('products', {'is_deleted': 1, 'updated_at': now}, where: 'id = ?', whereArgs: [id]);
      }
    });
  }

  Future<int> importProductsList(List<ProductModel> products) async {
    final db = await _dbHelper.database;
    int importedCount = 0;

    await db.transaction((txn) async {
      for (var p in products) {
        await txn.insert('products', p.toMap());
        importedCount++;
      }
    });

    return importedCount;
  }
}
