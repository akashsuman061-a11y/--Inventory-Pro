import '../core/database/database_helper.dart';

enum DateFilterType {
  today,
  yesterday,
  thisWeek,
  lastWeek,
  last7Days,
  last30Days,
  thisMonth,
  lastMonth,
  thisYear,
  lastYear,
  custom,
}

class EnhancedDashboardMetrics {
  final double salesTotal;
  final double netProfit;
  final double cogs;
  final double purchasesTotal;
  final double expensesTotal;
  final int salesTxCount;
  final double avgBillValue;
  final double prevSalesTotal;
  final double salesGrowthPercent;

  final int totalProducts;
  final double totalStockValue;
  final int inStockCount;
  final int lowStockCount;
  final int outOfStockCount;

  final double customerOutstanding;
  final double supplierOutstanding;

  final double cashCollection;
  final double digitalCollection;
  final double cashBalance;

  final double retailSalesTotal;
  final double wholesaleSalesTotal;
  final int retailTxCount;
  final int wholesaleTxCount;

  EnhancedDashboardMetrics({
    required this.salesTotal,
    required this.netProfit,
    required this.cogs,
    required this.purchasesTotal,
    required this.expensesTotal,
    required this.salesTxCount,
    required this.avgBillValue,
    required this.prevSalesTotal,
    required this.salesGrowthPercent,
    required this.totalProducts,
    required this.totalStockValue,
    required this.inStockCount,
    required this.lowStockCount,
    required this.outOfStockCount,
    required this.customerOutstanding,
    required this.supplierOutstanding,
    required this.cashCollection,
    required this.digitalCollection,
    required this.cashBalance,
    required this.retailSalesTotal,
    required this.wholesaleSalesTotal,
    required this.retailTxCount,
    required this.wholesaleTxCount,
  });

  factory EnhancedDashboardMetrics.zero() {
    return EnhancedDashboardMetrics(
      salesTotal: 0.0,
      netProfit: 0.0,
      cogs: 0.0,
      purchasesTotal: 0.0,
      expensesTotal: 0.0,
      salesTxCount: 0,
      avgBillValue: 0.0,
      prevSalesTotal: 0.0,
      salesGrowthPercent: 0.0,
      totalProducts: 0,
      totalStockValue: 0.0,
      inStockCount: 0,
      lowStockCount: 0,
      outOfStockCount: 0,
      customerOutstanding: 0.0,
      supplierOutstanding: 0.0,
      cashCollection: 0.0,
      digitalCollection: 0.0,
      cashBalance: 0.0,
      retailSalesTotal: 0.0,
      wholesaleSalesTotal: 0.0,
      retailTxCount: 0,
      wholesaleTxCount: 0,
    );
  }
}

class PaymentMethodBreakdownData {
  final String method;
  final double amount;
  final double percentage;

  PaymentMethodBreakdownData({
    required this.method,
    required this.amount,
    required this.percentage,
  });
}

class ExpiryAlertMetrics {
  final int expiredCount;
  final double expiredQty;
  final int expiring7DaysCount;
  final double expiring7DaysQty;
  final int expiring30DaysCount;
  final double expiring30DaysQty;
  final int expiring90DaysCount;
  final double expiring90DaysQty;

  ExpiryAlertMetrics({
    required this.expiredCount,
    required this.expiredQty,
    required this.expiring7DaysCount,
    required this.expiring7DaysQty,
    required this.expiring30DaysCount,
    required this.expiring30DaysQty,
    required this.expiring90DaysCount,
    required this.expiring90DaysQty,
  });
}

class TopProductAnalyticsData {
  final String productName;
  final String sku;
  final double totalQuantity;
  final double totalRevenue;
  final double totalProfit;

  TopProductAnalyticsData({
    required this.productName,
    required this.sku,
    required this.totalQuantity,
    required this.totalRevenue,
    required this.totalProfit,
  });
}

class SlowMovingProductData {
  final String productName;
  final String sku;
  final String categoryName;
  final double currentStock;
  final String? lastSoldDate;

  SlowMovingProductData({
    required this.productName,
    required this.sku,
    required this.categoryName,
    required this.currentStock,
    this.lastSoldDate,
  });
}

