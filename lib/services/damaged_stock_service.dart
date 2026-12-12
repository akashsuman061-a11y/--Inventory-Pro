import 'package:flutter/foundation.dart';
import '../core/database/database_helper.dart';
import 'audit_service.dart';
import 'notification_service.dart';

class DamagedStockLogModel {
  final int? id;
  final int productId;
  final String productName;
  final double quantity;
  final String reason;
  final String? notes;
  final int? reportedBy;
  final String? reportedByName;
  final String createdAt;

  DamagedStockLogModel({
    this.id,
    required this.productId,
    required this.productName,
    required this.quantity,
    required this.reason,
    this.notes,
    this.reportedBy,
    this.reportedByName,
    required this.createdAt,
  });

  factory DamagedStockLogModel.fromMap(Map<String, dynamic> map) {
    return DamagedStockLogModel(
      id: map['id'] as int?,
      productId: map['product_id'] as int? ?? 0,
      productName: map['product_name'] as String? ?? 'Product',
      quantity: (map['quantity'] as num? ?? 0.0).toDouble(),
      reason: map['reason'] as String? ?? 'Spoilage / Damage',
      notes: map['notes'] as String?,
      reportedBy: map['reported_by'] as int?,
      reportedByName: map['reported_by_name'] as String?,
      createdAt: map['created_at'] as String? ?? '',
    );
  }

  Map<String, dynamic> toMap() {
    return {
      if (id != null) 'id': id,
      'product_id': productId,
      'product_name': productName,
      'quantity': quantity,
      'reason': reason,
      'notes': notes,
      'reported_by': reportedBy,
      'reported_by_name': reportedByName,
      'created_at': createdAt,
    };
  }
}

class DamagedStockService {
  final DatabaseHelper _dbHelper = DatabaseHelper.instance;
  final NotificationService _notificationService = NotificationService();

  /// Record damaged / heat-spoiled / defective stock adjustment
  Future<bool> logDamagedStock({
    required int productId,
    required double quantity,
    required String reason,
    String? notes,
    required int userId,
    required String userName,
  }) async {
    if (quantity <= 0) {
      throw Exception('Damaged quantity must be greater than 0.');
    }

    final db = await _dbHelper.database;
    final now = DateTime.now().toIso8601String();

    String productName = 'Product';
    double currentStock = 0.0;
    double newStock = 0.0;

    // Execute core database updates inside transaction safely
    await db.transaction((txn) async {
      final prodRes = await txn.query(
        'products',
        where: 'id = ? AND is_deleted = 0',
        whereArgs: [productId],
      );
      if (prodRes.isEmpty) {
        throw Exception('Product not found.');
      }

      final prod = prodRes.first;
      productName = prod['name'] as String? ?? 'Product';
      currentStock = (prod['current_stock'] as num? ?? 0.0).toDouble();

      if (quantity > currentStock) {
        throw Exception(
          'Damaged quantity ($quantity) cannot exceed available stock ($currentStock).',
        );
      }

      newStock = currentStock - quantity;

      // 1. Update product stock
      await txn.update(
        'products',
        {
          'current_stock': newStock,
          'updated_at': now,
        },
        where: 'id = ?',
        whereArgs: [productId],
      );

      // 2. Insert into damaged_stock_logs
      await txn.insert('damaged_stock_logs', {
        'product_id': productId,
        'product_name': productName,
        'quantity': quantity,
        'reason': reason,
        'notes': notes,
        'reported_by': userId,
        'reported_by_name': userName,
        'created_at': now,
      });

      // 3. Insert into stock_transactions audit trail
      await txn.insert('stock_transactions', {
        'product_id': productId,
        'transaction_type': 'DAMAGED_DEDUCTION',
        'quantity': quantity,
        'quantity_in': 0.0,
        'quantity_out': quantity,
        'previous_balance': currentStock,
        'new_balance': newStock,
        'notes': 'Damaged/Spoiled ($reason): ${notes ?? ""}',
        'created_by': userId,
        'created_at': now,
      });
    });

    // Run notifications and audit logging outside the transaction to prevent database locks/deadlocks
    try {
      await _notificationService.createNotification(
        userId: 1, // Admin
        title: '⚠️ DAMAGED / SPOILED STOCK: $productName',
        message: '$quantity units deducted due to "$reason" by $userName. Remaining stock: $newStock.',
        type: 'damaged_stock',
      );

      await _notificationService.checkAndNotifyStockStatus(productId);

      await AuditService.logActivity(
        staffId: userId,
        staffName: userName,
        activityType: 'damaged_stock_recorded',
        relatedId: productId,
        details: 'Deducted $quantity damaged/spoiled units ($reason) for "$productName"',
      );
    } catch (e) {
      debugPrint('Error posting notification/audit after damaged stock log: $e');
    }

    return true;
  }

  /// Get all damaged stock records
  Future<List<DamagedStockLogModel>> getDamagedStockLogs({
    int? productId,
  }) async {
    final db = await _dbHelper.database;
    String whereClause = '1 = 1';
    List<dynamic> whereArgs = [];

    if (productId != null) {
      whereClause += ' AND product_id = ?';
      whereArgs.add(productId);
    }

    final maps = await db.query(
      'damaged_stock_logs',
      where: whereClause,
      whereArgs: whereArgs,
      orderBy: 'created_at DESC, id DESC',
    );

    return maps.map((m) => DamagedStockLogModel.fromMap(m)).toList();
  }
}
