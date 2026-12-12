import 'dart:io';
import 'dart:math' as math;

import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';

import '../../components/app_layout.dart';
import '../../core/constants/app_colors.dart';
import '../../core/utils/formatters.dart';
import '../../core/utils/responsive.dart';
import '../../providers/auth_provider.dart';
import '../../providers/report_provider.dart';
import '../../providers/settings_provider.dart';
import '../../providers/product_provider.dart';
import '../../providers/sale_provider.dart';
import '../../providers/purchase_provider.dart';
import '../../providers/expense_provider.dart';
import '../../providers/customer_provider.dart';
import '../../providers/supplier_provider.dart';
import '../../routes/app_routes.dart';
import '../../services/report_service.dart';
import '../../core/database/database_helper.dart';

const List<Color> _palette = [
  Color(0xFF2563EB),
  Color(0xFF10B981),
  Color(0xFF0EA5E9),
  Color(0xFF6366F1),
  Color(0xFFEC4899),
  Color(0xFFF59E0B),
  Color(0xFF14B8A6),
  Color(0xFFEF4444),
];

class AdminDashboardScreen extends StatefulWidget {
  const AdminDashboardScreen({super.key});

  @override
  State<AdminDashboardScreen> createState() => _AdminDashboardScreenState();
}

class _AdminDashboardScreenState extends State<AdminDashboardScreen> {
  // Extra admin-specific data
  int _pendingPOs = 0;
  int _pendingReceiving = 0;
  List<Map<String, dynamic>> _staffActivity = [];
  List<Map<String, dynamic>> _recentPOs = [];
  bool _extraLoading = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      Provider.of<ReportProvider>(context, listen: false).loadDashboardData();
      Future.delayed(const Duration(milliseconds: 200), () {
        _loadExtraAdminData();
      });
    });
  }

  Future<void> _loadExtraAdminData() async {
    if (!mounted) return;
    setState(() => _extraLoading = true);
    try {
      final db = await DatabaseHelper.instance.database;

      // Pending Purchase Orders
      final poRes = await db.rawQuery('''
        SELECT COUNT(*) as cnt FROM purchase_orders
        WHERE status IN ('ordered', 'partially_received')
      ''');
      _pendingPOs = poRes.first['cnt'] as int? ?? 0;

      // Pending Receiving (items not yet fully received)
      final recRes = await db.rawQuery('''
        SELECT COUNT(*) as cnt FROM purchase_order_items poi
        INNER JOIN purchase_orders po ON poi.purchase_order_id = po.id
        WHERE po.status IN ('ordered','partially_received')
          AND poi.ordered_qty > poi.received_qty
      ''');
      _pendingReceiving = recRes.first['cnt'] as int? ?? 0;

      // Staff Activity (last 10)
      final actRes = await db.rawQuery('''
        SELECT sal.staff_name, sal.activity_type, sal.details, sal.created_at
        FROM staff_activity_logs sal
        ORDER BY sal.created_at DESC
        LIMIT 10
      ''');
      _staffActivity = actRes.toList();

      // Recent Purchase Orders
      final poListRes = await db.rawQuery('''
        SELECT po.order_number, po.status, po.total_amount, po.expected_arrival_date,
               s.name as supplier_name
        FROM purchase_orders po
        LEFT JOIN suppliers s ON po.supplier_id = s.id
        ORDER BY po.created_at DESC
        LIMIT 6
      ''');
      _recentPOs = poListRes.toList();
    } catch (_) {}
    if (mounted) setState(() => _extraLoading = false);
  }

  String _greeting() {
    final h = DateTime.now().hour;
    if (h < 12) return 'Good morning';
    if (h < 17) return 'Good afternoon';
    return 'Good evening';
  }

  void _selectCustomDateRange(BuildContext context, ReportProvider report) async {
    final DateTimeRange? picked = await showDateRangePicker(
      context: context,
      firstDate: DateTime(2020),
      lastDate: DateTime(2030),
      initialDateRange:
      DateTimeRange(start: report.startDate, end: report.endDate),
    );
    if (picked != null) {
      report.setDateFilter(DateFilterType.custom,
          customStart: picked.start, customEnd: picked.end);
    }
  }

  @override
  Widget build(BuildContext context) {
    final report = Provider.of<ReportProvider>(context);
    final settings = Provider.of<SettingsProvider>(context);
    final auth = Provider.of<AuthProvider>(context);
    final symbol = settings.currencySymbol;
    final metrics = report.metrics;
    final desktop = Responsive.isDesktop(context);

    final String dateLabel = report.selectedFilter == DateFilterType.today
        ? DateFormat('EEE, MMM dd yyyy').format(report.startDate)
        : '${DateFormat('MMM dd').format(report.startDate)} – ${DateFormat('MMM dd, yyyy').format(report.endDate)}';

    final bool firstLoad = report.isLoading && metrics == null;
    var section = 0;

    return AppLayout(
      currentRoute: AppRoutes.dashboard,
      title: 'Admin Dashboard',
      body: firstLoad
          ? const Center(child: CircularProgressIndicator())
          : RefreshIndicator(
        onRefresh: () async {
          await report.loadDashboardData();
          await _loadExtraAdminData();
        },
        child: SingleChildScrollView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: const EdgeInsets.only(bottom: 28),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (report.isLoading || _extraLoading)
                const Padding(
                  padding: EdgeInsets.only(bottom: 10),
                  child: ClipRRect(
                    borderRadius: BorderRadius.all(Radius.circular(8)),
                    child: LinearProgressIndicator(minHeight: 3),
                  ),
                ),

              // 1. Hero Banner
              _Reveal(
                index: section++,
                child: _buildHeroBanner(
                  context,
                  metrics,
                  symbol,
                  dateLabel,
                  auth.currentUser?.name ?? 'Admin',
                ),
              ),
              const SizedBox(height: 14),

              // 2. Date Filters
              _Reveal(
                index: section++,
                child: _buildFilterBar(context, report),
              ),
              const SizedBox(height: 16),

              // 3. KPI Cards Grid
              _Reveal(
                index: section++,
                child: _buildKpiGrid(context, metrics, symbol),
              ),
              const SizedBox(height: 20),

              // 4. Sales Chart + Payment Breakdown
              _Reveal(
                index: section++,
                child: desktop
                    ? Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(
                        flex: 3,
                        child: _buildSalesTrendChart(
                            report, symbol)),
                    const SizedBox(width: 16),
                    Expanded(
                        flex: 2,
                        child: _buildPaymentBreakdown(
                            report, symbol)),
                  ],
                )
                    : Column(children: [
                  _buildSalesTrendChart(report, symbol),
                  const SizedBox(height: 16),
                  _buildPaymentBreakdown(report, symbol),
                ]),
              ),
              const SizedBox(height: 20),

              // 5. Top Products + Low Stock Alerts + Customer Udhaar Khata
              _Reveal(
                index: section++,
                child: desktop
                    ? Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(
                        child: _buildTopProducts(report, symbol)),
                    const SizedBox(width: 16),
                    Expanded(
                        child:
                        _buildLowStockAlerts(context, metrics)),
                    const SizedBox(width: 16),
                    Expanded(
                        child: _buildCustomerUdhaarCard(
                            context, metrics, symbol)),
                  ],
                )
                    : Column(children: [
                  _buildTopProducts(report, symbol),
                  const SizedBox(height: 16),
                  _buildLowStockAlerts(context, metrics),
                  const SizedBox(height: 16),
                  _buildCustomerUdhaarCard(context, metrics, symbol),
                ]),
              ),
              const SizedBox(height: 20),

              // 6. Recent Transactions + Recent Purchase Orders
              _Reveal(
                index: section++,
                child: desktop
                    ? Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(
                        flex: 3,
                        child: _buildRecentTransactions(
                            report, symbol)),
                    const SizedBox(width: 16),
                    Expanded(
                        flex: 2,
                        child: _buildRecentPurchaseOrders(
                            context, symbol)),
                  ],
                )
                    : Column(children: [
                  _buildRecentTransactions(report, symbol),
                  const SizedBox(height: 16),
                  _buildRecentPurchaseOrders(context, symbol),
                ]),
              ),
              const SizedBox(height: 20),

              // 7. Staff Activity + Quick Actions
              _Reveal(
                index: section++,
                child: desktop
                    ? Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(
                        flex: 3,
                        child: _buildStaffActivity(context)),
                    const SizedBox(width: 16),
                    Expanded(
                        flex: 2,
                        child: _buildQuickActions(context)),
                  ],
                )
                    : Column(children: [
                  _buildStaffActivity(context),
                  const SizedBox(height: 16),
                  _buildQuickActions(context),
                ]),
              ),
            ],
          ),
        ),
      ),
    );
  }

  // ─────────────────── Hero Banner ───────────────────
  Widget _buildHeroBanner(BuildContext context, EnhancedDashboardMetrics? m,
      String symbol, String dateLabel, String userName) {
    final double? growth = m?.salesGrowthPercent;
    final primary = Theme.of(context).colorScheme.primary;
    final accent = Theme.of(context).colorScheme.secondary;

    return ClipRRect(
      borderRadius: BorderRadius.circular(24),
      child: Container(
        decoration: BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [
              primary,
              Color.lerp(primary, const Color(0xFF4F46E5), 0.45)!,
              Color.lerp(primary, accent, 0.55)!,
            ],
          ),
          boxShadow: [
            BoxShadow(
              color: primary.withValues(alpha: 0.28),
              blurRadius: 24,
              offset: const Offset(0, 10),
            ),
          ],
        ),
        child: Stack(
          children: [
            Positioned(
                right: -50, top: -60, child: _glow(190, 0.14, Colors.white)),
            Positioned(
                left: -40, bottom: -70, child: _glow(170, 0.10, Colors.white)),
            Padding(
              padding: const EdgeInsets.all(24),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Wrap(
                    spacing: 10,
                    runSpacing: 8,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      Text(
                        '${_greeting()}, $userName',
                        style: const TextStyle(
                            color: Colors.white,
                            fontSize: 17,
                            fontWeight: FontWeight.w800),
                      ),
                      _datePill(dateLabel),
                      Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 10, vertical: 4),
                        decoration: BoxDecoration(
                          color: Colors.white.withValues(alpha: 0.18),
                          borderRadius: BorderRadius.circular(20),
                          border: Border.all(
                              color: Colors.white.withValues(alpha: 0.35)),
                        ),
                        child: const Text(
                          'PRIMARY ADMIN',
                          style: TextStyle(
                              color: Colors.white,
                              fontSize: 10.5,
                              fontWeight: FontWeight.w800,
                              letterSpacing: 0.7),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 18),
                  Text(
                    'TOTAL SALES REVENUE',
                    style: TextStyle(
                        color: Colors.white.withValues(alpha: 0.85),
                        fontSize: 11.5,
                        letterSpacing: 1.4,
                        fontWeight: FontWeight.w700),
                  ),
                  const SizedBox(height: 4),
                  Wrap(
                    spacing: 12,
                    runSpacing: 6,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      _CountUp(
                        value: m?.salesTotal.toDouble() ?? 0,
                        format: (v) => Formatters.currency(v, symbol: symbol),
                        style: const TextStyle(
                            color: Colors.white,
                            fontSize: 36,
                            fontWeight: FontWeight.w900,
                            letterSpacing: -0.6,
                            height: 1.1),
                      ),
                      if (growth != null) _growthPill(growth),
                    ],
                  ),
                  const SizedBox(height: 20),
                  Container(
                    padding:
                        const EdgeInsets.symmetric(vertical: 12, horizontal: 6),
                    decoration: BoxDecoration(
                      color: Colors.white.withValues(alpha: 0.14),
                      borderRadius: BorderRadius.circular(18),
                      border: Border.all(
                          color: Colors.white.withValues(alpha: 0.22)),
                    ),
                    child: Row(
                      children: [
                        _heroStat(Icons.receipt_long_rounded, 'Bills',
                            '${m?.salesTxCount ?? 0}'),
                        _heroDivider(),
                        _heroStat(
                            Icons.trending_up_rounded,
                            'Net Profit',
                            Formatters.currency(m?.netProfit ?? 0.0,
                                symbol: symbol)),
                        _heroDivider(),
                        _heroStat(
                            Icons.shopping_bag_outlined,
                            'Avg Bill',
                            Formatters.currency(m?.avgBillValue ?? 0.0,
                                symbol: symbol)),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _glow(double size, double alpha, Color color) => Container(
    width: size,
    height: size,
    decoration: BoxDecoration(
        shape: BoxShape.circle, color: color.withValues(alpha: alpha)),
  );

  Widget _datePill(String label) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
    decoration: BoxDecoration(
      color: Colors.white.withValues(alpha: 0.14),
      borderRadius: BorderRadius.circular(20),
    ),
    child: Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        const Icon(Icons.calendar_today_rounded,
            size: 12, color: Colors.white),
        const SizedBox(width: 6),
        Text(label,
            style: const TextStyle(
                color: Colors.white,
                fontSize: 12,
                fontWeight: FontWeight.w600)),
      ],
    ),
  );

  Widget _heroDivider() => Container(
      width: 1, height: 34, color: Colors.white.withValues(alpha: 0.18));

  Widget _heroStat(IconData icon, String label, String value) {
    return Expanded(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 8),
        child: Column(
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Icon(icon, size: 13, color: Colors.white),
                const SizedBox(width: 4),
                Flexible(
                  child: Text(label,
                      style:
                          const TextStyle(color: Colors.white70, fontSize: 11.5),
                      overflow: TextOverflow.ellipsis),
                ),
              ],
            ),
            const SizedBox(height: 4),
            FittedBox(
              fit: BoxFit.scaleDown,
              child: Text(value,
                  style: const TextStyle(
                      color: Colors.white,
                      fontSize: 15,
                      fontWeight: FontWeight.w700)),
            ),
          ],
        ),
      ),
    );
  }

  Widget _growthPill(double growth) {
    final up = growth >= 0;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(
        color: (up ? const Color(0xFF22C55E) : const Color(0xFFEF4444))
            .withValues(alpha: 0.28),
        borderRadius: BorderRadius.circular(20),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(up ? Icons.arrow_upward_rounded : Icons.arrow_downward_rounded,
              size: 14, color: Colors.white),
          const SizedBox(width: 3),
          Text('${up ? "+" : ""}${growth.toStringAsFixed(1)}%',
              style: const TextStyle(
                  color: Colors.white,
                  fontSize: 12.5,
                  fontWeight: FontWeight.w800)),
          const SizedBox(width: 4),
          Text('vs prev.',
              style: TextStyle(
                  color: Colors.white.withValues(alpha: 0.85), fontSize: 11)),
        ],
      ),
    );
  }

  // ─────────────────── Date Filters ───────────────────
  Widget _buildFilterBar(BuildContext context, ReportProvider report) {
    final custom = report.selectedFilter == DateFilterType.custom;
    final primary = Theme.of(context).colorScheme.primary;
    final dark = _isDark(context);
    return SizedBox(
      height: 42,
      child: ListView(
        scrollDirection: Axis.horizontal,
        children: [
          _filterChip(context, report, DateFilterType.today, 'Today'),
          _filterChip(context, report, DateFilterType.yesterday, 'Yesterday'),
          _filterChip(context, report, DateFilterType.last7Days, '7 Days'),
          _filterChip(context, report, DateFilterType.last30Days, '30 Days'),
          _filterChip(context, report, DateFilterType.thisMonth, 'This Month'),
          _filterChip(context, report, DateFilterType.lastMonth, 'Last Month'),
          Padding(
            padding: const EdgeInsets.only(right: 8),
            child: ChoiceChip(
              avatar: Icon(Icons.date_range_rounded,
                  size: 16,
                  color: custom
                      ? Colors.white
                      : (dark ? Colors.white70 : primary)),
              label: const Text('Custom'),
              selected: custom,
              showCheckmark: false,
              selectedColor: primary,
              backgroundColor:
                  dark ? AppColors.surfaceDark : Colors.white,
              side: BorderSide(
                color: custom
                    ? primary
                    : (dark ? Colors.white12 : AppColors.border),
              ),
              shape: const StadiumBorder(),
              labelStyle: TextStyle(
                color: custom
                    ? Colors.white
                    : (dark ? Colors.white70 : AppColors.textPrimary),
                fontWeight: custom ? FontWeight.bold : FontWeight.w600,
                fontSize: 12.5,
              ),
              onSelected: (_) => _selectCustomDateRange(context, report),
            ),
          ),
        ],
      ),
    );
  }

  Widget _filterChip(BuildContext context, ReportProvider report,
      DateFilterType filter, String label) {
    final bool isSelected = report.selectedFilter == filter;
    final dark = _isDark(context);
    final primary = Theme.of(context).colorScheme.primary;
    return Padding(
      padding: const EdgeInsets.only(right: 8),
      child: ChoiceChip(
        label: Text(label),
        selected: isSelected,
        showCheckmark: false,
        selectedColor: primary,
        backgroundColor: dark ? AppColors.surfaceDark : Colors.white,
        side: BorderSide(
          color: isSelected
              ? primary
              : (dark ? Colors.white12 : AppColors.border),
        ),
        shape: const StadiumBorder(),
        labelStyle: TextStyle(
          color: isSelected
              ? Colors.white
              : (dark ? Colors.white70 : AppColors.textPrimary),
          fontWeight: isSelected ? FontWeight.bold : FontWeight.w600,
          fontSize: 12.5,
        ),
        onSelected: (selected) {
          if (selected) report.setDateFilter(filter);
        },
      ),
    );
  }

  // ─────────────────── KPI Cards Grid ───────────────────
  void _handleKpiClick(BuildContext context, String title,
      EnhancedDashboardMetrics m, String symbol) {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(24))),
      builder: (ctx) =>
          _KpiDrillDownSheet(title: title, metrics: m, symbol: symbol),
    );
  }

  Widget _buildKpiGrid(
      BuildContext context, EnhancedDashboardMetrics? m, String symbol) {
    if (m == null) return const SizedBox.shrink();

    final cards = <_AdminKpi>[
      _AdminKpi(
        'Total Products',
        m.totalProducts.toDouble(),
        '${m.inStockCount} In Stock | ${m.outOfStockCount} Out',
        Icons.inventory_2_rounded,
        AppColors.primaryLight,
        isCount: true,
      ),
      _AdminKpi(
        'Total Stock Value',
        m.totalStockValue,
        'All inventory valuation',
        Icons.warehouse_rounded,
        AppColors.accent,
      ),
      _AdminKpi(
        "Today's Sales",
        m.salesTotal,
        '${m.salesTxCount} Transactions today',
        Icons.point_of_sale_rounded,
        AppColors.success,
      ),
      _AdminKpi(
        "Today's Expenses",
        m.expensesTotal,
        'Operating costs for period',
        Icons.account_balance_wallet_rounded,
        Colors.deepOrange,
      ),
      _AdminKpi(
        'Low Stock Products',
        m.lowStockCount.toDouble(),
        'Need restocking soon',
        Icons.warning_amber_rounded,
        AppColors.warning,
        isCount: true,
      ),
      _AdminKpi(
        'Total Transactions',
        m.salesTxCount.toDouble(),
        'Sales bills in period',
        Icons.receipt_long_rounded,
        AppColors.info,
        isCount: true,
      ),
      _AdminKpi(
        'Pending Purchase Orders',
        _pendingPOs.toDouble(),
        'Orders awaiting delivery',
        Icons.pending_actions_rounded,
        const Color(0xFF8B5CF6),
        isCount: true,
      ),
      _AdminKpi(
        'Pending Receiving',
        _pendingReceiving.toDouble(),
        'Items awaiting confirmation',
        Icons.local_shipping_rounded,
        Colors.teal,
        isCount: true,
      ),
      _AdminKpi(
        'Total Suppliers',
        0,
        'Active supplier accounts',
        Icons.people_alt_rounded,
        const Color(0xFFEC4899),
        isCount: true,
        isSupplierCount: true,
      ),
      _AdminKpi(
        'Supplier Pending Amount',
        m.supplierOutstanding,
        'Total payable due to vendors',
        Icons.account_balance_wallet_rounded,
        AppColors.danger,
      ),
      _AdminKpi(
        'Customer Credit Dues',
        m.customerOutstanding,
        'Total receivable from customers',
        Icons.person_pin_rounded,
        AppColors.warning,
      ),
    ];

    return LayoutBuilder(builder: (context, c) {
      final w = c.maxWidth;
      final cols = w >= 1100 ? 4 : (w >= 700 ? 3 : 2);
      return Consumer<SupplierProvider>(
        builder: (context, supplierProvider, _) {
          final totalSuppliers =
              supplierProvider.suppliers.where((s) => !s.isDeleted).length;
          return GridView.builder(
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
              crossAxisCount: cols,
              crossAxisSpacing: 12,
              mainAxisSpacing: 12,
              mainAxisExtent: 128,
            ),
            itemCount: cards.length,
            itemBuilder: (context, i) {
              final kpi = cards[i];
              final value = kpi.isSupplierCount
                  ? totalSuppliers.toDouble()
                  : kpi.value;
              return InkWell(
                onTap: () => _handleKpiClick(context, kpi.title, m, symbol),
                borderRadius: BorderRadius.circular(20),
                child: _kpiCard(context, kpi, value, symbol),
              );
            },
          );
        },
      );
    });
  }

  Widget _kpiCard(
      BuildContext context, _AdminKpi k, double value, String symbol) {
    final muted = _muted(context);
    return _card(
      context,
      padding: const EdgeInsets.all(14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.all(7),
                decoration: BoxDecoration(
                  color: k.color.withValues(alpha: 0.14),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Icon(k.icon, color: k.color, size: 18),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  k.title,
                  style: TextStyle(
                      color: muted, fontSize: 11.5, fontWeight: FontWeight.w600),
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: _CountUp(
              value: value,
              format: (v) => k.isCount
                  ? '${v.toInt()}'
                  : Formatters.currency(v, symbol: symbol),
              style: TextStyle(
                  fontSize: 22, fontWeight: FontWeight.w800, color: k.color),
            ),
          ),
          const SizedBox(height: 3),
          Text(
            k.sub,
            style: TextStyle(color: muted, fontSize: 11),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
        ],
      ),
    );
  }

  // ─────────────────── Sales Trend Chart ───────────────────
  Widget _buildSalesTrendChart(ReportProvider report, String symbol) {
    return Builder(builder: (context) {
      final trend = report.salesTrend;
      final muted = _muted(context);
      final grid = _gridColor(context);
      final lineColor =
      _isDark(context) ? AppColors.primaryLight : AppColors.primary;

      final spots = <FlSpot>[
        for (var i = 0; i < trend.length; i++)
          FlSpot(i.toDouble(), trend[i].amount.toDouble()),
      ];
      final maxV = spots.fold<double>(0, (a, s) => math.max(a, s.y));
      final chartMax = maxV <= 0 ? 1.0 : maxV * 1.2;
      final total = spots.fold<double>(0, (a, s) => a + s.y);
      final avg = spots.isEmpty ? 0.0 : total / spots.length;
      final step = math.max(1, (spots.length / 6).ceil()).toDouble();

      return _card(
        context,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _sectionTitle(
                context, Icons.show_chart_rounded, 'Sales Revenue Trend',
                color: lineColor),
            const SizedBox(height: 12),
            if (spots.isNotEmpty)
              Wrap(spacing: 8, runSpacing: 8, children: [
                _pillWidget(
                    'Avg/day ${Formatters.currency(avg, symbol: symbol)}',
                    AppColors.info),
              ]),
            const SizedBox(height: 16),
            SizedBox(
              height: 240,
              child: spots.isEmpty
                  ? _emptyState(Icons.insights_outlined,
                  'No sales records in selected date range.', muted)
                  : LineChart(
                LineChartData(
                  minX: 0,
                  maxX: spots.length > 1
                      ? (spots.length - 1).toDouble()
                      : 1,
                  minY: 0,
                  maxY: chartMax,
                  gridData: FlGridData(
                    show: true,
                    drawVerticalLine: false,
                    horizontalInterval: chartMax / 4,
                    getDrawingHorizontalLine: (_) => FlLine(
                        color: grid, strokeWidth: 1, dashArray: [5, 5]),
                  ),
                  borderData: FlBorderData(show: false),
                  titlesData: FlTitlesData(
                    topTitles: const AxisTitles(
                        sideTitles: SideTitles(showTitles: false)),
                    rightTitles: const AxisTitles(
                        sideTitles: SideTitles(showTitles: false)),
                    leftTitles: AxisTitles(
                      sideTitles: SideTitles(
                        showTitles: true,
                        reservedSize: 46,
                        interval: chartMax / 4,
                        getTitlesWidget: (v, _) => Padding(
                          padding: const EdgeInsets.only(right: 6),
                          child: Text(_compact(v),
                              style: TextStyle(fontSize: 10, color: muted),
                              textAlign: TextAlign.right),
                        ),
                      ),
                    ),
                    bottomTitles: AxisTitles(
                      sideTitles: SideTitles(
                        showTitles: true,
                        reservedSize: 32,
                        interval: step,
                        getTitlesWidget: (v, meta) {
                          final i = v.toInt();
                          if (i < 0 || i >= trend.length) {
                            return const SizedBox.shrink();
                          }
                          final lbl = trend[i].label;
                          String displayLbl = lbl;
                          if (lbl.length >= 10 && lbl.contains('-')) {
                            displayLbl = lbl.substring(5); // e.g. 05-12
                          }
                          return Padding(
                            padding: const EdgeInsets.only(top: 8),
                            child: Text(
                              displayLbl,
                              style: TextStyle(fontSize: 9.5, color: muted),
                            ),
                          );
                        },
                      ),
                    ),
                  ),
                  lineTouchData: LineTouchData(
                    handleBuiltInTouches: true,
                    touchTooltipData: LineTouchTooltipData(
                      getTooltipColor: (_) => AppColors.secondary,
                      getTooltipItems: (touched) => touched.map((t) {
                        final i = t.x
                            .toInt()
                            .clamp(0, trend.length - 1)
                            .toInt();
                        return LineTooltipItem(
                          '${trend[i].label}\n',
                          const TextStyle(
                              color: Colors.white70, fontSize: 11),
                          children: [
                            TextSpan(
                              text: Formatters.currency(t.y,
                                  symbol: symbol),
                              style: const TextStyle(
                                  color: AppColors.accentLight,
                                  fontWeight: FontWeight.bold,
                                  fontSize: 13),
                            ),
                          ],
                        );
                      }).toList(),
                    ),
                  ),
                  lineBarsData: [
                    LineChartBarData(
                      spots: spots,
                      isCurved: true,
                      curveSmoothness: 0.28,
                      preventCurveOverShooting: true,
                      barWidth: 3.5,
                      isStrokeCapRound: true,
                      gradient: LinearGradient(colors: [
                        lineColor,
                        AppColors.accent,
                      ]),
                      dotData: FlDotData(
                        show: spots.length <= 16,
                        getDotPainter: (s, p, b, i) => FlDotCirclePainter(
                          radius: 3.5,
                          color: Colors.white,
                          strokeWidth: 2.5,
                          strokeColor: lineColor,
                        ),
                      ),
                      belowBarData: BarAreaData(
                        show: true,
                        gradient: LinearGradient(
                          begin: Alignment.topCenter,
                          end: Alignment.bottomCenter,
                          colors: [
                            lineColor.withValues(alpha: 0.28),
                            lineColor.withValues(alpha: 0.0),
                          ],
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      );
    });
  }

  // ─────────────────── Payment Breakdown ───────────────────
  Widget _buildPaymentBreakdown(ReportProvider report, String symbol) {
    return Builder(builder: (context) {
      final list = report.paymentBreakdown;
      final muted = _muted(context);
      final total = list.fold<double>(0, (a, p) => a + p.amount.toDouble());

      return _card(
        context,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _sectionTitle(
                context, Icons.pie_chart_rounded, 'Payment Breakdown',
                color: const Color(0xFF8B5CF6)),
            const SizedBox(height: 14),
            if (list.isEmpty || total <= 0)
              SizedBox(
                  height: 160,
                  child: _emptyState(Icons.credit_card_off_outlined,
                      'No payment breakdown available.', muted))
            else ...[
              SizedBox(
                height: 170,
                child: Stack(
                  alignment: Alignment.center,
                  children: [
                    PieChart(PieChartData(
                      sectionsSpace: 3,
                      centerSpaceRadius: 50,
                      startDegreeOffset: -90,
                      sections: [
                        for (var i = 0; i < list.length; i++)
                          PieChartSectionData(
                            value: math.max(list[i].amount.toDouble(), 0.0001),
                            color: _palette[i % _palette.length],
                            radius: 22,
                            showTitle: false,
                          ),
                      ],
                    )),
                    Column(mainAxisSize: MainAxisSize.min, children: [
                      Text('Total',
                          style: TextStyle(fontSize: 11, color: muted)),
                      const SizedBox(height: 2),
                      Text('$symbol${_compact(total)}',
                          style: const TextStyle(
                              fontSize: 16, fontWeight: FontWeight.w800)),
                    ]),
                  ],
                ),
              ),
              const SizedBox(height: 10),
              for (var i = 0; i < list.length; i++)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 5),
                  child: Row(children: [
                    Container(
                      width: 10,
                      height: 10,
                      decoration: BoxDecoration(
                          color: _palette[i % _palette.length],
                          shape: BoxShape.circle),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text(list[i].method,
                          style: const TextStyle(
                              fontWeight: FontWeight.w700, fontSize: 13)),
                    ),
                    Text(Formatters.currency(list[i].amount, symbol: symbol),
                        style: const TextStyle(
                            fontWeight: FontWeight.w700, fontSize: 13)),
                  ]),
                ),
            ],
          ],
        ),
      );
    });
  }

  // ─────────────────── Top Products ───────────────────
  Widget _buildTopProducts(ReportProvider report, String symbol) {
    return Builder(builder: (context) {
      final list = report.topProducts;
      final muted = _muted(context);
      final revColor = Theme.of(context).colorScheme.primary;
      final maxRev = list.fold<double>(
          0, (a, p) => math.max(a, p.totalRevenue.toDouble()));
      const medals = [Color(0xFFF59E0B), Color(0xFF94A3B8), Color(0xFFB45309)];

      return _card(
        context,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _sectionTitle(
                context, Icons.emoji_events_rounded, 'Top Performing Products',
                color: revColor,
                trailing: TextButton(
                    onPressed: () =>
                        Navigator.pushNamed(context, AppRoutes.reports),
                    child: const Text('All Reports'))),
            const SizedBox(height: 8),
            if (list.isEmpty)
              SizedBox(
                  height: 100,
                  child: _emptyState(Icons.inventory_2_outlined,
                      'No sales recorded in this period.', muted))
            else
              for (var i = 0; i < list.length; i++)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 7),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Container(
                        width: 28,
                        height: 28,
                        alignment: Alignment.center,
                        decoration: BoxDecoration(
                          color: (i < 3 ? medals[i] : muted)
                              .withValues(alpha: 0.16),
                          shape: BoxShape.circle,
                        ),
                        child: Text('${i + 1}',
                            style: TextStyle(
                                fontWeight: FontWeight.w800,
                                fontSize: 12,
                                color: i < 3 ? medals[i] : muted)),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(children: [
                              Expanded(
                                child: Text(list[i].productName,
                                    style: const TextStyle(
                                        fontWeight: FontWeight.w700,
                                        fontSize: 13.5),
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis),
                              ),
                              const SizedBox(width: 6),
                              Text(
                                Formatters.currency(list[i].totalRevenue,
                                    symbol: symbol),
                                style: TextStyle(
                                    fontWeight: FontWeight.w800,
                                    fontSize: 13.5,
                                    color: revColor),
                              ),
                            ]),
                            const SizedBox(height: 2),
                            Text(
                              'SKU ${list[i].sku} • ${Formatters.number(list[i].totalQuantity)} Pcs',
                              style: TextStyle(fontSize: 11, color: muted),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                            const SizedBox(height: 6),
                            _bar(
                                maxRev <= 0
                                    ? 0
                                    : list[i].totalRevenue.toDouble() / maxRev,
                                revColor),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
          ],
        ),
      );
    });
  }

  // ─────────────────── Low Stock Alerts ───────────────────
  Widget _buildLowStockAlerts(
      BuildContext context, EnhancedDashboardMetrics? m) {
    return Consumer<ProductProvider>(
      builder: (context, prov, _) {
        final muted = _muted(context);
        final lowItems = prov.products.where((p) => p.isLowStock).toList();

        return _card(
          context,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _sectionTitle(
                  context, Icons.warning_amber_rounded, 'Low Stock Alerts',
                  color: AppColors.warning,
                  trailing: lowItems.isNotEmpty
                      ? _pillWidget('${lowItems.length} Items', AppColors.warning)
                      : null),
              const SizedBox(height: 8),
              if (lowItems.isEmpty)
                SizedBox(
                    height: 100,
                    child: _emptyState(Icons.check_circle_outline,
                        'All products well-stocked!', AppColors.success))
              else
                for (final p in lowItems.take(8))
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 6),
                    child: Row(children: [
                      Container(
                        padding: const EdgeInsets.all(8),
                        decoration: BoxDecoration(
                          color: AppColors.warning.withValues(alpha: 0.14),
                          borderRadius: BorderRadius.circular(10),
                        ),
                        child: const Icon(Icons.inventory_2_rounded,
                            color: AppColors.warning, size: 16),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(p.name,
                                style: const TextStyle(
                                    fontWeight: FontWeight.w700, fontSize: 13.5),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis),
                            Text(
                              'Stock: ${p.currentStock} ${p.unit} | Min: ${p.minStock} ${p.unit}',
                              style: TextStyle(fontSize: 11, color: muted),
                            ),
                          ],
                        ),
                      ),
                      _pillWidget(
                          '${p.currentStock.toStringAsFixed(0)} left',
                          p.currentStock <= 0
                              ? AppColors.danger
                              : AppColors.warning),
                    ]),
                  ),
            ],
          ),
        );
      },
    );
  }

  // ─────────────────── Customer Udhaar Khata Summary ───────────────────
  Widget _buildCustomerUdhaarCard(
      BuildContext context, EnhancedDashboardMetrics? m, String symbol) {
    return Consumer<CustomerProvider>(
      builder: (context, customerProvider, _) {
        final udhaarCustomers = customerProvider.customers
            .where((c) => !c.isDeleted && c.balance > 0)
            .toList()
          ..sort((a, b) => b.balance.compareTo(a.balance));

        final totalUdhaar =
        udhaarCustomers.fold(0.0, (sum, c) => sum + c.balance);

        return _card(
          context,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _sectionTitle(
                context,
                Icons.person_search_rounded,
                'Customer Credit / Udhaar',
                color: AppColors.warning,
                trailing: Text(
                  Formatters.currency(totalUdhaar, symbol: symbol),
                  style: const TextStyle(
                      fontWeight: FontWeight.bold,
                      fontSize: 13.5,
                      color: AppColors.danger),
                ),
              ),
              const SizedBox(height: 12),
              udhaarCustomers.isEmpty
                  ? SizedBox(
                height: 100,
                child: _emptyState(Icons.check_circle_outline,
                    'No active customer credit dues!', AppColors.success),
              )
                  : Column(
                children: udhaarCustomers.take(5).map((c) {
                  return Padding(
                    padding: const EdgeInsets.symmetric(vertical: 6.0),
                    child: Row(
                      children: [
                        CircleAvatar(
                          radius: 16,
                          backgroundColor:
                          AppColors.warning.withValues(alpha: 0.16),
                          child: Text(
                              c.name.isNotEmpty
                                  ? c.name[0].toUpperCase()
                                  : 'C',
                              style: const TextStyle(
                                  fontSize: 12,
                                  fontWeight: FontWeight.bold,
                                  color: AppColors.warning)),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(c.name,
                                  style: const TextStyle(
                                      fontWeight: FontWeight.bold,
                                      fontSize: 13)),
                              Text(c.phone ?? 'No phone',
                                  style: TextStyle(
                                      fontSize: 11, color: _muted(context))),
                            ],
                          ),
                        ),
                        Text(
                          Formatters.currency(c.balance, symbol: symbol),
                          style: const TextStyle(
                              fontWeight: FontWeight.bold,
                              color: AppColors.danger,
                              fontSize: 13),
                        ),
                      ],
                    ),
                  );
                }).toList(),
              ),
              if (udhaarCustomers.isNotEmpty) ...[
                const SizedBox(height: 8),
                SizedBox(
                  width: double.infinity,
                  height: 38,
                  child: OutlinedButton.icon(
                    style: OutlinedButton.styleFrom(
                      foregroundColor: Theme.of(context).colorScheme.primary,
                      side: BorderSide(
                          color: Theme.of(context)
                              .colorScheme
                              .primary
                              .withValues(alpha: 0.35)),
                      shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12)),
                    ),
                    icon: const Icon(Icons.people_outline, size: 16),
                    label: const Text('View All Customers Khata',
                        style: TextStyle(
                            fontSize: 12, fontWeight: FontWeight.bold)),
                    onPressed: () =>
                        Navigator.pushNamed(context, AppRoutes.customers),
                  ),
                ),
              ],
            ],
          ),
        );
      },
    );
  }

  // ─────────────────── Recent Transactions ───────────────────
  Widget _buildRecentTransactions(ReportProvider report, String symbol) {
    return Builder(builder: (context) {
      final list = report.recentActivity;
      final muted = _muted(context);

      return _card(
        context,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _sectionTitle(
                context, Icons.bolt_rounded, 'Recent Business Activity',
                color: AppColors.info,
                trailing: TextButton(
                    onPressed: () =>
                        Navigator.pushNamed(context, AppRoutes.sales),
                    child: const Text('View Sales'))),
            const SizedBox(height: 8),
            if (list.isEmpty)
              SizedBox(
                  height: 100,
                  child: _emptyState(
                      Icons.history_toggle_off, 'No recent activity.', muted))
            else
              for (final act in list)
                Builder(builder: (context) {
                  Color color = AppColors.primaryLight;
                  IconData icon = Icons.article_rounded;
                  if (act.type == 'Sale') {
                    color = AppColors.success;
                    icon = Icons.point_of_sale_rounded;
                  } else if (act.type == 'Purchase') {
                    color = const Color(0xFF8B5CF6);
                    icon = Icons.shopping_bag_rounded;
                  } else if (act.type == 'Expense') {
                    color = AppColors.danger;
                    icon = Icons.account_balance_wallet_rounded;
                  } else if (act.type.contains('Payment')) {
                    color = AppColors.info;
                    icon = Icons.payments_rounded;
                  }

                  return Padding(
                    padding: const EdgeInsets.symmetric(vertical: 6),
                    child: Row(children: [
                      Container(
                        padding: const EdgeInsets.all(8),
                        decoration: BoxDecoration(
                            color: color.withValues(alpha: 0.14),
                            shape: BoxShape.circle),
                        child: Icon(icon, color: color, size: 15),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text('${act.type}: ${act.reference}',
                                style: const TextStyle(
                                    fontWeight: FontWeight.w700, fontSize: 13),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis),
                            Text(act.date,
                                style: TextStyle(fontSize: 11, color: muted)),
                          ],
                        ),
                      ),
                      const SizedBox(width: 6),
                      Text(Formatters.currency(act.amount, symbol: symbol),
                          style: TextStyle(
                              fontWeight: FontWeight.w800,
                              fontSize: 13,
                              color: color)),
                    ]),
                  );
                }),
          ],
        ),
      );
    });
  }

  // ─────────────────── Recent Purchase Orders ───────────────────
  Widget _buildRecentPurchaseOrders(BuildContext context, String symbol) {
    final muted = _muted(context);

    Color statusColor(String status) {
      switch (status.toLowerCase()) {
        case 'received':
          return AppColors.success;
        case 'partially_received':
          return AppColors.warning;
        case 'cancelled':
          return AppColors.danger;
        default:
          return AppColors.info;
      }
    }

    return _card(
      context,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _sectionTitle(
              context, Icons.pending_actions_rounded, 'Recent Purchase Orders',
              color: const Color(0xFF8B5CF6),
              trailing: TextButton(
                  onPressed: () =>
                      Navigator.pushNamed(context, AppRoutes.purchases),
                  child: const Text('View All'))),
          const SizedBox(height: 8),
          if (_recentPOs.isEmpty)
            SizedBox(
                height: 100,
                child: _emptyState(Icons.shopping_bag_outlined,
                    'No purchase orders yet.', muted))
          else
            for (final po in _recentPOs)
              Builder(builder: (context) {
                final status = po['status'] as String? ?? 'ordered';
                final sc = statusColor(status);
                return Padding(
                  padding: const EdgeInsets.symmetric(vertical: 6),
                  child: Row(children: [
                    Container(
                      padding: const EdgeInsets.all(8),
                      decoration: BoxDecoration(
                          color: sc.withValues(alpha: 0.14),
                          borderRadius: BorderRadius.circular(10)),
                      child: Icon(Icons.shopping_bag_rounded,
                          color: sc, size: 15),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(po['order_number'] as String? ?? 'PO',
                              style: const TextStyle(
                                  fontWeight: FontWeight.w700, fontSize: 13),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis),
                          Text('Supplier: ${po['supplier_name'] ?? "N/A"}',
                              style: TextStyle(fontSize: 11, color: muted),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis),
                        ],
                      ),
                    ),
                    const SizedBox(width: 6),
                    _pillWidget(
                        status.replaceAll('_', ' ').toUpperCase(), sc),
                  ]),
                );
              }),
        ],
      ),
    );
  }

  // ─────────────────── Staff Activity ───────────────────
  Widget _buildStaffActivity(BuildContext context) {
    final muted = _muted(context);
    final badgeColor = Theme.of(context).colorScheme.primary;

    return _card(
      context,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _sectionTitle(
              context, Icons.people_rounded, 'Staff Activity Summary',
              color: AppColors.info),
          const SizedBox(height: 8),
          if (_staffActivity.isEmpty)
            SizedBox(
                height: 80,
                child: _emptyState(Icons.people_outline,
                    'No staff activity logged yet.', muted))
          else
            for (final act in _staffActivity)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 6),
                child: Row(children: [
                  CircleAvatar(
                    radius: 16,
                    backgroundColor: badgeColor.withValues(alpha: 0.14),
                    child: Text(
                      (act['staff_name'] as String? ?? 'S')
                          .substring(0, 1)
                          .toUpperCase(),
                      style: TextStyle(
                          color: badgeColor,
                          fontWeight: FontWeight.bold,
                          fontSize: 12),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          '${act['staff_name'] ?? "Staff"} — ${(act['activity_type'] as String? ?? '').replaceAll('_', ' ')}',
                          style: const TextStyle(
                              fontWeight: FontWeight.w700, fontSize: 13),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                        if (act['details'] != null)
                          Text(act['details'] as String,
                              style: TextStyle(fontSize: 11, color: muted),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis),
                      ],
                    ),
                  ),
                  Text(
                    (act['created_at'] as String? ?? '').length >= 10
                        ? (act['created_at'] as String).substring(0, 10)
                        : '',
                    style: TextStyle(
                        fontSize: 11,
                        color: badgeColor,
                        fontWeight: FontWeight.w600),
                  ),
                ]),
              ),
        ],
      ),
    );
  }

  // ─────────────────── Quick Actions ───────────────────
  Widget _buildQuickActions(BuildContext context) {
    final primary = Theme.of(context).colorScheme.primary;
    final actions = [
      _QuickAction('New Sale', Icons.point_of_sale_rounded, AppColors.success,
          AppRoutes.sales),
      _QuickAction('Add Product', Icons.add_box_rounded,
          primary, AppRoutes.products),
      _QuickAction('New Purchase', Icons.shopping_bag_rounded,
          const Color(0xFF8B5CF6), AppRoutes.purchases),
      _QuickAction('Add Expense', Icons.account_balance_wallet_rounded,
          Colors.deepOrange, AppRoutes.expenses),
      _QuickAction('View Reports', Icons.bar_chart_rounded, AppColors.info,
          AppRoutes.reports),
      _QuickAction('Staff Mgmt', Icons.manage_accounts_rounded, Colors.teal,
          AppRoutes.adminStaff),
    ];

    return _card(
      context,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _sectionTitle(context, Icons.flash_on_rounded, 'Quick Actions',
              color: primary),
          const SizedBox(height: 14),
          Wrap(
            spacing: 10,
            runSpacing: 10,
            children: [
              for (final a in actions)
                InkWell(
                  onTap: () => Navigator.pushNamed(context, a.route),
                  borderRadius: BorderRadius.circular(14),
                  child: Container(
                    width: 100,
                    padding: const EdgeInsets.symmetric(
                        vertical: 14, horizontal: 8),
                    decoration: BoxDecoration(
                      color: a.color.withValues(alpha: 0.11),
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(
                          color: a.color.withValues(alpha: 0.30), width: 1),
                    ),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(a.icon, color: a.color, size: 28),
                        const SizedBox(height: 8),
                        Text(a.label,
                            textAlign: TextAlign.center,
                            style: TextStyle(
                                fontWeight: FontWeight.w700,
                                fontSize: 11.5,
                                color: a.color),
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis),
                      ],
                    ),
                  ),
                ),
            ],
          ),
        ],
      ),
    );
  }

  // ─────────────────── Helpers ───────────────────
  bool _isDark(BuildContext c) => Theme.of(c).brightness == Brightness.dark;
  Color _muted(BuildContext c) => _isDark(c) ? Colors.white60 : Colors.black54;
  Color _gridColor(BuildContext c) =>
      _isDark(c) ? Colors.white12 : Colors.black12;

  Widget _card(BuildContext context,
      {required Widget child, EdgeInsets padding = const EdgeInsets.all(20)}) {
    final dark = _isDark(context);
    final primary = Theme.of(context).colorScheme.primary;
    return Container(
      width: double.infinity,
      padding: padding,
      decoration: BoxDecoration(
        color: Theme.of(context).cardColor,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(
            color: dark
                ? Colors.white.withValues(alpha: 0.08)
                : AppColors.border),
        boxShadow: dark
            ? null
            : [
                BoxShadow(
                  color: primary.withValues(alpha: 0.04),
                  blurRadius: 18,
                  offset: const Offset(0, 6),
                ),
              ],
      ),
      child: child,
    );
  }

  Widget _sectionTitle(BuildContext context, IconData icon, String title,
      {required Color color, Widget? trailing}) {
    return Row(children: [
      Container(
        padding: const EdgeInsets.all(7),
        decoration: BoxDecoration(
            color: color.withValues(alpha: 0.14),
            borderRadius: BorderRadius.circular(10)),
        child: Icon(icon, color: color, size: 18),
      ),
      const SizedBox(width: 10),
      Expanded(
          child: Text(title,
              style:
              const TextStyle(fontSize: 16, fontWeight: FontWeight.w800))),
      if (trailing != null) trailing,
    ]);
  }

  Widget _pillWidget(String text, Color color) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
    decoration: BoxDecoration(
        color: color.withValues(alpha: 0.14),
        borderRadius: BorderRadius.circular(20)),
    child: Text(text,
        style: TextStyle(
            color: color, fontSize: 11.5, fontWeight: FontWeight.w700)),
  );

  Widget _bar(double fraction, Color color) => ClipRRect(
    borderRadius: BorderRadius.circular(6),
    child: TweenAnimationBuilder<double>(
      tween: Tween(begin: 0, end: fraction.clamp(0.0, 1.0)),
      duration: const Duration(milliseconds: 700),
      curve: Curves.easeOutCubic,
      builder: (_, v, __) => LinearProgressIndicator(
        value: v,
        minHeight: 6,
        color: color,
        backgroundColor: color.withValues(alpha: 0.14),
      ),
    ),
  );

  Widget _emptyState(IconData icon, String text, Color color) => Center(
    child: Column(mainAxisSize: MainAxisSize.min, children: [
      Icon(icon, size: 32, color: color.withValues(alpha: 0.7)),
      const SizedBox(height: 8),
      Text(text,
          textAlign: TextAlign.center, style: TextStyle(color: color)),
    ]),
  );

  String _compact(double v) {
    String t(double x, String suffix) =>
        '${x.toStringAsFixed(1).replaceAll(RegExp(r'\.0$'), '')}$suffix';
    final a = v.abs();
    if (a >= 10000000) return t(v / 10000000, 'Cr');
    if (a >= 100000) return t(v / 100000, 'L');
    if (a >= 1000) return t(v / 1000, 'K');
    return v.toStringAsFixed(0);
  }
}

