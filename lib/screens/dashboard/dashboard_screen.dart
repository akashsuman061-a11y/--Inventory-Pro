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
import '../../providers/report_provider.dart';
import '../../providers/settings_provider.dart';
import '../../providers/product_provider.dart';
import '../../providers/inventory_provider.dart';
import '../../providers/sale_provider.dart';
import '../../providers/purchase_provider.dart';
import '../../providers/expense_provider.dart';
import '../../providers/customer_provider.dart';
import '../../providers/supplier_provider.dart';
import '../../providers/auth_provider.dart';
import '../../routes/app_routes.dart';
import '../../services/batch_service.dart';
import '../../services/report_service.dart';

// Role-based dashboard screens
import 'admin_dashboard_screen.dart';
import 'staff_dashboard_screen.dart';

/// Shared colour palette for charts / category bars.
const List<Color> _palette = [
  Color(0xFF6366F1),
  Color(0xFF10B981),
  Color(0xFFF59E0B),
  Color(0xFF06B6D4),
  Color(0xFFEC4899),
  Color(0xFF8B5CF6),
  Color(0xFF14B8A6),
  Color(0xFFEF4444),
];

/// Role-aware dashboard router.
/// Admin → AdminDashboardScreen | Staff → StaffDashboardScreen
class DashboardScreen extends StatelessWidget {
  const DashboardScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final auth = Provider.of<AuthProvider>(context);
    if (auth.currentUser == null) {
      return Scaffold(
        body: Center(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(Icons.lock_outline, size: 64, color: AppColors.primary),
              const SizedBox(height: 16),
              const Text('Please log in to continue',
                  style: TextStyle(fontSize: 18, fontWeight: FontWeight.w600)),
              const SizedBox(height: 24),
              ElevatedButton.icon(
                icon: const Icon(Icons.login),
                label: const Text('Go to Login'),
                onPressed: () =>
                    Navigator.pushReplacementNamed(context, AppRoutes.login),
              ),
            ],
          ),
        ),
      );
    }
    if (auth.isAdmin) return const AdminDashboardScreen();
    return const StaffDashboardScreen();
  }
}

// ════════════════════════════════════════════════════════════════
// Legacy full-featured admin dashboard (retained for reference)
// ════════════════════════════════════════════════════════════════

class _LegacyDashboardScreen extends StatefulWidget {
  const _LegacyDashboardScreen();

  @override
  State<_LegacyDashboardScreen> createState() => _LegacyDashboardScreenState();
}

