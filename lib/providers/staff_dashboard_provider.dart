import 'package:flutter/material.dart';
import '../core/database/database_helper.dart';

/// Staff-only dashboard data — all queries are filtered by [staffId]
/// (i.e., created_by = staffId). No profit, no expenses, no stock values.
class StaffDashboardData {
  final double todaySalesTotal;
  final int todaySalesCount;
  final int availableProducts;
  final int lowStockCount;
  final int pendingReceivingCount;
  final int recentlyAddedCount;

  const StaffDashboardData({
    required this.todaySalesTotal,
    required this.todaySalesCount,
    required this.availableProducts,
    required this.lowStockCount,
    required this.pendingReceivingCount,
    required this.recentlyAddedCount,
  });

  const StaffDashboardData.zero()
      : todaySalesTotal = 0.0,
        todaySalesCount = 0,
        availableProducts = 0,
        lowStockCount = 0,
        pendingReceivingCount = 0,
        recentlyAddedCount = 0;
}

class StaffRecentSale {
  final String invoiceNumber;
  final double grandTotal;
  final String? customerName;
  final String paymentMethod;
  final String saleDate;
  final String pricingType;

  const StaffRecentSale({
    required this.invoiceNumber,
    required this.grandTotal,
    this.customerName,
    required this.paymentMethod,
    required this.saleDate,
    this.pricingType = 'Retail',
  });
}

class StaffActivity {
  final String activityType;
  final String? details;
  final String createdAt;

  const StaffActivity({
    required this.activityType,
    this.details,
    required this.createdAt,
  });
}

class PendingReceivingItem {
  final String productName;
  final String orderNumber;
  final double remaining;
  final String? supplierName;
  final String? expectedDate;

  const PendingReceivingItem({
    required this.productName,
    required this.orderNumber,
    required this.remaining,
    this.supplierName,
    this.expectedDate,
  });
}

class RecentlyAddedProduct {
  final String name;
  final String? sku;
  final double currentStock;
  final String unit;
  final String createdAt;

  const RecentlyAddedProduct({
    required this.name,
    this.sku,
    required this.currentStock,
    required this.unit,
    required this.createdAt,
  });
}

class LowStockAlertItem {
  final String name;
  final double currentStock;
  final double minStock;
  final String unit;

  const LowStockAlertItem({
    required this.name,
    required this.currentStock,
    required this.minStock,
    required this.unit,
  });
}

class StaffDashboardProvider with ChangeNotifier {
  final DatabaseHelper _db = DatabaseHelper.instance;

  bool _isLoading = false;
  String? _errorMessage;

  StaffDashboardData? _data;
  List<StaffRecentSale> _recentSales = [];
  List<StaffActivity> _recentActivities = [];
  List<PendingReceivingItem> _pendingReceiving = [];
  List<RecentlyAddedProduct> _recentlyAdded = [];
  List<LowStockAlertItem> _lowStockAlerts = [];

  bool get isLoading => _isLoading;
  String? get errorMessage => _errorMessage;
  StaffDashboardData? get data => _data;
  List<StaffRecentSale> get recentSales => _recentSales;
  List<StaffActivity> get recentActivities => _recentActivities;
  List<PendingReceivingItem> get pendingReceiving => _pendingReceiving;
  List<RecentlyAddedProduct> get recentlyAdded => _recentlyAdded;
  List<LowStockAlertItem> get lowStockAlerts => _lowStockAlerts;