class StaffPerformanceData {
  final int staffId;
  final String staffName;
  final int salesCount;
  final double totalSalesAmount;

  StaffPerformanceData({
    required this.staffId,
    required this.staffName,
    required this.salesCount,
    required this.totalSalesAmount,
  });
}

class RecentActivityItem {
  final String type;
  final String reference;
  final double amount;
  final String date;

  RecentActivityItem({
    required this.type,
    required this.reference,
    required this.amount,
    required this.date,
  });
}

class MonthlyChartData {
  final String label;
  final double amount;

  MonthlyChartData(this.label, this.amount);
}

class CategoryStockChartData {
  final String categoryName;
  final double stockValue;
  final int count;
  final double totalQuantity;

  CategoryStockChartData(this.categoryName, this.stockValue, this.count, this.totalQuantity);
}

class ReportService {
  final DatabaseHelper _dbHelper = DatabaseHelper.instance;

  Future<EnhancedDashboardMetrics> getEnhancedDashboardMetrics({
    required String startDate,
    required String endDate,
    required String prevStartDate,
    required String prevEndDate,
  }) async {
    final db = await _dbHelper.database;

    // 1. Sales & Transaction Count
    final salesResult = await db.rawQuery('''
      SELECT COUNT(*) as tx_cnt, COALESCE(SUM(grand_total), 0.0) as sales_sum
      FROM sales 
      WHERE payment_status != 'Cancelled' AND date(sale_date) >= date(?) AND date(sale_date) <= date(?)
    ''', [startDate, endDate]);

    final salesTxCount = (salesResult.first['tx_cnt'] as int? ?? 0);
    final salesTotal = (salesResult.first['sales_sum'] as num? ?? 0.0).toDouble();
    final avgBillValue = salesTxCount > 0 ? salesTotal / salesTxCount : 0.0;

    // Previous Period Sales for Growth Comparison
    final prevSalesResult = await db.rawQuery('''
      SELECT COALESCE(SUM(grand_total), 0.0) as prev_sales_sum
      FROM sales 
      WHERE payment_status != 'Cancelled' AND date(sale_date) >= date(?) AND date(sale_date) <= date(?)
    ''', [prevStartDate, prevEndDate]);
    final prevSalesTotal = (prevSalesResult.first['prev_sales_sum'] as num? ?? 0.0).toDouble();

    double salesGrowthPercent = 0.0;
    if (prevSalesTotal > 0) {
      salesGrowthPercent = ((salesTotal - prevSalesTotal) / prevSalesTotal) * 100;
    } else if (salesTotal > 0) {
      salesGrowthPercent = 100.0;
    }

    final retailRes = await db.rawQuery('''
      SELECT COUNT(*) as cnt, COALESCE(SUM(grand_total), 0.0) as sum
      FROM sales
      WHERE payment_status != 'Cancelled' AND pricing_type = 'Retail' AND date(sale_date) >= date(?) AND date(sale_date) <= date(?)
    ''', [startDate, endDate]);
    final retailTxCount = (retailRes.first['cnt'] as int? ?? 0);
    final retailSalesTotal = (retailRes.first['sum'] as num? ?? 0.0).toDouble();

    final wholesaleRes = await db.rawQuery('''
      SELECT COUNT(*) as cnt, COALESCE(SUM(grand_total), 0.0) as sum
      FROM sales
      WHERE payment_status != 'Cancelled' AND pricing_type = 'Wholesale' AND date(sale_date) >= date(?) AND date(sale_date) <= date(?)
    ''', [startDate, endDate]);
    final wholesaleTxCount = (wholesaleRes.first['cnt'] as int? ?? 0);
    final wholesaleSalesTotal = (wholesaleRes.first['sum'] as num? ?? 0.0).toDouble();

    // 2. Cost of Goods Sold (COGS)
    final cogsResult = await db.rawQuery('''
      SELECT COALESCE(SUM(si.quantity * pr.purchase_price), 0.0) as cogs_sum
      FROM sale_items si
      INNER JOIN sales s ON si.sale_id = s.id
      INNER JOIN products pr ON si.product_id = pr.id
      WHERE s.payment_status != 'Cancelled' AND date(s.sale_date) >= date(?) AND date(s.sale_date) <= date(?)
    ''', [startDate, endDate]);
    final cogs = (cogsResult.first['cogs_sum'] as num? ?? 0.0).toDouble();

    // 3. Purchases Total
    final purchaseResult = await db.rawQuery('''
      SELECT COALESCE(SUM(grand_total), 0.0) as purchase_sum
      FROM purchases
      WHERE date(purchase_date) >= date(?) AND date(purchase_date) <= date(?)
    ''', [startDate, endDate]);
    final purchasesTotal = (purchaseResult.first['purchase_sum'] as num? ?? 0.0).toDouble();

    // 4. Expenses Total
    final expenseResult = await db.rawQuery('''
      SELECT COALESCE(SUM(amount), 0.0) as expense_sum
      FROM expenses
      WHERE date(expense_date) >= date(?) AND date(expense_date) <= date(?)
    ''', [startDate, endDate]);
    final expensesTotal = (expenseResult.first['expense_sum'] as num? ?? 0.0).toDouble();

    // 5. Net Profit = Sales - COGS - Expenses
    final netProfit = salesTotal - cogs - expensesTotal;

    // 6. Product Stock Metrics
    final prodResult = await db.rawQuery('''
      SELECT 
        COUNT(*) as total_count,
        COALESCE(SUM(current_stock * purchase_price), 0.0) as total_val,
        SUM(CASE WHEN current_stock > min_stock THEN 1 ELSE 0 END) as in_cnt,
        SUM(CASE WHEN current_stock <= min_stock AND current_stock > 0 THEN 1 ELSE 0 END) as low_cnt,
        SUM(CASE WHEN current_stock <= 0 THEN 1 ELSE 0 END) as out_cnt
      FROM products
      WHERE is_deleted = 0
    ''');

    final totalProducts = (prodResult.first['total_count'] as int? ?? 0);
    final totalStockValue = (prodResult.first['total_val'] as num? ?? 0.0).toDouble();
    final inStockCount = (prodResult.first['in_cnt'] as int? ?? 0);
    final lowStockCount = (prodResult.first['low_cnt'] as int? ?? 0);
    final outOfStockCount = (prodResult.first['out_cnt'] as int? ?? 0);

    // 7. Customer & Supplier Dues
    final custResult = await db.rawQuery('SELECT COALESCE(SUM(balance), 0.0) as cnt FROM customers WHERE is_deleted = 0');
    final customerOutstanding = (custResult.first['cnt'] as num? ?? 0.0).toDouble();

    final suppResult = await db.rawQuery('''
      SELECT COALESCE(SUM(grand_total - paid_amount), 0.0) as supp_sum
      FROM purchases
      WHERE purchase_status != 'Cancelled' AND (grand_total - paid_amount) > 0.001
    ''');
    final supplierOutstanding = (suppResult.first['supp_sum'] as num? ?? 0.0).toDouble();

    // 8. Cash vs Digital Collection
    final cashResult = await db.rawQuery('''
      SELECT COALESCE(SUM(amount), 0.0) as cash_sum
      FROM payment_transactions
      WHERE payment_method = 'Cash' AND date(payment_date) >= date(?) AND date(payment_date) <= date(?)
    ''', [startDate, endDate]);
    final cashCollection = (cashResult.first['cash_sum'] as num? ?? 0.0).toDouble();

    final digitalResult = await db.rawQuery('''
      SELECT COALESCE(SUM(amount), 0.0) as digi_sum
      FROM payment_transactions
      WHERE payment_method != 'Cash' AND payment_method != 'Credit' AND date(payment_date) >= date(?) AND date(payment_date) <= date(?)
    ''', [startDate, endDate]);
    final digitalCollection = (digitalResult.first['digi_sum'] as num? ?? 0.0).toDouble();

    final cashBookRes = await db.rawQuery('SELECT running_cash_balance FROM cash_book ORDER BY id DESC LIMIT 1');
    final cashBalance = cashBookRes.isNotEmpty ? (cashBookRes.first['running_cash_balance'] as num? ?? 0.0).toDouble() : 0.0;

    return EnhancedDashboardMetrics(
      salesTotal: salesTotal,
      netProfit: netProfit,
      cogs: cogs,
      purchasesTotal: purchasesTotal,
      expensesTotal: expensesTotal,
      salesTxCount: salesTxCount,
      avgBillValue: avgBillValue,
      prevSalesTotal: prevSalesTotal,
      salesGrowthPercent: salesGrowthPercent,
      totalProducts: totalProducts,
      totalStockValue: totalStockValue,
      inStockCount: inStockCount,
      lowStockCount: lowStockCount,
      outOfStockCount: outOfStockCount,
      customerOutstanding: customerOutstanding,
      supplierOutstanding: supplierOutstanding,
      cashCollection: cashCollection,
      digitalCollection: digitalCollection,
      cashBalance: cashBalance,
      retailSalesTotal: retailSalesTotal,
      wholesaleSalesTotal: wholesaleSalesTotal,
      retailTxCount: retailTxCount,
      wholesaleTxCount: wholesaleTxCount,
    );
  }

