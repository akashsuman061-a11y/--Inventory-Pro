import 'package:flutter_test/flutter_test.dart';
import 'package:ims/core/database/database_helper.dart';
import 'package:ims/services/report_service.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

void main() {
  setUpAll(() {
    TestWidgetsFlutterBinding.ensureInitialized();
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
  });

  group('Phase 3 Dashboard Analytics & Queries Test Suite', () {
    final reportService = ReportService();

    test('1. Enhanced Dashboard Metrics Query Execution', () async {
      final db = await DatabaseHelper.instance.database;
      expect(db.isOpen, isTrue);

      final metrics = await reportService.getEnhancedDashboardMetrics(
        startDate: '2020-01-01',
        endDate: '2030-12-31',
        prevStartDate: '2010-01-01',
        prevEndDate: '2019-12-31',
      );

      expect(metrics.totalProducts, greaterThanOrEqualTo(0));
      expect(metrics.totalStockValue, greaterThanOrEqualTo(0.0));
      expect(metrics.salesTotal, greaterThanOrEqualTo(0.0));
      expect(metrics.purchasesTotal, greaterThanOrEqualTo(0.0));
      expect(metrics.expensesTotal, greaterThanOrEqualTo(0.0));
      expect(metrics.cashCollection, greaterThanOrEqualTo(0.0));
      expect(metrics.digitalCollection, greaterThanOrEqualTo(0.0));
    });

    test('2. Payment Method Breakdown Query', () async {
      final breakdown = await reportService.getPaymentMethodBreakdown(
        startDate: '2020-01-01',
        endDate: '2030-12-31',
      );
      expect(breakdown, isNotNull);
    });

    test('3. Expiry Alert Metrics Query (Phase 2 Batches)', () async {
      final expiryMetrics = await reportService.getExpiryAlertMetrics();
      expect(expiryMetrics.expiredCount, greaterThanOrEqualTo(0));
      expect(expiryMetrics.expiring7DaysCount, greaterThanOrEqualTo(0));
      expect(expiryMetrics.expiring30DaysCount, greaterThanOrEqualTo(0));
      expect(expiryMetrics.expiring90DaysCount, greaterThanOrEqualTo(0));
    });

    test('4. Top Products & Slow Moving Products Queries', () async {
      final topProds = await reportService.getTopProductsAnalytics(
        startDate: '2020-01-01',
        endDate: '2030-12-31',
        limit: 5,
      );
      expect(topProds, isNotNull);

      final slowProds = await reportService.getSlowMovingProducts(limit: 5);
      expect(slowProds, isNotNull);
    });

    test('5. Recent Activity Stream Query', () async {
      final recent = await reportService.getRecentBusinessActivity(limit: 10);
      expect(recent, isNotNull);
    });
  });
}