// ─────────────────── Small models ───────────────────

class _AdminKpi {
  final String title;
  final double value;
  final String sub;
  final IconData icon;
  final Color color;
  final bool isCount;
  final bool isSupplierCount;
  const _AdminKpi(this.title, this.value, this.sub, this.icon, this.color,
      {this.isCount = false, this.isSupplierCount = false});
}

class _QuickAction {
  final String label;
  final IconData icon;
  final Color color;
  final String route;
  const _QuickAction(this.label, this.icon, this.color, this.route);
}

// ─────────────────── Reusable animation widgets ───────────────────

class _Reveal extends StatelessWidget {
  final int index;
  final Widget child;
  const _Reveal({required this.index, required this.child});

  @override
  Widget build(BuildContext context) {
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: 0, end: 1),
      duration: Duration(milliseconds: 380 + index * 90),
      curve: Curves.easeOutCubic,
      builder: (_, v, c) => Opacity(
        opacity: v,
        child: Transform.translate(offset: Offset(0, (1 - v) * 18), child: c),
      ),
      child: child,
    );
  }
}

class _CountUp extends StatelessWidget {
  final double value;
  final String Function(double) format;
  final TextStyle? style;
  const _CountUp({required this.value, required this.format, this.style});

  @override
  Widget build(BuildContext context) {
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: 0, end: value),
      duration: const Duration(milliseconds: 900),
      curve: Curves.easeOutCubic,
      builder: (_, v, __) => Text(format(v), style: style, maxLines: 1),
    );
  }
}