  Future<List<PaymentMethodBreakdownData>> getPaymentMethodBreakdown({
    required String startDate,
    required String endDate,
  }) async {
    final db = await _dbHelper.database;
    final maps = await db.rawQuery('''
      SELECT payment_method, COALESCE(SUM(amount), 0.0) as total_amt
      FROM payment_transactions
      WHERE date(payment_date) >= date(?) AND date(payment_date) <= date(?)
      GROUP BY payment_method
      ORDER BY total_amt DESC
    ''', [startDate, endDate]);

    final double totalPaymentSum = maps.fold(0.0, (sum, m) => sum + (m['total_amt'] as num).toDouble());

    return maps.map((m) {
      final method = m['payment_method'] as String? ?? 'Cash';
      final amt = (m['total_amt'] as num? ?? 0.0).toDouble();
      final pct = totalPaymentSum > 0 ? (amt / totalPaymentSum) * 100 : 0.0;
      return PaymentMethodBreakdownData(method: method, amount: amt, percentage: pct);
    }).toList();
  }

  Future<ExpiryAlertMetrics> getExpiryAlertMetrics() async {
    final db = await _dbHelper.database;
    final now = DateTime.now();
    final nowStr = now.toIso8601String().substring(0, 10);
    final in7DaysStr = now.add(const Duration(days: 7)).toIso8601String().substring(0, 10);
    final in30DaysStr = now.add(const Duration(days: 30)).toIso8601String().substring(0, 10);
    final in90DaysStr = now.add(const Duration(days: 90)).toIso8601String().substring(0, 10);

    final maps = await db.rawQuery('''
      SELECT 
        SUM(CASE WHEN expiry_date < ? THEN 1 ELSE 0 END) as exp_cnt,
        COALESCE(SUM(CASE WHEN expiry_date < ? THEN available_quantity ELSE 0 END), 0.0) as exp_qty,
        SUM(CASE WHEN expiry_date >= ? AND expiry_date <= ? THEN 1 ELSE 0 END) as exp7_cnt,
        COALESCE(SUM(CASE WHEN expiry_date >= ? AND expiry_date <= ? THEN available_quantity ELSE 0 END), 0.0) as exp7_qty,
        SUM(CASE WHEN expiry_date >= ? AND expiry_date <= ? THEN 1 ELSE 0 END) as exp30_cnt,
        COALESCE(SUM(CASE WHEN expiry_date >= ? AND expiry_date <= ? THEN available_quantity ELSE 0 END), 0.0) as exp30_qty,
        SUM(CASE WHEN expiry_date >= ? AND expiry_date <= ? THEN 1 ELSE 0 END) as exp90_cnt,
        COALESCE(SUM(CASE WHEN expiry_date >= ? AND expiry_date <= ? THEN available_quantity ELSE 0 END), 0.0) as exp90_qty
      FROM product_batches pb
      INNER JOIN products p ON pb.product_id = p.id
      WHERE pb.available_quantity > 0 AND pb.status = 'active' AND p.is_deleted = 0
    ''', [
      nowStr, nowStr,
      nowStr, in7DaysStr, nowStr, in7DaysStr,
      nowStr, in30DaysStr, nowStr, in30DaysStr,
      nowStr, in90DaysStr, nowStr, in90DaysStr,
    ]);

    final f = maps.first;
    return ExpiryAlertMetrics(
      expiredCount: (f['exp_cnt'] as int? ?? 0),
      expiredQty: (f['exp_qty'] as num? ?? 0.0).toDouble(),
      expiring7DaysCount: (f['exp7_cnt'] as int? ?? 0),
      expiring7DaysQty: (f['exp7_qty'] as num? ?? 0.0).toDouble(),
      expiring30DaysCount: (f['exp30_cnt'] as int? ?? 0),
      expiring30DaysQty: (f['exp30_qty'] as num? ?? 0.0).toDouble(),
      expiring90DaysCount: (f['exp90_cnt'] as int? ?? 0),
      expiring90DaysQty: (f['exp90_qty'] as num? ?? 0.0).toDouble(),
    );
  }

