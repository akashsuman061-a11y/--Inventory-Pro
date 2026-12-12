import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import '../services/report_service.dart';

class ReportProvider with ChangeNotifier {
  final ReportService _reportService = ReportService();

  DateFilterType _selectedFilter = DateFilterType.today;
  DateTime _startDate = DateTime.now();
  DateTime _endDate = DateTime.now();

  EnhancedDashboardMetrics? _metrics;
  List<PaymentMethodBreakdownData> _paymentBreakdown = [];
  ExpiryAlertMetrics? _expiryMetrics;
  List<TopProductAnalyticsData> _topProducts = [];
  List<SlowMovingProductData> _slowMovingProducts = [];
  List<RecentActivityItem> _recentActivity = [];
  List<MonthlyChartData> _salesTrend = [];
  List<CategoryStockChartData> _categoryDistribution = [];
  List<StaffPerformanceData> _staffPerformance = [];
  GstSummaryReport? _gstSummary;
  ExpenseAnalyticsSummary? _expenseAnalytics;

  bool _isLoading = false;
  String? _errorMessage;

  DateFilterType get selectedFilter => _selectedFilter;
  DateTime get startDate => _startDate;
  DateTime get endDate => _endDate;

  EnhancedDashboardMetrics? get metrics => _metrics;
  List<PaymentMethodBreakdownData> get paymentBreakdown => _paymentBreakdown;
  ExpiryAlertMetrics? get expiryMetrics => _expiryMetrics;
  List<TopProductAnalyticsData> get topProducts => _topProducts;
  List<SlowMovingProductData> get slowMovingProducts => _slowMovingProducts;
  List<RecentActivityItem> get recentActivity => _recentActivity;
  List<MonthlyChartData> get salesTrend => _salesTrend;
  List<CategoryStockChartData> get categoryDistribution => _categoryDistribution;
  List<StaffPerformanceData> get staffPerformance => _staffPerformance;
  GstSummaryReport? get gstSummary => _gstSummary;
  ExpenseAnalyticsSummary? get expenseAnalytics => _expenseAnalytics;

  bool get isLoading => _isLoading;
  String? get errorMessage => _errorMessage;

  ReportProvider() {
    _computeDateRange();
    loadDashboardData();
  }

  void _computeDateRange() {
    final now = DateTime.now();
    final todayStart = DateTime(now.year, now.month, now.day);
    final todayEnd = DateTime(now.year, now.month, now.day, 23, 59, 59);

    switch (_selectedFilter) {
      case DateFilterType.today:
        _startDate = todayStart;
        _endDate = todayEnd;
        break;
      case DateFilterType.yesterday:
        final yest = now.subtract(const Duration(days: 1));
        _startDate = DateTime(yest.year, yest.month, yest.day);
        _endDate = DateTime(yest.year, yest.month, yest.day, 23, 59, 59);
        break;
      case DateFilterType.thisWeek:
        final int weekday = now.weekday;
        _startDate = todayStart.subtract(Duration(days: weekday - 1));
        _endDate = todayEnd;
        break;
      case DateFilterType.lastWeek:
        final int weekday = now.weekday;
        final lastWeekEnd = todayStart.subtract(Duration(days: weekday));
        final lastWeekStart = lastWeekEnd.subtract(const Duration(days: 6));
        _startDate = lastWeekStart;
        _endDate = DateTime(lastWeekEnd.year, lastWeekEnd.month, lastWeekEnd.day, 23, 59, 59);
        break;
      case DateFilterType.last7Days:
        _startDate = todayStart.subtract(const Duration(days: 6));
        _endDate = todayEnd;
        break;
      case DateFilterType.last30Days:
        _startDate = todayStart.subtract(const Duration(days: 29));
        _endDate = todayEnd;
        break;
      case DateFilterType.thisMonth:
        _startDate = DateTime(now.year, now.month, 1);
        _endDate = todayEnd;
        break;
      case DateFilterType.lastMonth:
        final firstOfThisMonth = DateTime(now.year, now.month, 1);
        final lastOfPrevMonth = firstOfThisMonth.subtract(const Duration(days: 1));
        _startDate = DateTime(lastOfPrevMonth.year, lastOfPrevMonth.month, 1);
        _endDate = DateTime(lastOfPrevMonth.year, lastOfPrevMonth.month, lastOfPrevMonth.day, 23, 59, 59);
        break;
      case DateFilterType.thisYear:
        _startDate = DateTime(now.year, 1, 1);
        _endDate = todayEnd;
        break;
      case DateFilterType.lastYear:
        _startDate = DateTime(now.year - 1, 1, 1);
        _endDate = DateTime(now.year - 1, 12, 31, 23, 59, 59);
        break;
      case DateFilterType.custom:
        break;
    }
  }

