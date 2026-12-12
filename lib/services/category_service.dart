import 'package:sqflite/sqflite.dart';
import '../core/database/database_helper.dart';
import '../models/category_model.dart';

class CategoryService {
  final DatabaseHelper _dbHelper = DatabaseHelper.instance;

  Future<List<CategoryModel>> getAllCategories({String? query, int? parentId}) async {
    final db = await _dbHelper.database;
    String whereClause = 'c.is_deleted = 0';
    List<dynamic> whereArgs = [];

    if (query != null && query.trim().isNotEmpty) {
      whereClause += ' AND LOWER(c.name) LIKE ?';
      whereArgs.add('%${query.trim().toLowerCase()}%');
    }

    if (parentId != null) {
      whereClause += ' AND c.parent_id = ?';
      whereArgs.add(parentId);
    }

    final maps = await db.rawQuery('''
      SELECT 
        c.*, 
        pcat.name as parent_name,
        COUNT(p.id) as product_count,
        COALESCE(SUM(p.current_stock * p.purchase_price), 0.0) as stock_value
      FROM categories c
      LEFT JOIN categories pcat ON c.parent_id = pcat.id
      LEFT JOIN products p ON (c.id = p.category_id OR c.id = p.subcategory_id) AND p.is_deleted = 0
      WHERE $whereClause
      GROUP BY c.id
      ORDER BY c.name ASC
    ''', whereArgs);

    return maps.map((m) => CategoryModel.fromMap(m)).toList();
  }

  Future<List<CategoryModel>> getParentCategories() async {
    final db = await _dbHelper.database;
    final maps = await db.query(
      'categories',
      where: 'parent_id IS NULL AND is_deleted = 0',
      orderBy: 'name ASC',
    );
    return maps.map((m) => CategoryModel.fromMap(m)).toList();
  }

  Future<void> _validateCategoryHierarchy(Database db, int? categoryId, int? parentId) async {
    if (parentId == null) return;

    if (categoryId != null && categoryId == parentId) {
      throw Exception('A category cannot be its own parent.');
    }

    final parentMaps = await db.query('categories', where: 'id = ? AND is_deleted = 0', whereArgs: [parentId]);
    if (parentMaps.isEmpty) {
      throw Exception('Selected parent category does not exist.');
    }
    final parent = parentMaps.first;
    final int? parentParentId = parent['parent_id'] as int?;

    if (parentParentId != null) {
      final grandparentMaps = await db.query('categories', where: 'id = ? AND is_deleted = 0', whereArgs: [parentParentId]);
      if (grandparentMaps.isNotEmpty) {
        final grandparent = grandparentMaps.first;
        if (grandparent['parent_id'] != null) {
          throw Exception('Maximum category hierarchy depth is 3 levels. Level 3 categories cannot have child categories.');
        }
      }
    }

    if (categoryId != null) {
      int? currentParentId = parentParentId;
      while (currentParentId != null) {
        if (currentParentId == categoryId) {
          throw Exception('Circular reference detected: A category cannot be a child of its own subcategory/child.');
        }
        final maps = await db.query('categories', where: 'id = ? AND is_deleted = 0', whereArgs: [currentParentId]);
        if (maps.isEmpty) break;
        currentParentId = maps.first['parent_id'] as int?;
      }
    }
  }

  Future<int> insertCategory(CategoryModel category) async {
    final db = await _dbHelper.database;
    await _validateCategoryHierarchy(db, null, category.parentId);

    final existing = await db.query(
      'categories',
      where: 'LOWER(name) = ? AND is_deleted = 0',
      whereArgs: [category.name.trim().toLowerCase()],
    );
    if (existing.isNotEmpty) {
      throw Exception('Category "${category.name}" already exists.');
    }

    return await db.insert('categories', category.toMap());
  }

  Future<bool> updateCategory(CategoryModel category) async {
    final db = await _dbHelper.database;
    await _validateCategoryHierarchy(db, category.id, category.parentId);

    final existing = await db.query(
      'categories',
      where: 'LOWER(name) = ? AND id != ? AND is_deleted = 0',
      whereArgs: [category.name.trim().toLowerCase(), category.id],
    );
    if (existing.isNotEmpty) {
      throw Exception('Category "${category.name}" already exists.');
    }

    final rows = await db.update(
      'categories',
      category.toMap(),
      where: 'id = ?',
      whereArgs: [category.id],
    );
    return rows > 0;
  }

  Future<bool> deleteCategory(int id) async {
    final db = await _dbHelper.database;

    final subcats = await db.query(
      'categories',
      where: 'parent_id = ? AND is_deleted = 0',
      whereArgs: [id],
    );
    if (subcats.isNotEmpty) {
      throw Exception('Cannot delete category because it has ${subcats.length} subcategories. Delete or reassign subcategories first.');
    }

    final products = await db.query(
      'products',
      where: '(category_id = ? OR subcategory_id = ?) AND is_deleted = 0',
      whereArgs: [id, id],
    );

    if (products.isNotEmpty) {
      throw Exception('Cannot delete category because it has ${products.length} active assigned products. Reassign or delete those products first.');
    }

    final now = DateTime.now().toIso8601String();
    final rows = await db.update(
      'categories',
      {
        'is_deleted': 1,
        'updated_at': now,
      },
      where: 'id = ?',
      whereArgs: [id],
    );
    return rows > 0;
  }
}
