import '../core/database/database_helper.dart';
import '../models/product_supplier_model.dart';

class ProductSupplierService {
  final DatabaseHelper _dbHelper = DatabaseHelper.instance;

  Future<List<ProductSupplierModel>> getSuppliersForProduct(int productId) async {
    final db = await _dbHelper.database;
    final maps = await db.rawQuery('''
      SELECT ps.*, s.name as supplier_name, p.name as product_name, p.sku as product_sku
      FROM product_suppliers ps
      LEFT JOIN suppliers s ON ps.supplier_id = s.id
      LEFT JOIN products p ON ps.product_id = p.id
      WHERE ps.product_id = ? AND s.is_deleted = 0
      ORDER BY ps.preferred_supplier DESC, ps.last_purchase_date DESC
    ''', [productId]);

    return maps.map((m) => ProductSupplierModel.fromMap(m)).toList();
  }

  Future<List<ProductSupplierModel>> getProductsForSupplier(int supplierId) async {
    final db = await _dbHelper.database;
    final maps = await db.rawQuery('''
      SELECT ps.*, s.name as supplier_name, p.name as product_name, p.sku as product_sku
      FROM product_suppliers ps
      LEFT JOIN suppliers s ON ps.supplier_id = s.id
      LEFT JOIN products p ON ps.product_id = p.id
      WHERE ps.supplier_id = ? AND p.is_deleted = 0
      ORDER BY ps.last_purchase_date DESC, p.name ASC
    ''', [supplierId]);

    return maps.map((m) => ProductSupplierModel.fromMap(m)).toList();
  }

  Future<bool> linkProductSupplier(ProductSupplierModel model) async {
    final db = await _dbHelper.database;
    final now = DateTime.now().toIso8601String();

    final existing = await db.query(
      'product_suppliers',
      where: 'product_id = ? AND supplier_id = ?',
      whereArgs: [model.productId, model.supplierId],
    );

    if (existing.isNotEmpty) {
      final rows = await db.update(
        'product_suppliers',
        {
          'supplier_product_code': model.supplierProductCode,
          'preferred_supplier': model.preferredSupplier ? 1 : 0,
          'min_order_quantity': model.minOrderQuantity,
          'updated_at': now,
        },
        where: 'id = ?',
        whereArgs: [existing.first['id']],
      );
      return rows > 0;
    } else {
      final id = await db.insert('product_suppliers', model.toMap());
      return id > 0;
    }
  }

  Future<bool> unlinkProductSupplier(int productId, int supplierId) async {
    final db = await _dbHelper.database;
    final rows = await db.delete(
      'product_suppliers',
      where: 'product_id = ? AND supplier_id = ?',
      whereArgs: [productId, supplierId],
    );
    return rows > 0;
  }
}