class _LegacyDashboardScreenState extends State<_LegacyDashboardScreen> {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      Provider.of<ReportProvider>(context, listen: false).loadDashboardData();
    });
  }

  // ───────────────────────────── actions ─────────────────────────────

  void _selectCustomDateRange(BuildContext context, ReportProvider report) async {
    final DateTimeRange? picked = await showDateRangePicker(
      context: context,
      firstDate: DateTime(2020),
      lastDate: DateTime(2030),
      initialDateRange: DateTimeRange(
        start: report.startDate,
        end: report.endDate,
      ),
    );

    if (picked != null) {
      report.setDateFilter(DateFilterType.custom, customStart: picked.start, customEnd: picked.end);
    }
  }

  void _showExpiryBatchDetails(BuildContext context, ReportProvider report, String title, int daysLimit) async {
    final service = BatchService();
    final batches = daysLimit == 0
        ? await service.getExpiredBatches()
        : await service.getNearExpiryBatches(daysLimit: daysLimit);

    if (!context.mounted) return;

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(24))),
      builder: (ctx) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Expanded(
                    child: Text(title, style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
                  ),
                  _pill('${batches.length} Batches', AppColors.warning),
                ],
              ),
              const Divider(height: 24),
              SizedBox(
                height: 340,
                child: batches.isEmpty
                    ? _emptyState(Icons.verified_outlined, 'No batches found for this category.', AppColors.success)
                    : ListView.separated(
                  itemCount: batches.length,
                  separatorBuilder: (_, __) => const Divider(height: 1),
                  itemBuilder: (ctx, idx) {
                    final b = batches[idx];
                    return ListTile(
                      contentPadding: EdgeInsets.zero,
                      leading: CircleAvatar(
                        backgroundColor: AppColors.warningBg,
                        child: const Icon(Icons.warning_amber_rounded, color: AppColors.warning),
                      ),
                      title: Text('Batch #${b.batchNumber}', style: const TextStyle(fontWeight: FontWeight.bold)),
                      subtitle: Text('Expiry Date: ${b.expiryDate ?? "N/A"}'),
                      trailing: Text(
                        '${Formatters.number(b.availableQuantity)} Pcs',
                        style: const TextStyle(fontWeight: FontWeight.bold),
                      ),
                    );
                  },
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  // ───────────────────────────── build ─────────────────────────────

  @override
  Widget build(BuildContext context) {
    final report = Provider.of<ReportProvider>(context);
    final settings = Provider.of<SettingsProvider>(context);
    final symbol = settings.currencySymbol;
    final metrics = report.metrics;

    final String dateLabel = report.selectedFilter == DateFilterType.today
        ? DateFormat('EEE, MMM dd yyyy').format(report.startDate)
        : '${DateFormat('MMM dd').format(report.startDate)} - ${DateFormat('MMM dd, yyyy').format(report.endDate)}';

    final bool firstLoad = report.isLoading && metrics == null;
    final bool desktop = Responsive.isDesktop(context);

    var section = 0;

    return AppLayout(
      currentRoute: AppRoutes.dashboard,
      title: 'Business Analytics & Overview',
      body: firstLoad
          ? const Center(child: CircularProgressIndicator())
          : RefreshIndicator(
        onRefresh: () => report.loadDashboardData(),
        child: SingleChildScrollView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: const EdgeInsets.only(bottom: 28),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (report.isLoading)
                const Padding(
                  padding: EdgeInsets.only(bottom: 10),
                  child: ClipRRect(
                    borderRadius: BorderRadius.all(Radius.circular(8)),
                    child: LinearProgressIndicator(minHeight: 3),
                  ),
                ),

              // 1. Hero summary
              _Reveal(index: section++, child: _buildHero(metrics, symbol, dateLabel)),
              const SizedBox(height: 14),

              // 2. Date filters
              _Reveal(index: section++, child: _buildFilterBar(context, report)),
              const SizedBox(height: 16),

              // 3. KPI grid
              _Reveal(index: section++, child: _buildMetricsGrid(metrics, symbol)),
              const SizedBox(height: 20),

              // 4. Expiry alerts
              _Reveal(index: section++, child: _buildExpiryAlertsBanner(context, report)),
              SizedBox(height: report.expiryMetrics == null ? 0 : 20),

              // 5. Sales + payments
              _Reveal(
                index: section++,
                child: desktop
                    ? Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(flex: 3, child: _buildSalesTrendChart(report, symbol)),
                    const SizedBox(width: 16),
                    Expanded(flex: 2, child: _buildPaymentBreakdownChart(report, symbol)),
                  ],
                )
                    : Column(
                  children: [
                    _buildSalesTrendChart(report, symbol),
                    const SizedBox(height: 16),
                    _buildPaymentBreakdownChart(report, symbol),
                  ],
                ),
              ),
              const SizedBox(height: 20),

              // 6. Top / slow products
              _Reveal(
                index: section++,
                child: desktop
                    ? Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(child: _buildTopProductsCard(report, symbol)),
                    const SizedBox(width: 16),
                    Expanded(child: _buildSlowMovingCard(report)),
                  ],
                )
                    : Column(
                  children: [
                    _buildTopProductsCard(report, symbol),
                    const SizedBox(height: 16),
                    _buildSlowMovingCard(report),
                  ],
                ),
              ),
              const SizedBox(height: 20),

              // 7. Activity + categories
              _Reveal(
                index: section++,
                child: desktop
                    ? Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(flex: 3, child: _buildRecentActivityCard(report, symbol)),
                    const SizedBox(width: 16),
                    Expanded(flex: 2, child: _buildCategoryDistributionCard(report, symbol)),
                  ],
                )
                    : Column(
                  children: [
                    _buildRecentActivityCard(report, symbol),
                    const SizedBox(height: 16),
                    _buildCategoryDistributionCard(report, symbol),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  // ───────────────────────────── hero ─────────────────────────────

  String _greeting() {
    final h = DateTime.now().hour;
    if (h < 12) return 'Good morning';
    if (h < 17) return 'Good afternoon';
    return 'Good evening';
  }

  Widget _buildHero(EnhancedDashboardMetrics? m, String symbol, String dateLabel) {
    final double? growth = m?.salesGrowthPercent;
    final dark = Color.lerp(AppColors.primary, const Color(0xFF0F172A), 0.55)!;

    return ClipRRect(
      borderRadius: BorderRadius.circular(22),
      child: Container(
        decoration: BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [AppColors.primary, dark],
          ),
          boxShadow: [
            BoxShadow(
              color: AppColors.primary.withValues(alpha: 0.30),
              blurRadius: 24,
              offset: const Offset(0, 10),
            ),
          ],
        ),
        child: Stack(
          children: [
            Positioned(
              right: -50,
              top: -60,
              child: _glow(190, 0.10),
            ),
            Positioned(
              left: -40,
              bottom: -70,
              child: _glow(170, 0.07),
            ),
            Padding(
              padding: const EdgeInsets.all(22),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Wrap(
                    spacing: 10,
                    runSpacing: 8,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      Text(
                        '${_greeting()} 👋',
                        style: const TextStyle(color: Colors.white, fontSize: 16, fontWeight: FontWeight.w600),
                      ),
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                        decoration: BoxDecoration(
                          color: Colors.white.withValues(alpha: 0.16),
                          borderRadius: BorderRadius.circular(20),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            const Icon(Icons.calendar_today, size: 12, color: Colors.white),
                            const SizedBox(width: 6),
                            Text(dateLabel, style: const TextStyle(color: Colors.white, fontSize: 12, fontWeight: FontWeight.w600)),
                          ],
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 18),
                  Text(
                    'SALES REVENUE',
                    style: TextStyle(
                      color: Colors.white.withValues(alpha: 0.75),
                      fontSize: 11.5,
                      letterSpacing: 1.4,
                      fontWeight: FontWeight.w600,
                    ),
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
                        style: const TextStyle(color: Colors.white, fontSize: 36, fontWeight: FontWeight.w800, height: 1.1),
                      ),
                      if (growth != null) _growthPill(growth, onDark: true),
                    ],
                  ),
                  const SizedBox(height: 20),
                  Container(
                    padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 6),
                    decoration: BoxDecoration(
                      color: Colors.white.withValues(alpha: 0.12),
                      borderRadius: BorderRadius.circular(16),
                    ),
                    child: Row(
                      children: [
                        _heroStat(Icons.receipt_long, 'Bills', '${m?.salesTxCount ?? 0}'),
                        _heroDivider(),
                        _heroStat(Icons.shopping_basket_outlined, 'Avg Bill',
                            Formatters.currency(m?.avgBillValue ?? 0.0, symbol: symbol)),
                        _heroDivider(),
                        _heroStat(Icons.trending_up, 'Net Profit',
                            Formatters.currency(m?.netProfit ?? 0.0, symbol: symbol)),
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

  Widget _glow(double size, double alpha) => Container(
    width: size,
    height: size,
    decoration: BoxDecoration(shape: BoxShape.circle, color: Colors.white.withValues(alpha: alpha)),
  );

  Widget _heroDivider() => Container(width: 1, height: 34, color: Colors.white.withValues(alpha: 0.2));

  Widget _heroStat(IconData icon, String label, String value) {
    return Expanded(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 8),
        child: Column(
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Icon(icon, size: 13, color: Colors.white70),
                const SizedBox(width: 4),
                Flexible(
                  child: Text(label, style: const TextStyle(color: Colors.white70, fontSize: 11.5), overflow: TextOverflow.ellipsis),
                ),
              ],
            ),
            const SizedBox(height: 4),
            FittedBox(
              fit: BoxFit.scaleDown,
              child: Text(value, style: const TextStyle(color: Colors.white, fontSize: 15, fontWeight: FontWeight.w700)),
            ),
          ],
        ),
      ),
    );
  }

  Widget _growthPill(double growth, {required bool onDark}) {
    final up = growth >= 0;
    final fg = onDark ? Colors.white : (up ? AppColors.success : AppColors.danger);
    final bg = onDark
        ? (up ? const Color(0xFF22C55E) : const Color(0xFFEF4444)).withValues(alpha: 0.30)
        : (up ? AppColors.successBg : AppColors.dangerBg);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(20)),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(up ? Icons.arrow_upward_rounded : Icons.arrow_downward_rounded, size: 14, color: fg),
          const SizedBox(width: 3),
          Text(
            '${up ? "+" : ""}${growth.toStringAsFixed(1)}%',
            style: TextStyle(color: fg, fontSize: 12.5, fontWeight: FontWeight.w800),
          ),
          const SizedBox(width: 4),
          Text('vs prev.', style: TextStyle(color: fg.withValues(alpha: 0.85), fontSize: 11)),
        ],
      ),
    );
  }

  // ───────────────────────────── filters ─────────────────────────────

  Widget _buildFilterBar(BuildContext context, ReportProvider report) {
    final custom = report.selectedFilter == DateFilterType.custom;
    return SizedBox(
      height: 42,
      child: ListView(
        scrollDirection: Axis.horizontal,
        children: [
          _filterChip(report, DateFilterType.today, 'Today'),
          _filterChip(report, DateFilterType.yesterday, 'Yesterday'),
          _filterChip(report, DateFilterType.last7Days, '7 Days'),
          _filterChip(report, DateFilterType.last30Days, '30 Days'),
          _filterChip(report, DateFilterType.thisMonth, 'This Month'),
          _filterChip(report, DateFilterType.lastMonth, 'Last Month'),
          Padding(
            padding: const EdgeInsets.only(right: 8),
            child: ChoiceChip(
              avatar: Icon(Icons.date_range, size: 16, color: custom ? Colors.white : null),
              label: const Text('Custom'),
              selected: custom,
              showCheckmark: false,
              selectedColor: AppColors.primary,
              shape: const StadiumBorder(),
              labelStyle: TextStyle(
                color: custom ? Colors.white : null,
                fontWeight: custom ? FontWeight.bold : FontWeight.w500,
                fontSize: 12.5,
              ),
              onSelected: (_) => _selectCustomDateRange(context, report),
            ),
          ),
        ],
      ),
    );
  }

  Widget _filterChip(ReportProvider report, DateFilterType filter, String label) {
    final bool isSelected = report.selectedFilter == filter;
    return Padding(
      padding: const EdgeInsets.only(right: 8),
      child: ChoiceChip(
        label: Text(label),
        selected: isSelected,
        showCheckmark: false,
        selectedColor: AppColors.primary,
        shape: const StadiumBorder(),
        labelStyle: TextStyle(
          color: isSelected ? Colors.white : null,
          fontWeight: isSelected ? FontWeight.bold : FontWeight.w500,
          fontSize: 12.5,
        ),
        onSelected: (selected) {
          if (selected) report.setDateFilter(filter);
        },
      ),
    );
  }

  // ───────────────────────────── KPI grid ─────────────────────────────

  Widget _buildMetricsGrid(EnhancedDashboardMetrics? metrics, String symbol) {
    if (metrics == null) return const SizedBox.shrink();

    final items = <_Kpi>[
      _Kpi('Total Products', metrics.totalProducts.toDouble(), '${metrics.inStockCount} In Stock | ${metrics.outOfStockCount} Out',
          Icons.inventory_2_rounded, AppColors.primary),
      _Kpi('Total Inventory Value', metrics.totalStockValue, 'Valuation of available stock',
          Icons.warehouse_rounded, Colors.indigo),
      _Kpi('Net Profit', metrics.netProfit.toDouble(), 'COGS: ${Formatters.currency(metrics.cogs, symbol: symbol)}',
          Icons.monetization_on_rounded, metrics.netProfit >= 0 ? AppColors.success : AppColors.danger),
      _Kpi('Cash Received', metrics.cashCollection.toDouble(), 'In-hand cash payments', Icons.payments_rounded,
          AppColors.success),
      _Kpi('Digital Received', metrics.digitalCollection.toDouble(), 'UPI / PhonePe / Card / NetBank',
          Icons.qr_code_2_rounded, AppColors.info),
      _Kpi('Total Purchases', metrics.purchasesTotal.toDouble(), 'Stock replenishment cost',
          Icons.shopping_bag_rounded, const Color(0xFF8B5CF6)),
      _Kpi('Total Expenses', metrics.expensesTotal.toDouble(), 'Rent, utilities & salaries',
          Icons.account_balance_wallet_rounded, Colors.deepOrange),
      _Kpi('Customer Udhaar Dues', metrics.customerOutstanding.toDouble(), 'Outstanding credit sales',
          Icons.person_search_rounded, AppColors.warning),
      _Kpi('Supplier Dues', metrics.supplierOutstanding.toDouble(), 'Outstanding purchase payables',
          Icons.local_shipping_rounded, Colors.teal),
    ];

    return LayoutBuilder(builder: (context, c) {
      final w = c.maxWidth;
      final cols = w >= 1100 ? 4 : (w >= 700 ? 3 : 2);
      return GridView.builder(
        shrinkWrap: true,
        physics: const NeverScrollableScrollPhysics(),
        gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
          crossAxisCount: cols,
          crossAxisSpacing: 12,
          mainAxisSpacing: 12,
          mainAxisExtent: 124,
        ),
        itemCount: items.length,
        itemBuilder: (context, i) => _kpiCard(context, items[i], symbol, metrics),
      );
    });
  }

  Widget _kpiCard(BuildContext context, _Kpi k, String symbol, EnhancedDashboardMetrics metrics) {
    final muted = _muted(context);
    return InkWell(
      borderRadius: BorderRadius.circular(16),
      onTap: () => _handleKpiClick(context, k.title, metrics, symbol),
      child: _card(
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
                    color: k.color.withValues(alpha: 0.13),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Icon(k.icon, color: k.color, size: 18),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    k.title,
                    style: TextStyle(color: muted, fontSize: 12, fontWeight: FontWeight.w600),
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
                value: k.value,
                format: (v) => k.title == 'Total Products' ? '${v.toInt()} Items' : Formatters.currency(v, symbol: symbol),
                style: TextStyle(fontSize: 20, fontWeight: FontWeight.w800, color: k.color),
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
      ),
    );
  }

  void _handleKpiClick(BuildContext context, String title, EnhancedDashboardMetrics m, String symbol) {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(24))),
      builder: (ctx) => _KpiDrillDownSheet(title: title, metrics: m, symbol: symbol),
    );
  }

  // ───────────────────────────── expiry ─────────────────────────────

  Widget _buildExpiryAlertsBanner(BuildContext context, ReportProvider report) {
    final exp = report.expiryMetrics;
    if (exp == null) return const SizedBox.shrink();

    final tiles = <_ExpiryTile>[
      _ExpiryTile('Expired', '${exp.expiredCount}', '${Formatters.number(exp.expiredQty)} Pcs', Icons.cancel_rounded,
          AppColors.danger, 'Expired Product Batches', 0),
      _ExpiryTile('Within 7 days', '${exp.expiring7DaysCount}', 'Act now', Icons.error_rounded, Colors.deepOrange,
          'Batches Expiring in 7 Days', 7),
      _ExpiryTile('Within 30 days', '${exp.expiring30DaysCount}', 'Plan discounts', Icons.access_time_filled_rounded,
          AppColors.warning, 'Batches Expiring in 30 Days', 30),
      _ExpiryTile('Within 90 days', '${exp.expiring90DaysCount}', 'Keep watching', Icons.event_note_rounded,
          AppColors.info, 'Batches Expiring in 90 Days', 90),
    ];

    return _card(
      context,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _sectionTitle(context, Icons.running_with_errors, 'Product Batch Expiry Alerts', color: AppColors.warning),
          const SizedBox(height: 14),
          LayoutBuilder(builder: (context, c) {
            final cols = c.maxWidth >= 760 ? 4 : 2;
            const gap = 10.0;
            final tileW = (c.maxWidth - gap * (cols - 1)) / cols;
            return Wrap(
              spacing: gap,
              runSpacing: gap,
              children: [
                for (final t in tiles)
                  SizedBox(
                    width: tileW,
                    child: Material(
                      color: t.color.withValues(alpha: 0.10),
                      borderRadius: BorderRadius.circular(16),
                      child: InkWell(
                        borderRadius: BorderRadius.circular(16),
                        onTap: () => _showExpiryBatchDetails(context, report, t.sheetTitle, t.days),
                        child: Padding(
                          padding: const EdgeInsets.all(14),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                children: [
                                  Icon(t.icon, color: t.color, size: 18),
                                  const SizedBox(width: 6),
                                  Expanded(
                                    child: Text(
                                      t.label,
                                      style: TextStyle(color: t.color, fontWeight: FontWeight.w700, fontSize: 12.5),
                                      overflow: TextOverflow.ellipsis,
                                    ),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 8),
                              Row(
                                crossAxisAlignment: CrossAxisAlignment.end,
                                children: [
                                  Text(t.count,
                                      style: TextStyle(color: t.color, fontSize: 26, fontWeight: FontWeight.w800, height: 1)),
                                  const SizedBox(width: 5),
                                  Padding(
                                    padding: const EdgeInsets.only(bottom: 3),
                                    child: Text('batches', style: TextStyle(color: t.color.withValues(alpha: 0.8), fontSize: 11)),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 4),
                              Text(t.sub, style: TextStyle(color: t.color.withValues(alpha: 0.75), fontSize: 11)),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),
              ],
            );
          }),
        ],
      ),
    );
  }

  // ───────────────────────────── sales trend ─────────────────────────────

  Widget _buildSalesTrendChart(ReportProvider report, String symbol) {
    return Builder(builder: (context) {
      final trend = report.salesTrend;
      final muted = _muted(context);
      final grid = _gridColor(context);

      final spots = <FlSpot>[
        for (var i = 0; i < trend.length; i++) FlSpot(i.toDouble(), trend[i].amount.toDouble()),
      ];
      final maxV = spots.fold<double>(0, (a, s) => math.max(a, s.y));
      final chartMax = maxV <= 0 ? 1.0 : maxV * 1.2;
      final total = spots.fold<double>(0, (a, s) => a + s.y);
      final avg = spots.isEmpty ? 0.0 : total / spots.length;
      var bestIdx = 0;
      for (var i = 0; i < spots.length; i++) {
        if (spots[i].y > spots[bestIdx].y) bestIdx = i;
      }
      final step = math.max(1, (spots.length / 6).ceil()).toDouble();

      return _card(
        context,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _sectionTitle(context, Icons.show_chart_rounded, 'Sales Revenue Trend', color: AppColors.primary),
            const SizedBox(height: 12),
            if (spots.isNotEmpty)
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  _pill('Avg/day ${Formatters.currency(avg, symbol: symbol)}', AppColors.info),
                  _pill('Peak ${Formatters.currency(spots[bestIdx].y, symbol: symbol)} • ${_shortLabel(trend[bestIdx].label)}',
                      AppColors.success),
                ],
              ),
            const SizedBox(height: 16),
            SizedBox(
              height: 250,
              child: spots.isEmpty
                  ? _emptyState(Icons.insights_outlined, 'No sales records in selected date range.', muted)
                  : LineChart(
                LineChartData(
                  minX: 0,
                  maxX: spots.length > 1 ? (spots.length - 1).toDouble() : 1,
                  minY: 0,
                  maxY: chartMax,
                  gridData: FlGridData(
                    show: true,
                    drawVerticalLine: false,
                    horizontalInterval: chartMax / 4,
                    getDrawingHorizontalLine: (_) => FlLine(color: grid, strokeWidth: 1, dashArray: [5, 5]),
                  ),
                  borderData: FlBorderData(show: false),
                  titlesData: FlTitlesData(
                    topTitles: const AxisTitles(sideTitles: SideTitles(showTitles: false)),
                    rightTitles: const AxisTitles(sideTitles: SideTitles(showTitles: false)),
                    leftTitles: AxisTitles(
                      sideTitles: SideTitles(
                        showTitles: true,
                        reservedSize: 46,
                        interval: chartMax / 4,
                        getTitlesWidget: (v, meta) => Padding(
                          padding: const EdgeInsets.only(right: 6),
                          child: Text(_compact(v), style: TextStyle(fontSize: 10, color: muted), textAlign: TextAlign.right),
                        ),
                      ),
                    ),
                    bottomTitles: AxisTitles(
                      sideTitles: SideTitles(
                        showTitles: true,
                        reservedSize: 28,
                        interval: step,
                        getTitlesWidget: (v, meta) {
                          if (v % 1 != 0) return const SizedBox.shrink();
                          final i = v.toInt();
                          if (i < 0 || i >= trend.length) return const SizedBox.shrink();
                          return Padding(
                            padding: const EdgeInsets.only(top: 8),
                            child: Text(_shortLabel(trend[i].label), style: TextStyle(fontSize: 10, color: muted)),
                          );
                        },
                      ),
                    ),
                  ),
                  lineTouchData: LineTouchData(
                    handleBuiltInTouches: true,
                    touchTooltipData: LineTouchTooltipData(
                      getTooltipColor: (_) => const Color(0xFF1E293B),
                      getTooltipItems: (touched) => touched.map((t) {
                        final i = t.x.toInt().clamp(0, trend.length - 1).toInt();
                        return LineTooltipItem(
                          '${trend[i].label}\n',
                          const TextStyle(color: Colors.white70, fontSize: 11),
                          children: [
                            TextSpan(
                              text: Formatters.currency(t.y, symbol: symbol),
                              style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 13),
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
                        AppColors.primary,
                        Color.lerp(AppColors.primary, AppColors.info, 0.7)!,
                      ]),
                      dotData: FlDotData(
                        show: spots.length <= 16,
                        getDotPainter: (s, p, b, i) => FlDotCirclePainter(
                          radius: 3.5,
                          color: Colors.white,
                          strokeWidth: 2.5,
                          strokeColor: AppColors.primary,
                        ),
                      ),
                      belowBarData: BarAreaData(
                        show: true,
                        gradient: LinearGradient(
                          begin: Alignment.topCenter,
                          end: Alignment.bottomCenter,
                          colors: [
                            AppColors.primary.withValues(alpha: 0.30),
                            AppColors.primary.withValues(alpha: 0.0),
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

  // ───────────────────────────── payments donut ─────────────────────────────

  Widget _buildPaymentBreakdownChart(ReportProvider report, String symbol) {
    return Builder(builder: (context) {
      final list = report.paymentBreakdown;
      final muted = _muted(context);
      final total = list.fold<double>(0, (a, p) => a + p.amount.toDouble());

      return _card(
        context,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _sectionTitle(context, Icons.pie_chart_rounded, 'Payment Method Breakdown', color: const Color(0xFF8B5CF6)),
            const SizedBox(height: 14),
            if (list.isEmpty || total <= 0)
              SizedBox(height: 200, child: _emptyState(Icons.credit_card_off_outlined, 'No payment breakdown available.', muted))
            else ...[
              SizedBox(
                height: 190,
                child: Stack(
                  alignment: Alignment.center,
                  children: [
                    PieChart(
                      PieChartData(
                        sectionsSpace: 3,
                        centerSpaceRadius: 58,
                        startDegreeOffset: -90,
                        sections: [
                          for (var i = 0; i < list.length; i++)
                            PieChartSectionData(
                              value: math.max(list[i].amount.toDouble(), 0.0001),
                              color: _palette[i % _palette.length],
                              radius: 24,
                              showTitle: false,
                            ),
                        ],
                      ),
                    ),
                    Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text('Total', style: TextStyle(fontSize: 11, color: muted)),
                        const SizedBox(height: 2),
                        Text(
                          '$symbol${_compact(total)}',
                          style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 10),
              for (var i = 0; i < list.length; i++)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 6),
                  child: Row(
                    children: [
                      Container(
                        width: 10,
                        height: 10,
                        decoration: BoxDecoration(color: _palette[i % _palette.length], shape: BoxShape.circle),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(list[i].method, style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 13.5)),
                            Text('${list[i].percentage.toStringAsFixed(1)}% of total',
                                style: TextStyle(fontSize: 11, color: muted)),
                          ],
                        ),
                      ),
                      Text(
                        Formatters.currency(list[i].amount, symbol: symbol),
                        style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 13.5),
                      ),
                    ],
                  ),
                ),
            ],
          ],
        ),
      );
    });
  }

  // ───────────────────────────── top products ─────────────────────────────

  Widget _buildTopProductsCard(ReportProvider report, String symbol) {
    return Builder(builder: (context) {
      final list = report.topProducts;
      final muted = _muted(context);
      final maxRev = list.fold<double>(0, (a, p) => math.max(a, p.totalRevenue.toDouble()));
      const medals = [Color(0xFFF59E0B), Color(0xFF94A3B8), Color(0xFFB45309)];

      return _card(
        context,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _sectionTitle(
              context,
              Icons.emoji_events_rounded,
              'Top Performing Products',
              color: const Color(0xFFF59E0B),
              trailing: TextButton(
                onPressed: () => Navigator.pushNamed(this.context, AppRoutes.reports),
                child: const Text('View All'),
              ),
            ),
            const SizedBox(height: 8),
            if (list.isEmpty)
              SizedBox(height: 120, child: _emptyState(Icons.inventory_2_outlined, 'No sales recorded in this period.', muted))
            else
              for (var i = 0; i < list.length; i++)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 8),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Container(
                        width: 30,
                        height: 30,
                        alignment: Alignment.center,
                        decoration: BoxDecoration(
                          color: (i < 3 ? medals[i] : muted).withValues(alpha: 0.15),
                          shape: BoxShape.circle,
                        ),
                        child: Text(
                          '${i + 1}',
                          style: TextStyle(
                            fontWeight: FontWeight.w800,
                            fontSize: 13,
                            color: i < 3 ? medals[i] : muted,
                          ),
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                Expanded(
                                  child: Text(
                                    list[i].productName,
                                    style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 14),
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                ),
                                const SizedBox(width: 8),
                                Text(
                                  Formatters.currency(list[i].totalRevenue, symbol: symbol),
                                  style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 14, color: AppColors.primary),
                                ),
                              ],
                            ),
                            const SizedBox(height: 2),
                            Text(
                              'SKU ${list[i].sku} • ${Formatters.number(list[i].totalQuantity)} Pcs • Profit ${Formatters.currency(list[i].totalProfit, symbol: symbol)}',
                              style: TextStyle(fontSize: 11, color: muted),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                            const SizedBox(height: 7),
                            _bar(maxRev <= 0 ? 0 : list[i].totalRevenue.toDouble() / maxRev, AppColors.primary),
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

  // ───────────────────────────── slow moving ─────────────────────────────

  Widget _buildSlowMovingCard(ReportProvider report) {
    return Builder(builder: (context) {
      final list = report.slowMovingProducts;
      final muted = _muted(context);
      return _card(
        context,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _sectionTitle(context, Icons.hourglass_bottom_rounded, 'Slow Moving Stock Items', color: AppColors.warning),
            const SizedBox(height: 8),
            if (list.isEmpty)
              SizedBox(height: 120, child: _emptyState(Icons.check_circle_outline, 'All products are moving actively.', AppColors.success))
            else
              for (final p in list)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 8),
                  child: Row(
                    children: [
                      Container(
                        padding: const EdgeInsets.all(9),
                        decoration: BoxDecoration(
                          color: AppColors.warning.withValues(alpha: 0.13),
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: const Icon(Icons.inventory_2_rounded, color: AppColors.warning, size: 18),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(p.productName,
                                style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 14),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis),
                            const SizedBox(height: 2),
                            Text(
                              '${p.categoryName} • Last sold: ${p.lastSoldDate ?? "Never"}',
                              style: TextStyle(fontSize: 11, color: muted),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(width: 8),
                      _pill('${Formatters.number(p.currentStock)} Pcs', AppColors.warning),
                    ],
                  ),
                ),
          ],
        ),
      );
    });
  }

  // ───────────────────────────── category distribution ─────────────────────────────

  Widget _buildCategoryDistributionCard(ReportProvider report, String symbol) {
    return Builder(builder: (context) {
      final list = report.categoryDistribution;
      final muted = _muted(context);
      final total = list.fold<double>(0, (a, c) => a + c.stockValue.toDouble());

      return _card(
        context,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _sectionTitle(context, Icons.category_rounded, 'Stock Value by Category', color: const Color(0xFF14B8A6)),
            const SizedBox(height: 8),
            if (list.isEmpty)
              SizedBox(height: 120, child: _emptyState(Icons.inventory_outlined, 'No stock data.', muted))
            else
              for (var i = 0; i < list.length; i++)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 8),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Container(
                            width: 10,
                            height: 10,
                            decoration: BoxDecoration(color: _palette[i % _palette.length], shape: BoxShape.circle),
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(list[i].categoryName,
                                style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 13.5),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis),
                          ),
                          Text(
                            Formatters.currency(list[i].stockValue, symbol: symbol),
                            style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 13.5),
                          ),
                        ],
                      ),
                      const SizedBox(height: 6),
                      _bar(total <= 0 ? 0 : list[i].stockValue.toDouble() / total, _palette[i % _palette.length]),
                      const SizedBox(height: 4),
                      Text(
                        '${list[i].count} SKUs • ${Formatters.number(list[i].totalQuantity)} Units • ${total <= 0 ? "0.0" : (list[i].stockValue.toDouble() / total * 100).toStringAsFixed(1)}% value',
                        style: TextStyle(fontSize: 11, color: muted),
                      ),
                    ],
                  ),
                ),
          ],
        ),
      );
    });
  }

  // ───────────────────────────── recent activity ─────────────────────────────

  Widget _buildRecentActivityCard(ReportProvider report, String symbol) {
    return Builder(builder: (context) {
      final list = report.recentActivity;
      final muted = _muted(context);
      return _card(
        context,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _sectionTitle(context, Icons.bolt_rounded, 'Recent Business Activity', color: AppColors.info),
            const SizedBox(height: 8),
            if (list.isEmpty)
              SizedBox(height: 120, child: _emptyState(Icons.history_toggle_off, 'No recent activities logged.', muted))
            else
              for (final act in list)
                Builder(builder: (context) {
                  Color color = AppColors.primary;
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
                    padding: const EdgeInsets.symmetric(vertical: 8),
                    child: Row(
                      children: [
                        Container(
                          padding: const EdgeInsets.all(9),
                          decoration: BoxDecoration(color: color.withValues(alpha: 0.13), shape: BoxShape.circle),
                          child: Icon(icon, color: color, size: 17),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text('${act.type}: ${act.reference}',
                                  style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 13.5),
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis),
                              const SizedBox(height: 2),
                              Text(act.date, style: TextStyle(fontSize: 11, color: muted)),
                            ],
                          ),
                        ),
                        const SizedBox(width: 8),
                        Text(
                          Formatters.currency(act.amount, symbol: symbol),
                          style: TextStyle(fontWeight: FontWeight.w800, fontSize: 13.5, color: color),
                        ),
                      ],
                    ),
                  );
                }),
          ],
        ),
      );
    });
  }

  // ───────────────────────────── shared helpers ─────────────────────────────

  bool _isDark(BuildContext c) => Theme.of(c).brightness == Brightness.dark;
  Color _muted(BuildContext c) => _isDark(c) ? Colors.white60 : Colors.black54;
  Color _gridColor(BuildContext c) => _isDark(c) ? Colors.white12 : Colors.black12;

  Widget _card(BuildContext context, {required Widget child, EdgeInsets padding = const EdgeInsets.all(20)}) {
    final dark = _isDark(context);
    return Container(
      width: double.infinity,
      padding: padding,
      decoration: BoxDecoration(
        color: Theme.of(context).cardColor,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: dark ? Colors.white10 : Colors.black.withValues(alpha: 0.05)),
        boxShadow: dark
            ? null
            : [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.05),
            blurRadius: 18,
            offset: const Offset(0, 6),
          ),
        ],
      ),
      child: child,
    );
  }

  Widget _sectionTitle(BuildContext context, IconData icon, String title, {required Color color, Widget? trailing}) {
    return Row(
      children: [
        Container(
          padding: const EdgeInsets.all(7),
          decoration: BoxDecoration(color: color.withValues(alpha: 0.13), borderRadius: BorderRadius.circular(10)),
          child: Icon(icon, color: color, size: 18),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: Text(title, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w800)),
        ),
        if (trailing != null) trailing,
      ],
    );
  }

  Widget _pill(String text, Color color) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(color: color.withValues(alpha: 0.13), borderRadius: BorderRadius.circular(20)),
      child: Text(text, style: TextStyle(color: color, fontSize: 11.5, fontWeight: FontWeight.w700)),
    );
  }

  Widget _bar(double fraction, Color color) {
    return ClipRRect(
      borderRadius: BorderRadius.circular(6),
      child: TweenAnimationBuilder<double>(
        tween: Tween(begin: 0, end: fraction.clamp(0.0, 1.0)),
        duration: const Duration(milliseconds: 700),
        curve: Curves.easeOutCubic,
        builder: (_, v, __) => LinearProgressIndicator(
          value: v,
          minHeight: 6,
          color: color,
          backgroundColor: color.withValues(alpha: 0.12),
        ),
      ),
    );
  }

  Widget _emptyState(IconData icon, String text, Color color) {
    return Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 36, color: color.withValues(alpha: 0.7)),
          const SizedBox(height: 8),
          Text(text, textAlign: TextAlign.center, style: TextStyle(color: color)),
        ],
      ),
    );
  }

  String _shortLabel(String label) => label.length > 5 ? label.substring(5) : label;

  /// Indian-style compact numbers: 1.2K, 3.4L, 2Cr.
  String _compact(double v) {
    String t(double x, String suffix) => '${x.toStringAsFixed(1).replaceAll(RegExp(r'\.0$'), '')}$suffix';
    final a = v.abs();
    if (a >= 10000000) return t(v / 10000000, 'Cr');
    if (a >= 100000) return t(v / 100000, 'L');
    if (a >= 1000) return t(v / 1000, 'K');
    return v.toStringAsFixed(0);
  }
}

