import 'package:flutter/foundation.dart';
import '../core/database/database_helper.dart';

class NotificationModel {
  final int? id;
  final int userId;
  final String title;
  final String message;
  final String type; // 'out_of_stock', 'low_stock', 'damaged_stock', 'restock_request'
  final bool isRead;
  final String createdAt;

  NotificationModel({
    this.id,
    required this.userId,
    required this.title,
    required this.message,
    required this.type,
    this.isRead = false,
    required this.createdAt,
  });

  factory NotificationModel.fromMap(Map<String, dynamic> map) {
    return NotificationModel(
      id: map['id'] as int?,
      userId: map['user_id'] as int? ?? 1,
      title: map['title'] as String? ?? 'Notification',
      message: map['message'] as String? ?? '',
      type: map['type'] as String? ?? 'general',
      isRead: (map['is_read'] as int? ?? 0) == 1,
      createdAt: map['created_at'] as String? ?? '',
    );
  }

  Map<String, dynamic> toMap() {
    return {
      if (id != null) 'id': id,
      'user_id': userId,
      'title': title,
      'message': message,
      'type': type,
      'is_read': isRead ? 1 : 0,
      'created_at': createdAt,
    };
  }
}

class NotificationService {
  final DatabaseHelper _dbHelper = DatabaseHelper.instance;

  /// Create a notification for Admin (user_id = 1 by default)
  Future<int> createNotification({
    int userId = 1,
    required String title,
    required String message,
    required String type,
  }) async {
    try {
      final db = await _dbHelper.database;
      final now = DateTime.now().toIso8601String();

      // Avoid duplicate unread notifications for the same product/type today
      final todayStr = now.substring(0, 10);
      final existing = await db.query(
        'notifications',
        where: 'user_id = ? AND title = ? AND date(created_at) = date(?) AND is_read = 0',
        whereArgs: [userId, title, todayStr],
      );

      if (existing.isNotEmpty) {
        return existing.first['id'] as int;
      }

      return await db.insert('notifications', {
        'user_id': userId,
        'title': title,
        'message': message,
        'type': type,
        'is_read': 0,
        'created_at': now,
      });
    } catch (e) {
      debugPrint('Error creating notification: $e');
      return 0;
    }
  }

  /// Automatically check stock for a specific product and notify admin if out of stock or low stock
  Future<void> checkAndNotifyStockStatus(int productId) async {
    try {
      final db = await _dbHelper.database;
      final res = await db.query(
        'products',
        where: 'id = ? AND is_deleted = 0',
        whereArgs: [productId],
      );

      if (res.isEmpty) return;
      final p = res.first;
      final name = p['name'] as String? ?? 'Product';
      final stock = (p['current_stock'] as num? ?? 0).toDouble();
      final minStock = (p['min_stock'] as num? ?? 0).toDouble();
      final unit = p['unit'] as String? ?? 'pcs';

      if (stock <= 0) {
        await createNotification(
          title: '🚨 OUT OF STOCK: $name',
          message: '$name has 0 $unit remaining in stock! Place a purchase order to replenish stock.',
          type: 'out_of_stock',
        );
      } else if (stock <= minStock) {
        await createNotification(
          title: '⚠️ LOW STOCK ALERT: $name',
          message: '$name has only ${stock.toStringAsFixed(0)} $unit left (Min limit: ${minStock.toStringAsFixed(0)} $unit).',
          type: 'low_stock',
        );
      }
    } catch (e) {
      debugPrint('Error checking stock status: $e');
    }
  }

  /// Scan all products and trigger notifications for any out-of-stock or low-stock products
  Future<void> scanAllProductsAndNotify() async {
    try {
      final db = await _dbHelper.database;
      final products = await db.query('products', where: 'is_deleted = 0');
      for (final p in products) {
        final id = p['id'] as int;
        await checkAndNotifyStockStatus(id);
      }
      await checkAndNotifyDuePurchases();
    } catch (e) {
      debugPrint('Error scanning products for notifications: $e');
    }
  }

  /// Check unpaid purchase orders and notify admin about due payments
  Future<void> checkAndNotifyDuePurchases() async {
    try {
      final db = await _dbHelper.database;
      final duePurchases = await db.rawQuery('''
        SELECT p.*, s.name as supplier_name
        FROM purchases p
        LEFT JOIN suppliers s ON p.supplier_id = s.id
        WHERE p.purchase_status != 'Cancelled' AND (p.grand_total - p.paid_amount) > 0.001
      ''');

      for (final p in duePurchases) {
        final poNumber = p['purchase_number'] as String? ?? 'PO';
        final supplierName = p['supplier_name'] as String? ?? 'Supplier';
        final dueAmount = ((p['grand_total'] as num? ?? 0.0) - (p['paid_amount'] as num? ?? 0.0)).toDouble();

        await createNotification(
          title: '💳 PAYMENT DUE: PO #$poNumber',
          message: 'Supplier $supplierName has an unpaid due balance of ₹${dueAmount.toStringAsFixed(2)}. Tap to settle payment.',
          type: 'purchase_due',
        );
      }
    } catch (e) {
      debugPrint('Error checking due purchases: $e');
    }
  }

  /// Get all notifications for user
  Future<List<NotificationModel>> getNotifications({
    int userId = 1,
    bool unreadOnly = false,
  }) async {
    final db = await _dbHelper.database;
    String whereClause = 'user_id = ?';
    List<dynamic> whereArgs = [userId];

    if (unreadOnly) {
      whereClause += ' AND is_read = 0';
    }

    final maps = await db.query(
      'notifications',
      where: whereClause,
      whereArgs: whereArgs,
      orderBy: 'created_at DESC, id DESC',
      limit: 50,
    );

    return maps.map((m) => NotificationModel.fromMap(m)).toList();
  }

  /// Get count of unread notifications
  Future<int> getUnreadCount({int userId = 1}) async {
    final db = await _dbHelper.database;
    final res = await db.rawQuery(
      'SELECT COUNT(*) as cnt FROM notifications WHERE user_id = ? AND is_read = 0',
      [userId],
    );
    return res.first['cnt'] as int? ?? 0;
  }

  /// Mark notification as read
  Future<void> markAsRead(int notificationId) async {
    final db = await _dbHelper.database;
    await db.update(
      'notifications',
      {'is_read': 1},
      where: 'id = ?',
      whereArgs: [notificationId],
    );
  }

  /// Mark all notifications as read
  Future<void> markAllAsRead({int userId = 1}) async {
    final db = await _dbHelper.database;
    await db.update(
      'notifications',
      {'is_read': 1},
      where: 'user_id = ?',
      whereArgs: [userId],
    );
  }

  /// Clear all notifications
  Future<void> clearAll({int userId = 1}) async {
    final db = await _dbHelper.database;
    await db.delete('notifications', where: 'user_id = ?', whereArgs: [userId]);
  }
}