  Future<void> loadData(int staffId) async {
    _isLoading = true;
    _errorMessage = null;
    notifyListeners();

    try {
      final db = await _db.database;
      final todayStr = DateTime.now().toIso8601String().substring(0, 10);

      // 1. Today's own sales
      final salesRes = await db.rawQuery('''
        SELECT COUNT(*) as cnt, COALESCE(SUM(grand_total), 0.0) as total
        FROM sales
        WHERE payment_status != 'Cancelled'
          AND date(sale_date) = date(?)
          AND created_by = ?
      ''', [todayStr, staffId]);

      final todaySalesTotal =
          (salesRes.first['total'] as num? ?? 0.0).toDouble();
      final todaySalesCount = salesRes.first['cnt'] as int? ?? 0;

      // 2. Available products (not deleted, in stock)
      final prodRes = await db.rawQuery('''
        SELECT COUNT(*) as cnt FROM products
        WHERE is_deleted = 0 AND current_stock > 0
      ''');
      final availableProducts = prodRes.first['cnt'] as int? ?? 0;

      // 3. Low stock count
      final lowRes = await db.rawQuery('''
        SELECT COUNT(*) as cnt FROM products
        WHERE is_deleted = 0 AND current_stock <= min_stock AND current_stock > 0
      ''');
      final lowStockCount = lowRes.first['cnt'] as int? ?? 0;

      // 4. Pending receiving (open purchase orders)
      final pendRes = await db.rawQuery('''
        SELECT COUNT(*) as cnt FROM purchase_order_items poi
        INNER JOIN purchase_orders po ON poi.purchase_order_id = po.id
        WHERE po.status IN ('ordered', 'partially_received')
          AND poi.ordered_qty > poi.received_qty
      ''');
      final pendingReceivingCount = pendRes.first['cnt'] as int? ?? 0;

      // 5. Recently added products (last 7 days)
      final recentRes = await db.rawQuery('''
        SELECT COUNT(*) as cnt FROM products
        WHERE is_deleted = 0 AND date(created_at) >= date(?, '-7 days')
      ''', [todayStr]);
      final recentlyAddedCount = recentRes.first['cnt'] as int? ?? 0;

      _data = StaffDashboardData(
        todaySalesTotal: todaySalesTotal,
        todaySalesCount: todaySalesCount,
        availableProducts: availableProducts,
        lowStockCount: lowStockCount,
        pendingReceivingCount: pendingReceivingCount,
        recentlyAddedCount: recentlyAddedCount,
      );

      // 6. My recent sales (own only)
      final recentSalesRes = await db.rawQuery('''
        SELECT s.invoice_number, s.grand_total, s.payment_method, s.sale_date, s.pricing_type,
               c.name as customer_name
        FROM sales s
        LEFT JOIN customers c ON s.customer_id = c.id
        WHERE s.payment_status != 'Cancelled' AND s.created_by = ?
        ORDER BY s.sale_date DESC, s.id DESC
        LIMIT 10
      ''', [staffId]);

      _recentSales = recentSalesRes.map((m) {
        return StaffRecentSale(
          invoiceNumber: m['invoice_number'] as String? ?? '',
          grandTotal: (m['grand_total'] as num? ?? 0.0).toDouble(),
          customerName: m['customer_name'] as String?,
          paymentMethod: m['payment_method'] as String? ?? 'Cash',
          saleDate: m['sale_date'] as String? ?? '',
          pricingType: m['pricing_type'] as String? ?? 'Retail',
        );
      }).toList();

      // 7. My activities from staff_activity_logs (own only)
      final actRes = await db.rawQuery('''
        SELECT activity_type, details, created_at
        FROM staff_activity_logs
        WHERE staff_id = ?
        ORDER BY created_at DESC
        LIMIT 10
      ''', [staffId]);

      _recentActivities = actRes.map((m) {
        return StaffActivity(
          activityType: m['activity_type'] as String? ?? 'Activity',
          details: m['details'] as String?,
          createdAt: m['created_at'] as String? ?? '',
        );
      }).toList();

      // 8. Pending receiving items
      final pendItemsRes = await db.rawQuery('''
        SELECT poi.ordered_qty, poi.received_qty, p.name as product_name,
               po.order_number, po.expected_arrival_date, s.name as supplier_name
        FROM purchase_order_items poi
        INNER JOIN purchase_orders po ON poi.purchase_order_id = po.id
        LEFT JOIN products p ON poi.product_id = p.id
        LEFT JOIN suppliers s ON po.supplier_id = s.id
        WHERE po.status IN ('ordered', 'partially_received')
          AND poi.ordered_qty > poi.received_qty
        ORDER BY po.expected_arrival_date ASC
        LIMIT 8
      ''');

      _pendingReceiving = pendItemsRes.map((m) {
        final ordered = (m['ordered_qty'] as num? ?? 0).toDouble();
        final received = (m['received_qty'] as num? ?? 0).toDouble();
        return PendingReceivingItem(
          productName: m['product_name'] as String? ?? 'Product',
          orderNumber: m['order_number'] as String? ?? '',
          remaining: ordered - received,
          supplierName: m['supplier_name'] as String?,
          expectedDate: m['expected_arrival_date'] as String?,
        );
      }).toList();

      // 9. Recently added products (last 7 days)
      final recentProdRes = await db.rawQuery('''
        SELECT name, sku, current_stock, unit, created_at
        FROM products
        WHERE is_deleted = 0 AND date(created_at) >= date(?, '-7 days')
        ORDER BY created_at DESC
        LIMIT 6
      ''', [todayStr]);

      _recentlyAdded = recentProdRes.map((m) {
        return RecentlyAddedProduct(
          name: m['name'] as String? ?? 'Product',
          sku: m['sku'] as String?,
          currentStock: (m['current_stock'] as num? ?? 0).toDouble(),
          unit: m['unit'] as String? ?? 'pcs',
          createdAt: m['created_at'] as String? ?? '',
        );
      }).toList();

      // 10. Low stock alerts
      final lowAlertRes = await db.rawQuery('''
        SELECT name, current_stock, min_stock, unit
        FROM products
        WHERE is_deleted = 0 AND current_stock <= min_stock
        ORDER BY (current_stock - min_stock) ASC
        LIMIT 8
      ''');

      _lowStockAlerts = lowAlertRes.map((m) {
        return LowStockAlertItem(
          name: m['name'] as String? ?? 'Product',
          currentStock: (m['current_stock'] as num? ?? 0).toDouble(),
          minStock: (m['min_stock'] as num? ?? 0).toDouble(),
          unit: m['unit'] as String? ?? 'pcs',
        );
      }).toList();

      _errorMessage = null;
    } catch (e) {
      _errorMessage = e.toString().replaceAll('Exception: ', '');
    } finally {
      _isLoading = false;
      notifyListeners();
    }
  }
}