class _KpiDrillDownSheet extends StatefulWidget {
  final String title;
  final EnhancedDashboardMetrics metrics;
  final String symbol;

  const _KpiDrillDownSheet({
    required this.title,
    required this.metrics,
    required this.symbol,
  });

  @override
  State<_KpiDrillDownSheet> createState() => _KpiDrillDownSheetState();
}

class _KpiDrillDownSheetState extends State<_KpiDrillDownSheet> {
  final TextEditingController _searchController = TextEditingController();
  String _stockFilter = 'all';
  String _statusFilter = 'all';

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  IconData _getIcon(String title) {
    switch (title) {
      case 'Total Products':
      case 'Low Stock Products':
        return Icons.inventory_2_rounded;
      case 'Total Stock Value':
        return Icons.warehouse_rounded;
      case "Today's Sales":
      case 'Total Transactions':
        return Icons.receipt_long_rounded;
      case "Today's Expenses":
        return Icons.account_balance_wallet_rounded;
      case 'Pending Purchase Orders':
      case 'Pending Receiving':
        return Icons.local_shipping_rounded;
      case 'Total Suppliers':
        return Icons.people_alt_rounded;
      default:
        return Icons.bar_chart_rounded;
    }
  }

  bool _isDark(BuildContext c) => Theme.of(c).brightness == Brightness.dark;
  Color _muted(BuildContext c) => _isDark(c) ? Colors.white60 : Colors.black54;