  void setDateFilter(DateFilterType filter, {DateTime? customStart, DateTime? customEnd}) {
    _selectedFilter = filter;
    if (filter == DateFilterType.custom && customStart != null && customEnd != null) {
      _startDate = DateTime(customStart.year, customStart.month, customStart.day);
      _endDate = DateTime(customEnd.year, customEnd.month, customEnd.day, 23, 59, 59);
    } else {
      _computeDateRange();
    }
    loadDashboardData();
  }

  Future<void> loadDashboardData() async {
    _isLoading = true;
    notifyListeners();

    try {
      final String startIso = DateFormat('yyyy-MM-dd').format(_startDate);
      final String endIso = DateFormat('yyyy-MM-dd').format(_endDate);

      final Duration periodDuration = _endDate.difference(_startDate);
      final DateTime prevEnd = _startDate.subtract(const Duration(seconds: 1));
      final DateTime prevStart = prevEnd.subtract(periodDuration);

      final String prevStartIso = DateFormat('yyyy-MM-dd').format(prevStart);
      final String prevEndIso = DateFormat('yyyy-MM-dd').format(prevEnd);

      final results = await Future.wait([
        _reportService.getEnhancedDashboardMetrics(
          startDate: startIso,
          endDate: endIso,
          prevStartDate: prevStartIso,
          prevEndDate: prevEndIso,
        ),
        _reportService.getPaymentMethodBreakdown(startDate: startIso, endDate: endIso),
        _reportService.getExpiryAlertMetrics(),
        _reportService.getTopProductsAnalytics(startDate: startIso, endDate: endIso, limit: 10),
        _reportService.getSlowMovingProducts(limit: 8),
        _reportService.getRecentBusinessActivity(limit: 12),
        _reportService.getSalesTrendAnalytics(startDate: startIso, endDate: endIso),
        _reportService.getCategoryStockDistribution(),
        _reportService.getStaffPerformanceSummary(startDate: startIso, endDate: endIso),
        _reportService.getGstSummaryReport(startDate: startIso, endDate: endIso),
        _reportService.getExpenseAnalytics(startDate: startIso, endDate: endIso),
      ]);

      _metrics = results[0] as EnhancedDashboardMetrics;
      _paymentBreakdown = results[1] as List<PaymentMethodBreakdownData>;
      _expiryMetrics = results[2] as ExpiryAlertMetrics;
      _topProducts = results[3] as List<TopProductAnalyticsData>;
      _slowMovingProducts = results[4] as List<SlowMovingProductData>;
      _recentActivity = results[5] as List<RecentActivityItem>;
      _salesTrend = results[6] as List<MonthlyChartData>;
      _categoryDistribution = results[7] as List<CategoryStockChartData>;
      _staffPerformance = results[8] as List<StaffPerformanceData>;
      _gstSummary = results[9] as GstSummaryReport;
      _expenseAnalytics = results[10] as ExpenseAnalyticsSummary;

      _errorMessage = null;
    } catch (e) {
      _errorMessage = e.toString().replaceAll('Exception: ', '');
    } finally {
      _isLoading = false;
      notifyListeners();
    }
  }
}