  Future<List<TopProductAnalyticsData>> getTopProductsAnalytics({
    required String startDate,
    required String endDate,
    int limit = 5,
  }) async {
    final db = await _dbHelper.database;
    final maps = await db.rawQuery('''
      SELECT 
        pr.name as prod_name, 
        pr.sku as prod_sku, 
        COALESCE(SUM(si.quantity), 0.0) as total_qty, 
        COALESCE(SUM(si.total_price), 0.0) as total_rev,
        COALESCE(SUM(si.total_price - (si.quantity * pr.purchase_price)), 0.0) as total_profit
      FROM sale_items si
      INNER JOIN sales s ON si.sale_id = s.id
      INNER JOIN products pr ON si.product_id = pr.id
      WHERE s.payment_status != 'Cancelled' AND date(s.sale_date) >= date(?) AND date(s.sale_date) <= date(?)
      GROUP BY si.product_id
      ORDER BY total_rev DESC
      LIMIT ?
    ''', [startDate, endDate, limit]);

    return maps.map((m) {
      return TopProductAnalyticsData(
        productName: m['prod_name'] as String? ?? 'Product',
        sku: m['prod_sku'] as String? ?? '',
        totalQuantity: (m['total_qty'] as num? ?? 0.0).toDouble(),
        totalRevenue: (m['total_rev'] as num? ?? 0.0).toDouble(),
        totalProfit: (m['total_profit'] as num? ?? 0.0).toDouble(),
      );
    }).toList();
  }