  Widget _productAvatar(String? path) {
    final s = path ?? '';
    final isNet = s.startsWith('http');
    final isFile = s.isNotEmpty && !isNet && File(s).existsSync();
    ImageProvider<Object>? img;
    if (isNet) {
      img = NetworkImage(s);
    } else if (isFile) {
      img = FileImage(File(s));
    }
    final primary = Theme.of(context).colorScheme.primary;
    return CircleAvatar(
      radius: 20,
      backgroundColor: primary.withValues(alpha: 0.14),
      backgroundImage: img,
      onBackgroundImageError: isNet ? (_, __) {} : null,
      child: img == null
          ? Icon(Icons.inventory_2, size: 20, color: primary)
          : null,
    );
  }

  @override
  Widget build(BuildContext context) {
    final size = MediaQuery.of(context).size;
    final isProducts = widget.title == 'Total Products' ||
        widget.title == 'Low Stock Products';
    final accentIcon = Theme.of(context).colorScheme.primary;

    return Container(
      height: size.height * 0.75,
      padding: const EdgeInsets.fromLTRB(20, 10, 20, 20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Row(
                children: [
                  Icon(_getIcon(widget.title), color: accentIcon),
                  const SizedBox(width: 10),
                  Text(widget.title,
                      style: const TextStyle(
                          fontSize: 18, fontWeight: FontWeight.bold)),
                ],
              ),
              IconButton(
                icon: const Icon(Icons.close_rounded),
                onPressed: () => Navigator.pop(context),
              ),
            ],
          ),
          const Divider(),
          if (isProducts) ...[
            Row(
              children: [
                Expanded(
                  child: TextField(
                    controller: _searchController,
                    decoration: InputDecoration(
                      hintText: 'Search products by name or SKU...',
                      prefixIcon: const Icon(Icons.search_rounded, size: 20),
                      isDense: true,
                      border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(12)),
                    ),
                    onChanged: (_) => setState(() {}),
                  ),
                ),
                const SizedBox(width: 8),
                DropdownButton<String>(
                  value: _stockFilter,
                  items: const [
                    DropdownMenuItem(value: 'all', child: Text('All Stock')),
                    DropdownMenuItem(
                        value: 'in_stock', child: Text('In Stock')),
                    DropdownMenuItem(
                        value: 'low_stock', child: Text('Low Stock')),
                    DropdownMenuItem(
                        value: 'out_of_stock', child: Text('Out of Stock')),
                  ],
                  onChanged: (v) => setState(() => _stockFilter = v ?? 'all'),
                ),
                const SizedBox(width: 8),
                DropdownButton<String>(
                  value: _statusFilter,
                  items: const [
                    DropdownMenuItem(value: 'all', child: Text('All Status')),
                    DropdownMenuItem(value: 'active', child: Text('Active')),
                    DropdownMenuItem(
                        value: 'inactive', child: Text('Inactive')),
                  ],
                  onChanged: (v) => setState(() => _statusFilter = v ?? 'all'),
                ),
              ],
            ),
          ] else ...[
            TextField(
              controller: _searchController,
              decoration: InputDecoration(
                hintText: 'Search ${widget.title.toLowerCase()}...',
                prefixIcon: const Icon(Icons.search_rounded, size: 20),
                isDense: true,
                border:
                OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
              ),
              onChanged: (_) => setState(() {}),
            ),
          ],
          const SizedBox(height: 12),
          Expanded(child: _buildList(context)),
        ],
      ),
    );
  }

  Widget _buildList(BuildContext context) {
    final query = _searchController.text.toLowerCase();
    final valColor = Theme.of(context).colorScheme.primary;

    if (widget.title == 'Total Products' ||
        widget.title == 'Low Stock Products') {
      return Consumer<ProductProvider>(
        builder: (context, provider, _) {
          var items = provider.products;
          if (widget.title == 'Low Stock Products') {
            items =
                items.where((p) => p.isLowStock || p.isOutOfStock).toList();
          }
          if (_stockFilter == 'in_stock') {
            items = items.where((p) => p.currentStock > 0).toList();
          }
          if (_stockFilter == 'low_stock') {
            items = items.where((p) => p.isLowStock).toList();
          }
          if (_stockFilter == 'out_of_stock') {
            items = items.where((p) => p.isOutOfStock).toList();
          }
          if (_statusFilter == 'active') {
            items = items.where((p) => p.status == 'active').toList();
          }
          if (_statusFilter == 'inactive') {
            items = items.where((p) => p.status != 'active').toList();
          }
          if (query.isNotEmpty) {
            items = items
                .where((p) =>
                    p.name.toLowerCase().contains(query) ||
                    (p.sku.toLowerCase().contains(query)))
                .toList();
          }

          if (items.isEmpty) {
            return const Center(child: Text('No products found'));
          }

          return ListView.separated(
            itemCount: items.length,
            separatorBuilder: (_, __) => const Divider(height: 1),
            itemBuilder: (context, index) {
              final p = items[index];
              return ListTile(
                leading: _productAvatar(p.imagePath),
                title: Text(p.name,
                    style: const TextStyle(fontWeight: FontWeight.bold)),
                subtitle: RichText(
                  text: TextSpan(
                    style: TextStyle(fontSize: 12, color: _muted(context)),
                    children: [
                      TextSpan(text: 'SKU: ${p.sku} | '),
                      TextSpan(
                        text: 'Stock: ${p.currentStock} ${p.unit}',
                        style: TextStyle(
                          color: p.isOutOfStock || p.isLowStock
                              ? AppColors.danger
                              : AppColors.success,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ],
                  ),
                ),
                trailing: Text(
                    Formatters.currency(p.sellingPrice, symbol: widget.symbol),
                    style: const TextStyle(
                        fontWeight: FontWeight.w700,
                        color: AppColors.success)),
              );
            },
          );
        },
      );
    } else if (widget.title == 'Total Stock Value') {
      return Consumer<ProductProvider>(
        builder: (context, provider, _) {
          var items = provider.products;
          if (query.isNotEmpty) {
            items = items
                .where((p) =>
                    p.name.toLowerCase().contains(query) ||
                    (p.sku.toLowerCase().contains(query)))
                .toList();
          }
          if (items.isEmpty) {
            return const Center(child: Text('No inventory valuation items found'));
          }
          return ListView.separated(
            itemCount: items.length,
            separatorBuilder: (_, __) => const Divider(height: 1),
            itemBuilder: (context, index) {
              final p = items[index];
              final valuation = p.currentStock * p.purchasePrice;
              return ListTile(
                leading: _productAvatar(p.imagePath),
                title: Text(p.name,
                    style: const TextStyle(fontWeight: FontWeight.bold)),
                subtitle: Text(
                    'Stock: ${p.currentStock} ${p.unit} @ ${Formatters.currency(p.purchasePrice, symbol: widget.symbol)}'),
                trailing: Text(
                    Formatters.currency(valuation, symbol: widget.symbol),
                    style: TextStyle(
                        fontWeight: FontWeight.w700, color: valColor)),
              );
            },
          );
        },
      );
    } else if (widget.title == "Today's Sales" ||
        widget.title == 'Total Transactions') {
      return Consumer<SaleProvider>(
        builder: (context, provider, _) {
          var items = provider.sales;
          if (widget.title == "Today's Sales") {
            final today = DateFormat('yyyy-MM-dd').format(DateTime.now());
            items = items.where((s) => s.saleDate.startsWith(today)).toList();
          }
          if (query.isNotEmpty) {
            items = items
                .where((s) =>
            s.invoiceNumber.toLowerCase().contains(query) ||
                (s.customerName?.toLowerCase().contains(query) ?? false))
                .toList();
          }
          if (items.isEmpty) {
            return const Center(child: Text('No sales records found'));
          }
          return ListView.separated(
            itemCount: items.length,
            separatorBuilder: (_, __) => const Divider(height: 1),
            itemBuilder: (context, index) {
              final s = items[index];
              return ListTile(
                leading: const Icon(Icons.receipt_long,
                    color: AppColors.success),
                title: Row(
                  children: [
                    Expanded(
                      child: Text('Invoice #${s.invoiceNumber}',
                          style: const TextStyle(fontWeight: FontWeight.bold),
                          overflow: TextOverflow.ellipsis),
                    ),
                    const SizedBox(width: 6),
                    _pricingTypeBadge(s.pricingType),
                  ],
                ),
                subtitle: Text(
                    'Customer: ${s.customerName ?? 'Walk-in'} | Date: ${s.saleDate}'),
                trailing: Text(
                    Formatters.currency(s.grandTotal, symbol: widget.symbol),
                    style: const TextStyle(
                        fontWeight: FontWeight.w700,
                        color: AppColors.success)),
              );
            },
          );
        },
      );
    } else if (widget.title == "Today's Expenses") {
      return Consumer<ExpenseProvider>(
        builder: (context, provider, _) {
          var items = provider.expenses;
          if (query.isNotEmpty) {
            items = items
                .where((e) =>
            e.title.toLowerCase().contains(query) ||
                (e.categoryName?.toLowerCase().contains(query) ?? false))
                .toList();
          }
          if (items.isEmpty) {
            return const Center(child: Text('No expenses found'));
          }
          return ListView.separated(
            itemCount: items.length,
            separatorBuilder: (_, __) => const Divider(height: 1),
            itemBuilder: (context, index) {
              final e = items[index];
              return ListTile(
                leading: const Icon(Icons.account_balance_wallet,
                    color: Colors.deepOrange),
                title: Text(e.title,
                    style: const TextStyle(fontWeight: FontWeight.bold)),
                subtitle: Text(
                    'Category: ${e.categoryName} | Date: ${e.expenseDate}'),
                trailing: Text(
                    Formatters.currency(e.amount, symbol: widget.symbol),
                    style: const TextStyle(
                        fontWeight: FontWeight.w700, color: Colors.deepOrange)),
              );
            },
          );
        },
      );
    } else if (widget.title == 'Pending Purchase Orders' ||
        widget.title == 'Pending Receiving') {
      return Consumer<PurchaseProvider>(
        builder: (context, provider, _) {
          var items = provider.purchases;
          if (widget.title == 'Pending Purchase Orders') {
            items = items
                .where((p) =>
            p.purchaseStatus != 'Received' &&
                p.purchaseStatus != 'Cancelled')
                .toList();
          } else {
            items = items
                .where((p) =>
            p.purchaseStatus == 'Partially Received' ||
                p.purchaseStatus == 'Ordered')
                .toList();
          }
          if (query.isNotEmpty) {
            items = items
                .where((p) =>
            p.invoiceNumber.toLowerCase().contains(query) ||
                (p.supplierName?.toLowerCase().contains(query) ?? false))
                .toList();
          }
          if (items.isEmpty) {
            return const Center(child: Text('No pending purchase items found'));
          }
          return ListView.separated(
            itemCount: items.length,
            separatorBuilder: (_, __) => const Divider(height: 1),
            itemBuilder: (context, index) {
              final p = items[index];
              return ListTile(
                leading: Icon(Icons.local_shipping, color: valColor),
                title: Text(
                    'Purchase #${p.invoiceNumber} (${p.purchaseStatus})',
                    style: const TextStyle(fontWeight: FontWeight.bold)),
                subtitle: Text(
                    'Supplier: ${p.supplierName ?? 'N/A'} | Date: ${p.purchaseDate}'),
                trailing: Text(
                    Formatters.currency(p.grandTotal, symbol: widget.symbol),
                    style: const TextStyle(fontWeight: FontWeight.w700)),
              );
            },
          );
        },
      );
    } else if (widget.title == 'Total Suppliers' || widget.title == 'Supplier Pending Amount') {
      return Consumer<SupplierProvider>(
        builder: (context, provider, _) {
          var items = provider.suppliers.where((s) => !s.isDeleted).toList();
          if (widget.title == 'Supplier Pending Amount') {
            items = items.where((s) => s.balance != 0 || s.outstandingBalance != 0).toList();
          }
          if (query.isNotEmpty) {
            items = items
                .where((s) =>
                    s.name.toLowerCase().contains(query) ||
                    (s.companyName?.toLowerCase().contains(query) ?? false) ||
                    (s.phone?.toLowerCase().contains(query) ?? false))
                .toList();
          }
          if (items.isEmpty) {
            return const Center(child: Text('No suppliers found with pending balance or return credit'));
          }
          return ListView.separated(
            itemCount: items.length,
            separatorBuilder: (_, __) => const Divider(height: 1),
            itemBuilder: (context, index) {
              final s = items[index];
              final isCredit = s.balance < 0 || s.outstandingBalance < 0;
              final balText = isCredit
                  ? 'Return Credit: ${Formatters.currency(s.balance.abs(), symbol: widget.symbol)}'
                  : 'Due Balance: ${Formatters.currency(s.balance, symbol: widget.symbol)}';
              final balColor = isCredit ? AppColors.success : AppColors.danger;

              return ListTile(
                leading: CircleAvatar(
                  backgroundColor: balColor.withValues(alpha: 0.14),
                  child: Icon(
                    isCredit ? Icons.assignment_return_rounded : Icons.business_rounded,
                    color: balColor,
                    size: 20,
                  ),
                ),
                title: Text(s.name, style: const TextStyle(fontWeight: FontWeight.bold)),
                subtitle: Text('Phone: ${s.phone ?? 'N/A'} | ${s.companyName ?? "Supplier"}'),
                trailing: Text(
                  balText,
                  style: TextStyle(fontWeight: FontWeight.bold, color: balColor, fontSize: 13),
                ),
              );
            },
          );
        },
      );
    }

    return const Center(child: Text('No details available'));
  }

  Widget _pricingTypeBadge(String pricingType) {
    final isWholesale = pricingType.toLowerCase() == 'wholesale';
    final bg = isWholesale
        ? Colors.purple.withValues(alpha: 0.12)
        : AppColors.success.withValues(alpha: 0.12);
    final fg = isWholesale ? Colors.purple.shade800 : AppColors.success;
    final icon =
        isWholesale ? Icons.storefront_rounded : Icons.shopping_bag_rounded;

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1.5),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(4),
        border: Border.all(color: fg.withValues(alpha: 0.3)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 10, color: fg),
          const SizedBox(width: 2.5),
          Text(
            isWholesale ? 'Wholesale' : 'Retail',
            style: TextStyle(
              color: fg,
              fontWeight: FontWeight.bold,
              fontSize: 9.5,
            ),
          ),
        ],
      ),
    );
  }
}
