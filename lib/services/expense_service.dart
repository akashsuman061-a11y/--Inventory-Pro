import '../core/database/database_helper.dart';
import '../models/expense_model.dart';

class ExpenseService {
  final DatabaseHelper _dbHelper = DatabaseHelper.instance;

  Future<List<ExpenseCategoryModel>> getExpenseCategories() async {
    final db = await _dbHelper.database;
    final maps = await db.query('expense_categories', orderBy: 'name ASC');
    return maps.map((m) => ExpenseCategoryModel.fromMap(m)).toList();
  }

  Future<int> insertExpenseCategory(ExpenseCategoryModel category) async {
    final db = await _dbHelper.database;
    final existing = await db.query(
      'expense_categories',
      where: 'LOWER(name) = ?',
      whereArgs: [category.name.trim().toLowerCase()],
    );
    if (existing.isNotEmpty) {
      throw Exception('Expense category "${category.name}" already exists.');
    }
    return await db.insert('expense_categories', category.toMap());
  }

  Future<List<ExpenseModel>> getAllExpenses({
    int? categoryId,
    String? startDate,
    String? endDate,
  }) async {
    final db = await _dbHelper.database;
    String whereClause = '1 = 1';
    List<dynamic> whereArgs = [];

    if (categoryId != null && categoryId > 0) {
      whereClause += ' AND e.category_id = ?';
      whereArgs.add(categoryId);
    }

    if (startDate != null && startDate.isNotEmpty) {
      whereClause += ' AND e.expense_date >= ?';
      whereArgs.add(startDate);
    }

    if (endDate != null && endDate.isNotEmpty) {
      whereClause += ' AND e.expense_date <= ?';
      whereArgs.add(endDate);
    }

    final maps = await db.rawQuery('''
      SELECT e.*, ec.name as category_name, u.name as created_by_name
      FROM expenses e
      LEFT JOIN expense_categories ec ON e.category_id = ec.id
      LEFT JOIN users u ON e.created_by = u.id
      WHERE $whereClause
      ORDER BY e.expense_date DESC, e.id DESC
    ''', whereArgs);

    return maps.map((m) => ExpenseModel.fromMap(m)).toList();
  }

  Future<int> insertExpense(ExpenseModel expense) async {
    final db = await _dbHelper.database;
    return await db.insert('expenses', expense.toMap());
  }

  Future<bool> updateExpense(ExpenseModel expense) async {
    final db = await _dbHelper.database;
    final rows = await db.update(
      'expenses',
      expense.toMap(),
      where: 'id = ?',
      whereArgs: [expense.id],
    );
    return rows > 0;
  }

  Future<bool> deleteExpense(int id) async {
    final db = await _dbHelper.database;
    final rows = await db.delete('expenses', where: 'id = ?', whereArgs: [id]);
    return rows > 0;
  }
}