  Future<List<SlowMovingProductData>> getSlowMovingProducts({int limit = 5}) async {
    final db = await _dbHelper.database;
    final maps = await db.rawQuery('''
      SELECT p.name as prod_name, p.sku as prod_sku, COALESCE(c.name, 'General') as cat_name, p.current_stock, MAX(s.sale_date) as last_sold
      FROM products p
      LEFT JOIN categories c ON p.category_id = c.id
      LEFT JOIN sale_items si ON p.id = si.product_id
      LEFT JOIN sales s ON si.sale_id = s.id AND s.payment_status != 'Cancelled'
      WHERE p.is_deleted = 0 AND p.current_stock > 0
      GROUP BY p.id
      ORDER BY last_sold ASC, p.current_stock DESC
      LIMIT ?
    ''', [limit]);

    return maps.map((m) {
      return SlowMovingProductData(
        productName: m['prod_name'] as String? ?? 'Product',
        sku: m['prod_sku'] as String? ?? '',
        categoryName: m['cat_name'] as String? ?? 'General',
        currentStock: (m['current_stock'] as num? ?? 0.0).toDouble(),
        lastSoldDate: m['last_sold'] as String?,
      );
    }).toList();
  }

  Future<List<RecentActivityItem>> getRecentBusinessActivity({int limit = 8}) async {
    final db = await _dbHelper.database;
    final maps = await db.rawQuery('''
      SELECT 'Sale' as act_type, invoice_number as ref_name, grand_total as amt, sale_date as act_date FROM sales WHERE payment_status != 'Cancelled'
      UNION ALL
      SELECT 'Purchase' as act_type, invoice_number as ref_name, grand_total as amt, purchase_date as act_date FROM purchases
      UNION ALL
      SELECT 'Expense' as act_type, COALESCE(description, 'Expense') as ref_name, amount as amt, expense_date as act_date FROM expenses
      UNION ALL
      SELECT 'Customer Payment' as act_type, COALESCE(description, 'Payment') as ref_name, amount as amt, transaction_date as act_date FROM customer_ledger WHERE transaction_type = 'Payment Received'
      UNION ALL
      SELECT 'Supplier Payment' as act_type, COALESCE(description, 'Payment') as ref_name, amount as amt, transaction_date as act_date FROM supplier_ledger WHERE transaction_type = 'Supplier Payment'
      ORDER BY act_date DESC
      LIMIT ?
    ''', [limit]);

    return maps.map((m) {
      return RecentActivityItem(
        type: m['act_type'] as String? ?? 'Activity',
        reference: m['ref_name'] as String? ?? '',
        amount: (m['amt'] as num? ?? 0.0).toDouble(),
        date: m['act_date'] as String? ?? '',
      );
    }).toList();
  }

