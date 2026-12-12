import '../core/database/database_helper.dart';
import '../models/discount_model.dart';

class DiscountService {
  final DatabaseHelper _dbHelper = DatabaseHelper.instance;

  Future<List<DiscountModel>> getAllDiscounts({bool onlyActive = false}) async {
    final db = await _dbHelper.database;
    String? where;
    List<dynamic>? whereArgs;

    if (onlyActive) {
      where = 'is_active = 1';
    }

    final maps = await db.query(
      'discounts',
      where: where,
      whereArgs: whereArgs,
      orderBy: 'id DESC',
    );

    return maps.map((m) => DiscountModel.fromMap(m)).toList();
  }

  Future<DiscountModel?> getDiscountById(int id) async {
    final db = await _dbHelper.database;
    final maps = await db.query(
      'discounts',
      where: 'id = ?',
      whereArgs: [id],
    );
    if (maps.isEmpty) return null;
    return DiscountModel.fromMap(maps.first);
  }

  Future<int> insertDiscount(DiscountModel discount) async {
    final db = await _dbHelper.database;
    if (discount.discountValue < 0) {
      throw Exception('Discount value cannot be negative.');
    }
    if (discount.discountType == 'Percentage' && discount.discountValue > 100) {
      throw Exception('Percentage discount cannot exceed 100%.');
    }
    return await db.insert('discounts', discount.toMap());
  }

  Future<bool> updateDiscount(DiscountModel discount) async {
    final db = await _dbHelper.database;
    if (discount.discountValue < 0) {
      throw Exception('Discount value cannot be negative.');
    }
    if (discount.discountType == 'Percentage' && discount.discountValue > 100) {
      throw Exception('Percentage discount cannot exceed 100%.');
    }
    final rows = await db.update(
      'discounts',
      discount.toMap(),
      where: 'id = ?',
      whereArgs: [discount.id],
    );
    return rows > 0;
  }

  Future<bool> deleteDiscount(int id) async {
    final db = await _dbHelper.database;
    final rows = await db.delete(
      'discounts',
      where: 'id = ?',
      whereArgs: [id],
    );
    return rows > 0;
  }

  Future<List<DiscountModel>> getApplicableDiscounts({
    int? customerId,
    List<int>? productIds,
    List<int>? categoryIds,
    double subtotal = 0.0,
  }) async {
    final allActive = await getAllDiscounts(onlyActive: true);
    List<DiscountModel> applicable = [];

    for (var d in allActive) {
      if (!d.isCurrentlyValid()) continue;
      if (subtotal < d.minPurchaseAmount) continue;

      // Check customer applicability
      if (d.applicableCustomers != null && d.applicableCustomers!.isNotEmpty) {
        if (customerId == null) continue;
        final custIds = d.applicableCustomers!.split(',').map((e) => int.tryParse(e.trim()) ?? 0).toList();
        if (!custIds.contains(customerId)) continue;
      }

      // Check product/category applicability for product/category discounts
      if (d.discountType == 'Product' && d.applicableProducts != null && d.applicableProducts!.isNotEmpty) {
        if (productIds == null || productIds.isEmpty) continue;
        final prodIds = d.applicableProducts!.split(',').map((e) => int.tryParse(e.trim()) ?? 0).toList();
        if (!productIds.any((id) => prodIds.contains(id))) continue;
      }

      if (d.discountType == 'Category' && d.applicableCategories != null && d.applicableCategories!.isNotEmpty) {
        if (categoryIds == null || categoryIds.isEmpty) continue;
        final catIds = d.applicableCategories!.split(',').map((e) => int.tryParse(e.trim()) ?? 0).toList();
        if (!categoryIds.any((id) => catIds.contains(id))) continue;
      }

      applicable.add(d);
    }

    return applicable;
  }
}