// ───────────────────────────── small models / widgets ─────────────────────────────

class _Kpi {
  final String title;
  final double value;
  final String sub;
  final IconData icon;
  final Color color;
  const _Kpi(this.title, this.value, this.sub, this.icon, this.color);
}

class _ExpiryTile {
  final String label;
  final String count;
  final String sub;
  final IconData icon;
  final Color color;
  final String sheetTitle;
  final int days;
  const _ExpiryTile(this.label, this.count, this.sub, this.icon, this.color, this.sheetTitle, this.days);
}

/// Fade + slide-up entrance, staggered by [index].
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

/// Number that counts up from 0 on first show and animates between values.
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
      case 'Total Products': return Icons.inventory_2_rounded;
      case 'Total Inventory Value': return Icons.warehouse_rounded;
      case 'Net Profit': return Icons.monetization_on_rounded;
      case 'Cash Received': return Icons.payments_rounded;
      case 'Digital Received': return Icons.qr_code_2_rounded;
      case 'Total Purchases': return Icons.shopping_bag_rounded;
      case 'Total Expenses': return Icons.account_balance_wallet_rounded;
      case 'Customer Udhaar Dues': return Icons.person_search_rounded;
      case 'Supplier Dues': return Icons.local_shipping_rounded;
      default: return Icons.bar_chart_rounded;
    }
  }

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
    return CircleAvatar(
      radius: 20,
      backgroundColor: AppColors.primary.withValues(alpha: 0.1),
      backgroundImage: img,
      onBackgroundImageError: isNet ? (_, __) {} : null,
      child: img == null ? const Icon(Icons.inventory_2, size: 20, color: AppColors.primary) : null,
    );
  }

  @override
  Widget build(BuildContext context) {
    final size = MediaQuery.of(context).size;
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
                  Icon(_getIcon(widget.title), color: AppColors.primary),
                  const SizedBox(width: 10),
                  Text(widget.title, style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
                ],
              ),
              IconButton(
                icon: const Icon(Icons.close),
                onPressed: () => Navigator.pop(context),
              ),
            ],
          ),
          const Divider(),
          if (widget.title == 'Total Products') ...[
            Row(
              children: [
                Expanded(
                  child: TextField(
                    controller: _searchController,
                    decoration: InputDecoration(
                      hintText: 'Search products by name or SKU...',
                      prefixIcon: const Icon(Icons.search, size: 20),
                      isDense: true,
                      border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
                    ),
                    onChanged: (_) => setState(() {}),
                  ),
                ),
                const SizedBox(width: 8),
                DropdownButton<String>(
                  value: _stockFilter,
                  items: const [
                    DropdownMenuItem(value: 'all', child: Text('All Stock')),
                    DropdownMenuItem(value: 'in_stock', child: Text('In Stock')),
                    DropdownMenuItem(value: 'low_stock', child: Text('Low Stock')),
                    DropdownMenuItem(value: 'out_of_stock', child: Text('Out of Stock')),
                  ],
                  onChanged: (v) => setState(() => _stockFilter = v ?? 'all'),
                ),
                const SizedBox(width: 8),
                DropdownButton<String>(
                  value: _statusFilter,
                  items: const [
                    DropdownMenuItem(value: 'all', child: Text('All Status')),
                    DropdownMenuItem(value: 'active', child: Text('Active')),
                    DropdownMenuItem(value: 'inactive', child: Text('Inactive')),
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
                prefixIcon: const Icon(Icons.search, size: 20),
                isDense: true,
                border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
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

    if (widget.title == 'Total Products') {
      return Consumer<ProductProvider>(
        builder: (context, provider, _) {
          var items = provider.products;
          if (_stockFilter == 'in_stock') items = items.where((p) => p.currentStock > 0).toList();
          if (_stockFilter == 'low_stock') items = items.where((p) => p.isLowStock).toList();
          if (_stockFilter == 'out_of_stock') items = items.where((p) => p.isOutOfStock).toList();
          if (_statusFilter == 'active') items = items.where((p) => p.status == 'active').toList();
          if (_statusFilter == 'inactive') items = items.where((p) => p.status != 'active').toList();
          if (query.isNotEmpty) {
            items = items.where((p) => p.name.toLowerCase().contains(query) || (p.sku?.toLowerCase().contains(query) ?? false)).toList();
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
                title: Text(p.name, style: const TextStyle(fontWeight: FontWeight.bold)),
                subtitle: Text('SKU: ${p.sku ?? 'N/A'} | Stock: ${p.currentStock} ${p.unit}'),
                trailing: Text(Formatters.currency(p.sellingPrice, symbol: widget.symbol),
                    style: const TextStyle(fontWeight: FontWeight.w700, color: AppColors.success)),
              );
            },
          );
        },
      );
    } else if (widget.title == 'Total Inventory Value') {
      return Consumer<InventoryProvider>(
        builder: (context, provider, _) {
          var items = provider.transactions;
          if (query.isNotEmpty) {
            items = items.where((t) => (t.productName?.toLowerCase().contains(query) ?? false) || (t.productSku?.toLowerCase().contains(query) ?? false)).toList();
          }
          if (items.isEmpty) {
            return const Center(child: Text('No inventory records found'));
          }
          return ListView.separated(
            itemCount: items.length,
            separatorBuilder: (_, __) => const Divider(height: 1),
            itemBuilder: (context, index) {
              final t = items[index];
              return ListTile(
                leading: const Icon(Icons.warehouse, color: AppColors.primary),
                title: Text(t.productName ?? 'Product #${t.productId}', style: const TextStyle(fontWeight: FontWeight.bold)),
                subtitle: Text('Type: ${t.transactionType} | Qty: ${t.quantity}'),
                trailing: Text('${t.newBalance} in stock', style: const TextStyle(fontWeight: FontWeight.w700)),
              );
            },
          );
        },
      );
    } else if (widget.title == 'Net Profit' || widget.title == 'Cash Received' || widget.title == 'Digital Received') {
      return Consumer<SaleProvider>(
        builder: (context, provider, _) {
          var items = provider.sales;
          if (widget.title == 'Cash Received') {
            items = items.where((s) => s.paymentMethod.toLowerCase() == 'cash').toList();
          } else if (widget.title == 'Digital Received') {
            items = items.where((s) => s.paymentMethod.toLowerCase() != 'cash').toList();
          }
          if (query.isNotEmpty) {
            items = items.where((s) => s.invoiceNumber.toLowerCase().contains(query) || (s.customerName?.toLowerCase().contains(query) ?? false)).toList();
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
                leading: const Icon(Icons.receipt_long, color: AppColors.success),
                title: Text('Invoice #${s.invoiceNumber}', style: const TextStyle(fontWeight: FontWeight.bold)),
                subtitle: Text('Customer: ${s.customerName ?? 'Walk-in'} | Method: ${s.paymentMethod}'),
                trailing: Text(Formatters.currency(s.totalAmount, symbol: widget.symbol),
                    style: const TextStyle(fontWeight: FontWeight.w700, color: AppColors.success)),
              );
            },
          );
        },
      );
    } else if (widget.title == 'Total Purchases') {
      return Consumer<PurchaseProvider>(
        builder: (context, provider, _) {
          var items = provider.purchases;
          if (query.isNotEmpty) {
            items = items.where((p) => p.invoiceNumber.toLowerCase().contains(query) || (p.supplierName?.toLowerCase().contains(query) ?? false)).toList();
          }
          if (items.isEmpty) {
            return const Center(child: Text('No purchases found'));
          }
          return ListView.separated(
            itemCount: items.length,
            separatorBuilder: (_, __) => const Divider(height: 1),
            itemBuilder: (context, index) {
              final p = items[index];
              return ListTile(
                leading: const Icon(Icons.shopping_bag, color: Colors.indigo),
                title: Text('Purchase #${p.invoiceNumber}', style: const TextStyle(fontWeight: FontWeight.bold)),
                subtitle: Text('Supplier: ${p.supplierName ?? 'N/A'} | Date: ${p.purchaseDate}'),
                trailing: Text(Formatters.currency(p.grandTotal, symbol: widget.symbol),
                    style: const TextStyle(fontWeight: FontWeight.w700)),
              );
            },
          );
        },
      );
    } else if (widget.title == 'Total Expenses') {
      return Consumer<ExpenseProvider>(
        builder: (context, provider, _) {
          var items = provider.expenses;
          if (query.isNotEmpty) {
            items = items.where((e) => e.title.toLowerCase().contains(query) || (e.categoryName?.toLowerCase().contains(query) ?? false)).toList();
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
                leading: const Icon(Icons.account_balance_wallet, color: Colors.deepOrange),
                title: Text(e.title, style: const TextStyle(fontWeight: FontWeight.bold)),
                subtitle: Text('Category: ${e.categoryName} | Date: ${e.expenseDate}'),
                trailing: Text(Formatters.currency(e.amount, symbol: widget.symbol),
                    style: const TextStyle(fontWeight: FontWeight.w700, color: Colors.deepOrange)),
              );
            },
          );
        },
      );
    } else if (widget.title == 'Customer Udhaar Dues') {
      return Consumer<CustomerProvider>(
        builder: (context, provider, _) {
          var items = provider.customers.where((c) => c.balance > 0).toList();
          if (query.isNotEmpty) {
            items = items.where((c) => c.name.toLowerCase().contains(query) || (c.phone?.toLowerCase().contains(query) ?? false)).toList();
          }
          if (items.isEmpty) {
            return const Center(child: Text('No customer dues found'));
          }
          return ListView.separated(
            itemCount: items.length,
            separatorBuilder: (_, __) => const Divider(height: 1),
            itemBuilder: (context, index) {
              final c = items[index];
              return ListTile(
                leading: const Icon(Icons.person, color: AppColors.warning),
                title: Text(c.name, style: const TextStyle(fontWeight: FontWeight.bold)),
                subtitle: Text('Phone: ${c.phone ?? 'N/A'}'),
                trailing: Text(Formatters.currency(c.balance, symbol: widget.symbol),
                    style: const TextStyle(fontWeight: FontWeight.w700, color: AppColors.warning)),
              );
            },
          );
        },
      );
    } else if (widget.title == 'Supplier Dues') {
      return Consumer<SupplierProvider>(
        builder: (context, provider, _) {
          var items = provider.suppliers.where((s) => s.balance > 0).toList();
          if (query.isNotEmpty) {
            items = items.where((s) => s.name.toLowerCase().contains(query) || (s.phone?.toLowerCase().contains(query) ?? false)).toList();
          }
          if (items.isEmpty) {
            return const Center(child: Text('No supplier dues found'));
          }
          return ListView.separated(
            itemCount: items.length,
            separatorBuilder: (_, __) => const Divider(height: 1),
            itemBuilder: (context, index) {
              final s = items[index];
              return ListTile(
                leading: const Icon(Icons.local_shipping, color: Colors.teal),
                title: Text(s.name, style: const TextStyle(fontWeight: FontWeight.bold)),
                subtitle: Text('Phone: ${s.phone ?? 'N/A'}'),
                trailing: Text(Formatters.currency(s.balance, symbol: widget.symbol),
                    style: const TextStyle(fontWeight: FontWeight.w700, color: Colors.teal)),
              );
            },
          );
        },
      );
    }

    return const Center(child: Text('No details available'));
  }
}