  Future<List<MonthlyChartData>> getSalesTrendAnalytics({
    required String startDate,
    required String endDate,
  }) async {
    final db = await _dbHelper.database;
    final maps = await db.rawQuery('''
      SELECT date(sale_date) as day_key, COALESCE(SUM(grand_total), 0.0) as total
      FROM sales
      WHERE payment_status != 'Cancelled' AND date(sale_date) >= date(?) AND date(sale_date) <= date(?)
      GROUP BY day_key
      ORDER BY day_key ASC
    ''', [startDate, endDate]);

    return maps.map((m) {
      final key = m['day_key'] as String? ?? 'N/A';
      final total = (m['total'] as num? ?? 0.0).toDouble();
      return MonthlyChartData(key, total);
    }).toList();
  }

  Future<List<CategoryStockChartData>> getCategoryStockDistribution() async {
    final db = await _dbHelper.database;
    final maps = await db.rawQuery('''
      SELECT c.name as cat_name, COALESCE(SUM(p.current_stock * p.purchase_price), 0.0) as val, COUNT(p.id) as cnt, COALESCE(SUM(p.current_stock), 0.0) as total_qty
      FROM categories c
      LEFT JOIN products p ON c.id = p.category_id AND p.is_deleted = 0
      WHERE c.is_deleted = 0
      GROUP BY c.id
      ORDER BY val DESC
    ''');

    return maps.map((m) {
      return CategoryStockChartData(
        m['cat_name'] as String? ?? 'Uncategorized',
        (m['val'] as num? ?? 0.0).toDouble(),
        (m['cnt'] as int? ?? 0),
        (m['total_qty'] as num? ?? 0.0).toDouble(),
      );
    }).toList();
  }

