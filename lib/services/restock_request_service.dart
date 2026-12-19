import 'package:sqflite/sqflite.dart';
import '../core/database/database_helper.dart';

class RestockRequestModel {
  final int? id;
  final int productId;
  final String productName;
  final double requestedQty;
  final String status; // 'Pending', 'Approved', 'Rejected'
  final int requestedBy;
  final String? requestedByName;
  final String createdAt;

  RestockRequestModel({
    this.id,
    required this.productId,
    required this.productName,
    required this.requestedQty,
    this.status = 'Pending',
    required this.requestedBy,
    this.requestedByName,
    required this.createdAt,
  });

  Map<String, dynamic> toMap() {
    return {
      if (id != null) 'id': id,
      'product_id': productId,
      'product_name': productName,
      'requested_qty': requestedQty,
      'status': status,
      'requested_by': requestedBy,
      'requested_by_name': requestedByName,
      'created_at': createdAt,
    };
  }

  factory RestockRequestModel.fromMap(Map<String, dynamic> map) {
    return RestockRequestModel(
      id: map['id'] as int?,
      productId: map['product_id'] as int? ?? 0,
      productName: map['product_name'] as String? ?? '',
      requestedQty: (map['requested_qty'] as num? ?? 0.0).toDouble(),
      status: map['status'] as String? ?? 'Pending',
      requestedBy: map['requested_by'] as int? ?? 1,
      requestedByName: map['requested_by_name'] as String?,
      createdAt: map['created_at'] as String? ?? '',
    );
  }
}

class RestockRequestService {
  final DatabaseHelper _dbHelper = DatabaseHelper.instance;

  Future<void> _ensureTable(Database db) async {
    await db.execute('''
      CREATE TABLE IF NOT EXISTS restock_requests (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        product_id INTEGER,
        product_name TEXT,
        requested_qty REAL NOT NULL,
        status TEXT DEFAULT 'Pending',
        requested_by INTEGER,
        requested_by_name TEXT,
        created_at TEXT
      )
    ''');
  }

  Future<int> createRequest(RestockRequestModel request) async {
    final db = await _dbHelper.database;
    await _ensureTable(db);
    return await db.insert('restock_requests', request.toMap());
  }

  Future<List<RestockRequestModel>> getRequests() async {
    final db = await _dbHelper.database;
    await _ensureTable(db);
    final maps = await db.query('restock_requests', orderBy: 'id DESC');
    return maps.map((m) => RestockRequestModel.fromMap(m)).toList();
  }

  Future<void> updateStatus(int id, String status) async {
    final db = await _dbHelper.database;
    await _ensureTable(db);
    await db.update('restock_requests', {'status': status}, where: 'id = ?', whereArgs: [id]);
  }
}
