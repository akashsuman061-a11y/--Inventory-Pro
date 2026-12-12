import '../core/database/database_helper.dart';
import '../models/cash_book_model.dart';

class CashBookService {
  final DatabaseHelper _dbHelper = DatabaseHelper.instance;

  Future<List<CashBookModel>> getCashBookEntries({String? startDate, String? endDate}) async {
    final db = await _dbHelper.database;
    String whereClause = '1 = 1';
    List<dynamic> whereArgs = [];

    if (startDate != null && startDate.isNotEmpty) {
      whereClause += ' AND entry_date >= ?';
      whereArgs.add(startDate);
    }
    if (endDate != null && endDate.isNotEmpty) {
      whereClause += ' AND entry_date <= ?';
      whereArgs.add(endDate);
    }

    final maps = await db.query(
      'cash_book',
      where: whereClause,
      whereArgs: whereArgs,
      orderBy: 'entry_date DESC, id DESC',
    );
    return maps.map((m) => CashBookModel.fromMap(m)).toList();
  }

  Future<double> getCurrentCashBalance() async {
    final db = await _dbHelper.database;
    final maps = await db.rawQuery('SELECT running_cash_balance FROM cash_book ORDER BY id DESC LIMIT 1');
    if (maps.isEmpty) return 0.0;
    return (maps.first['running_cash_balance'] as num? ?? 0.0).toDouble();
  }

  Future<int> addCashBookEntry(CashBookModel entry) async {
    final db = await _dbHelper.database;
    return await db.transaction<int>((txn) async {
      final lastCashResult = await txn.rawQuery('SELECT running_cash_balance FROM cash_book ORDER BY id DESC LIMIT 1');
      final currentCash = lastCashResult.isNotEmpty ? (lastCashResult.first['running_cash_balance'] as num).toDouble() : 0.0;

      double change = entry.amount;
      if (entry.entryType == 'Cash Expense' || entry.entryType == 'Cash Withdrawal' || entry.entryType == 'Refund') {
        change = -entry.amount.abs();
      } else {
        change = entry.amount.abs();
      }

      final newCash = currentCash + change;

      return await txn.insert('cash_book', {
        'entry_date': entry.entryDate,
        'entry_type': entry.entryType,
        'amount': entry.amount,
        'reference_type': entry.referenceType,
        'reference_id': entry.referenceId,
        'description': entry.description,
        'running_cash_balance': newCash,
        'created_by': entry.createdBy,
        'created_at': entry.createdAt,
      });
    });
  }
}