  Future<GstSummaryReport> getGstSummaryReport({
    required String startDate,
    required String endDate,
  }) async {
    final db = await _dbHelper.database;
    final salesRes = await db.rawQuery('''
      SELECT 
        COALESCE(SUM(s.total_amount), 0.0) as taxable,
        COALESCE(SUM(s.tax), 0.0) as gst,
        COALESCE(SUM(si.cgst_amount), 0.0) as cgst,
        COALESCE(SUM(si.sgst_amount), 0.0) as sgst,
        COALESCE(SUM(si.igst_amount), 0.0) as igst
      FROM sales s
      LEFT JOIN sale_items si ON s.id = si.sale_id
      WHERE s.payment_status != 'Cancelled' AND date(s.sale_date) >= date(?) AND date(s.sale_date) <= date(?)
    ''', [startDate, endDate]);

    final row = salesRes.first;
    final taxable = (row['taxable'] as num? ?? 0.0).toDouble();
    final gst = (row['gst'] as num? ?? 0.0).toDouble();
    final cgst = (row['cgst'] as num? ?? 0.0).toDouble();
    final sgst = (row['sgst'] as num? ?? 0.0).toDouble();
    final igst = (row['igst'] as num? ?? 0.0).toDouble();

    final rateWise = await db.rawQuery('''
      SELECT si.gst_rate, COALESCE(SUM(si.quantity * si.unit_price), 0.0) as taxable_val, COALESCE(SUM(si.gst_amount), 0.0) as tax_val
      FROM sale_items si
      INNER JOIN sales s ON si.sale_id = s.id
      WHERE s.payment_status != 'Cancelled' AND date(s.sale_date) >= date(?) AND date(s.sale_date) <= date(?)
      GROUP BY si.gst_rate
    ''', [startDate, endDate]);

    final hsnWise = await db.rawQuery('''
      SELECT COALESCE(si.hsn_sac, p.hsn_sac, 'N/A') as hsn, COALESCE(SUM(si.quantity * si.unit_price), 0.0) as taxable_val, COALESCE(SUM(si.gst_amount), 0.0) as tax_val
      FROM sale_items si
      INNER JOIN sales s ON si.sale_id = s.id
      LEFT JOIN products p ON si.product_id = p.id
      WHERE s.payment_status != 'Cancelled' AND date(s.sale_date) >= date(?) AND date(s.sale_date) <= date(?)
      GROUP BY hsn
    ''', [startDate, endDate]);

    return GstSummaryReport(
      totalTaxableSales: taxable,
      totalGstCollected: gst,
      totalCgst: cgst,
      totalSgst: sgst,
      totalIgst: igst,
      rateWise: rateWise,
      hsnWise: hsnWise,
    );
  }

  Future<DiscountSummaryReport> getDiscountSummaryReport({
    required String startDate,
    required String endDate,
  }) async {
    final db = await _dbHelper.database;
    final salesRes = await db.rawQuery('''
      SELECT COALESCE(SUM(discount), 0.0) as total_disc
      FROM sales
      WHERE payment_status != 'Cancelled' AND date(sale_date) >= date(?) AND date(sale_date) <= date(?)
    ''', [startDate, endDate]);

    final totalDisc = (salesRes.first['total_disc'] as num? ?? 0.0).toDouble();

    final prodDisc = await db.rawQuery('''
      SELECT pr.name as product_name, pr.image_path as image_path, COALESCE(SUM(si.discount_amount), 0.0) as disc_sum
      FROM sale_items si
      INNER JOIN sales s ON si.sale_id = s.id
      LEFT JOIN products pr ON si.product_id = pr.id
      WHERE s.payment_status != 'Cancelled' AND date(s.sale_date) >= date(?) AND date(s.sale_date) <= date(?)
      GROUP BY si.product_id, pr.name, pr.image_path
      ORDER BY disc_sum DESC
    ''', [startDate, endDate]);

    final recentDiscounts = await db.rawQuery('''
      SELECT invoice_number, discount, sale_date
      FROM sales
      WHERE payment_status != 'Cancelled' AND discount > 0 AND date(sale_date) >= date(?) AND date(sale_date) <= date(?)
      ORDER BY sale_date DESC
      LIMIT 20
    ''', [startDate, endDate]);

    return DiscountSummaryReport(
      totalDiscountsGiven: totalDisc,
      productWiseDiscounts: prodDisc,
      recentDiscounts: recentDiscounts,
    );
  }

  Future<List<StaffPerformanceData>> getStaffPerformanceSummary({
    required String startDate,
    required String endDate,
  }) async {
    final db = await _dbHelper.database;
    final maps = await db.rawQuery('''
      SELECT u.id as staff_id, u.name as staff_name, 
             COUNT(s.id) as sales_count, 
             COALESCE(SUM(s.grand_total), 0.0) as total_sales_amount
      FROM users u
      LEFT JOIN sales s ON u.id = s.created_by AND s.payment_status != 'Cancelled' AND date(s.sale_date) >= date(?) AND date(s.sale_date) <= date(?)
      GROUP BY u.id
      ORDER BY total_sales_amount DESC
    ''', [startDate, endDate]);

    return maps.map((m) => StaffPerformanceData(
      staffId: m['staff_id'] as int? ?? 1,
      staffName: m['staff_name'] as String? ?? 'Staff',
      salesCount: (m['sales_count'] as int? ?? 0),
      totalSalesAmount: (m['total_sales_amount'] as num? ?? 0.0).toDouble(),
    )).toList();
  }

  Future<ExpenseAnalyticsSummary> getExpenseAnalytics({
    required String startDate,
    required String endDate,
  }) async {
    final db = await _dbHelper.database;

    final catMaps = await db.rawQuery('''
      SELECT COALESCE(ec.name, 'General') as category_name,
             COUNT(e.id) as tx_count,
             COALESCE(SUM(e.amount), 0.0) as total_amount
      FROM expenses e
      LEFT JOIN expense_categories ec ON e.category_id = ec.id
      WHERE date(e.expense_date) >= date(?) AND date(e.expense_date) <= date(?)
      GROUP BY e.category_id, ec.name
      ORDER BY total_amount DESC
    ''', [startDate, endDate]);

    final recentMaps = await db.rawQuery('''
      SELECT e.id,
             COALESCE(ec.name, 'General') as category_name,
             e.amount,
             e.expense_date,
             COALESCE(e.payment_method, 'Cash') as payment_method,
             COALESCE(e.description, '') as description
      FROM expenses e
      LEFT JOIN expense_categories ec ON e.category_id = ec.id
      WHERE date(e.expense_date) >= date(?) AND date(e.expense_date) <= date(?)
      ORDER BY date(e.expense_date) DESC, e.id DESC
      LIMIT 15
    ''', [startDate, endDate]);

    final total = catMaps.fold<double>(
        0.0, (sum, r) => sum + (r['total_amount'] as num? ?? 0.0).toDouble());

    return ExpenseAnalyticsSummary(
      totalExpenses: total,
      categoryBreakdown: catMaps
          .map((m) => ExpenseCategoryBreakdownData(
                categoryName: m['category_name'] as String? ?? 'General',
                count: m['tx_count'] as int? ?? 0,
                amount: (m['total_amount'] as num? ?? 0.0).toDouble(),
              ))
          .toList(),
      recentExpenses: recentMaps
          .map((m) => ExpenseEntrySummary(
                categoryName: m['category_name'] as String? ?? 'General',
                amount: (m['amount'] as num? ?? 0.0).toDouble(),
                date: m['expense_date'] as String? ?? '',
                paymentMethod: m['payment_method'] as String? ?? 'Cash',
                description: m['description'] as String? ?? '',
              ))
          .toList(),
    );
  }
}

class ExpenseCategoryBreakdownData {
  final String categoryName;
  final int count;
  final double amount;

  ExpenseCategoryBreakdownData({
    required this.categoryName,
    required this.count,
    required this.amount,
  });
}

class ExpenseEntrySummary {
  final String categoryName;
  final double amount;
  final String date;
  final String paymentMethod;
  final String description;

  ExpenseEntrySummary({
    required this.categoryName,
    required this.amount,
    required this.date,
    required this.paymentMethod,
    required this.description,
  });
}

class ExpenseAnalyticsSummary {
  final double totalExpenses;
  final List<ExpenseCategoryBreakdownData> categoryBreakdown;
  final List<ExpenseEntrySummary> recentExpenses;

  ExpenseAnalyticsSummary({
    required this.totalExpenses,
    required this.categoryBreakdown,
    required this.recentExpenses,
  });
}

class GstSummaryReport {
  final double totalTaxableSales;
  final double totalGstCollected;
  final double totalCgst;
  final double totalSgst;
  final double totalIgst;
  final List<Map<String, dynamic>> rateWise;
  final List<Map<String, dynamic>> hsnWise;

  GstSummaryReport({
    required this.totalTaxableSales,
    required this.totalGstCollected,
    required this.totalCgst,
    required this.totalSgst,
    required this.totalIgst,
    required this.rateWise,
    required this.hsnWise,
  });
}

class DiscountSummaryReport {
  final double totalDiscountsGiven;
  final List<Map<String, dynamic>> productWiseDiscounts;
  final List<Map<String, dynamic>> recentDiscounts;

  DiscountSummaryReport({
    required this.totalDiscountsGiven,
    required this.productWiseDiscounts,
    required this.recentDiscounts,
  });
}
