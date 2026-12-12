import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';

import '../../components/app_layout.dart';
import '../../core/constants/app_colors.dart';
import '../../core/utils/formatters.dart';
import '../../core/utils/responsive.dart';
import '../../providers/auth_provider.dart';
import '../../providers/settings_provider.dart';
import '../../providers/staff_dashboard_provider.dart';
import '../../routes/app_routes.dart';

/// Staff Dashboard — Royal Executive Theme (Deep Indigo & Royal Gold Accents)
/// Displays staff-specific metrics, 4 KPI cards, Quick Actions, Pending Stock Receiving list, and My Recent Activity.
class StaffDashboardScreen extends StatefulWidget {
  const StaffDashboardScreen({super.key});

  @override
  State<StaffDashboardScreen> createState() => _StaffDashboardScreenState();
}

class _StaffDashboardScreenState extends State<StaffDashboardScreen> {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _refresh();
    });
  }

  String _greeting() {
    final h = DateTime.now().hour;
    if (h < 12) return 'Good Morning';
    if (h < 17) return 'Good Afternoon';
    return 'Good Evening';
  }

  Future<void> _refresh() async {
    final auth = Provider.of<AuthProvider>(context, listen: false);
    final staffId = auth.currentUser?.id ?? 0;
    await Provider.of<StaffDashboardProvider>(context, listen: false)
        .loadData(staffId);
  }

  @override
  Widget build(BuildContext context) {
    final auth = Provider.of<AuthProvider>(context);
    final settings = Provider.of<SettingsProvider>(context);
    final staffDash = Provider.of<StaffDashboardProvider>(context);
    final symbol = settings.currencySymbol;
    final desktop = Responsive.isDesktop(context);
    final userName = auth.currentUser?.name ?? 'Staff';
    final data = staffDash.data;
    final firstLoad = staffDash.isLoading && data == null;

    var section = 0;

    return AppLayout(
      currentRoute: AppRoutes.dashboard,
      title: 'Staff Portal & Operations',
      body: firstLoad
          ? const Center(child: CircularProgressIndicator())
          : RefreshIndicator(
              onRefresh: _refresh,
              child: SingleChildScrollView(
                physics: const AlwaysScrollableScrollPhysics(),
                padding: const EdgeInsets.only(bottom: 28),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    if (staffDash.isLoading)
                      Padding(
                        padding: const EdgeInsets.only(bottom: 10),
                        child: ClipRRect(
                          borderRadius:
                              const BorderRadius.all(Radius.circular(8)),
                          child: LinearProgressIndicator(
                            minHeight: 3,
                            color: Theme.of(context).colorScheme.primary,
                            backgroundColor: Theme.of(context)
                                .colorScheme
                                .primary
                                .withValues(alpha: 0.16),
                          ),
                        ),
                      ),

                    // 1. Royal Executive Header Banner
                    _Reveal(
                      index: section++,
                      child: _buildHeaderBanner(context, userName, data, symbol),
                    ),
                    const SizedBox(height: 18),

                    // 2. 4 Primary KPI Cards
                    _Reveal(
                      index: section++,
                      child: _build4KpiCards(context, data, symbol),
                    ),
                    const SizedBox(height: 22),

                    // 3. Quick Actions Grid
                    _Reveal(
                      index: section++,
                      child: _buildQuickActionsGrid(context),
                    ),
                    const SizedBox(height: 22),

                    // 4. Pending Stock Receiving List & Recent Activity
                    _Reveal(
                      index: section++,
                      child: desktop
                          ? Row(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Expanded(
                                  flex: 3,
                                  child: _buildPendingReceivingList(
                                    context,
                                    staffDash,
                                  ),
                                ),
                                const SizedBox(width: 18),
                                Expanded(
                                  flex: 2,
                                  child: _buildMyRecentActivity(
                                    context,
                                    staffDash,
                                  ),
                                ),
                              ],
                            )
                          : Column(
                              children: [
                                _buildPendingReceivingList(context, staffDash),
                                const SizedBox(height: 18),
                                _buildMyRecentActivity(context, staffDash),
                              ],
                            ),
                    ),
                    const SizedBox(height: 22),

                    // 5. Low Stock Alerts & Recent Sales Summary
                    _Reveal(
                      index: section++,
                      child: desktop
                          ? Row(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Expanded(
                                  child: _buildLowStockSection(
                                    context,
                                    staffDash,
                                  ),
                                ),
                                const SizedBox(width: 18),
                                Expanded(
                                  child: _buildMyRecentSales(
                                    context,
                                    staffDash,
                                    symbol,
                                  ),
                                ),
                              ],
                            )
                          : Column(
                              children: [
                                _buildLowStockSection(context, staffDash),
                                const SizedBox(height: 18),
                                _buildMyRecentSales(context, staffDash, symbol),
                              ],
                            ),
                    ),
                  ],
                ),
              ),
            ),
    );
  }

  // ─────────────────── 1. 2026 Primary Header Banner ───────────────────
  Widget _buildHeaderBanner(
    BuildContext context,
    String userName,
    StaffDashboardData? data,
    String symbol,
  ) {
    final dateStr = DateFormat('EEEE, MMM d, yyyy').format(DateTime.now());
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
              right: -40,
              top: -50,
              child: Container(
                width: 180,
                height: 180,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: Colors.white.withValues(alpha: 0.12),
                ),
              ),
            ),
            Positioned(
              left: -30,
              bottom: -60,
              child: Container(
                width: 160,
                height: 160,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: Colors.white.withValues(alpha: 0.06),
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.all(24),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                Flexible(
                                  child: Text(
                                    '${_greeting()}, $userName',
                                    style: const TextStyle(
                                      color: Colors.white,
                                      fontSize: 17.5,
                                      fontWeight: FontWeight.w800,
                                    ),
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                ),
                                const SizedBox(width: 8),
                                Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 10,
                                    vertical: 3.5,
                                  ),
                                  decoration: BoxDecoration(
                                    color: Colors.white.withValues(alpha: 0.2),
                                    borderRadius: BorderRadius.circular(20),
                                    border: Border.all(
                                      color: Colors.white.withValues(alpha: 0.35),
                                    ),
                                  ),
                                  child: const Text(
                                    'STAFF',
                                    style: TextStyle(
                                      color: Colors.white,
                                      fontSize: 10.5,
                                      fontWeight: FontWeight.w800,
                                      letterSpacing: 0.8,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 4),
                            Text(
                              dateStr,
                              style: TextStyle(
                                color: Colors.white.withValues(alpha: 0.84),
                                fontSize: 12.5,
                                fontWeight: FontWeight.w500,
                              ),
                            ),
                          ],
                        ),
                      ),
                      Container(
                        padding: const EdgeInsets.all(10),
                        decoration: BoxDecoration(
                          color: Colors.white.withValues(alpha: 0.16),
                          borderRadius: BorderRadius.circular(14),
                          border: Border.all(
                            color: Colors.white.withValues(alpha: 0.3),
                          ),
                        ),
                        child: const Icon(
                          Icons.badge_rounded,
                          color: Colors.white,
                          size: 24,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 20),
                  Text(
                    "MY SHIFT TODAY SUMMARY",
                    style: TextStyle(
                      color: Colors.white.withValues(alpha: 0.86),
                      fontSize: 11,
                      letterSpacing: 1.4,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Wrap(
                    crossAxisAlignment: WrapCrossAlignment.center,
                    spacing: 10,
                    runSpacing: 4,
                    children: [
                      _CountUp(
                        value: data?.todaySalesTotal ?? 0,
                        format: (v) => Formatters.currency(v, symbol: symbol),
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 34,
                          fontWeight: FontWeight.w900,
                          height: 1.1,
                        ),
                      ),
                      Text(
                        'Total Shift Collection',
                        style: TextStyle(
                          color: Colors.white.withValues(alpha: 0.75),
                          fontSize: 12,
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  // ─────────────────── 2. 4 Primary KPI Cards ───────────────────
  Widget _build4KpiCards(
    BuildContext context,
    StaffDashboardData? data,
    String symbol,
  ) {
    if (data == null) return const SizedBox.shrink();

    final kpis = <_KpiItem>[
      _KpiItem(
        title: "My Today's Bills",
        value: '${data.todaySalesCount}',
        unit: 'Bills Processed',
        icon: Icons.receipt_long_rounded,
        color: AppColors.primary,
        bgColor: AppColors.primary.withValues(alpha: 0.12),
      ),
      _KpiItem(
        title: "My Today's Collection",
        value: Formatters.currency(data.todaySalesTotal, symbol: symbol),
        unit: 'Cash + Digital',
        icon: Icons.point_of_sale_rounded,
        color: AppColors.success,
        bgColor: AppColors.success.withValues(alpha: 0.12),
      ),
      _KpiItem(
        title: 'Pending Receiving',
        value: '${data.pendingReceivingCount}',
        unit: 'Orders Awaiting Arrival',
        icon: Icons.local_shipping_rounded,
        color: Colors.teal,
        bgColor: Colors.teal.withValues(alpha: 0.12),
      ),
      _KpiItem(
        title: 'Low Stock Alerts',
        value: '${data.lowStockCount}',
        unit: 'Items Require Restock',
        icon: Icons.warning_amber_rounded,
        color: AppColors.warning,
        bgColor: AppColors.warning.withValues(alpha: 0.12),
      ),
    ];

    return LayoutBuilder(
      builder: (context, c) {
        final w = c.maxWidth;
        final cols = w >= 900 ? 4 : (w >= 540 ? 2 : 1);
        return GridView.builder(
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
            crossAxisCount: cols,
            crossAxisSpacing: 12,
            mainAxisSpacing: 12,
            mainAxisExtent: 122,
          ),
          itemCount: kpis.length,
          itemBuilder: (context, i) => _renderKpiCard(context, kpis[i]),
        );
      },
    );
  }

  Widget _renderKpiCard(BuildContext context, _KpiItem k) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: Theme.of(context).cardColor,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(
          color: dark ? Colors.white12 : Colors.black.withValues(alpha: 0.06),
        ),
        boxShadow: dark
            ? null
            : [
                BoxShadow(
                  color: Colors.black.withValues(alpha: 0.04),
                  blurRadius: 14,
                  offset: const Offset(0, 5),
                ),
              ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                  color: k.bgColor,
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Icon(k.icon, color: k.color, size: 20),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  k.title,
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                    color: dark ? Colors.white70 : Colors.black87,
                  ),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: Text(
              k.value,
              style: TextStyle(
                fontSize: 22,
                fontWeight: FontWeight.w800,
                color: k.color,
              ),
            ),
          ),
          const SizedBox(height: 2),
          Text(
            k.unit,
            style: TextStyle(
              fontSize: 11,
              color: dark ? Colors.white54 : Colors.black54,
            ),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
        ],
      ),
    );
  }

  // ─────────────────── 3. Quick Actions Grid ───────────────────
  Widget _buildQuickActionsGrid(BuildContext context) {
    final actions = [
      _QuickAction(
        label: 'New Sale (POS)',
        icon: Icons.add_shopping_cart_rounded,
        color: AppColors.success,
        route: AppRoutes.sales,
      ),
      _QuickAction(
        label: 'Receive Stock',
        icon: Icons.move_to_inbox_rounded,
        color: Colors.teal,
        route: AppRoutes.staffReceiving,
      ),
      _QuickAction(
        label: 'Stock Lookup',
        icon: Icons.inventory_2_rounded,
        color: AppColors.primary,
        route: AppRoutes.inventory,
      ),
      _QuickAction(
        label: 'Add Customer Payment',
        icon: Icons.payments_rounded,
        color: AppColors.info,
        route: AppRoutes.customers,
      ),
    ];

    return _card(
      context,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _sectionTitle(
            context,
            Icons.flash_on_rounded,
            'Quick Actions',
            color: Theme.of(context).colorScheme.primary,
          ),
          const SizedBox(height: 14),
          LayoutBuilder(
            builder: (context, c) {
              return Wrap(
                spacing: 12,
                runSpacing: 12,
                children: [
                  for (final a in actions)
                    InkWell(
                      onTap: () => Navigator.pushNamed(context, a.route),
                      borderRadius: BorderRadius.circular(16),
                      child: Container(
                        width: c.maxWidth >= 600 ? 128 : (c.maxWidth - 24) / 2,
                        padding: const EdgeInsets.symmetric(
                          vertical: 16,
                          horizontal: 10,
                        ),
                        decoration: BoxDecoration(
                          color: a.color.withValues(alpha: 0.08),
                          borderRadius: BorderRadius.circular(16),
                          border: Border.all(
                            color: a.color.withValues(alpha: 0.3),
                            width: 1.2,
                          ),
                        ),
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Container(
                              padding: const EdgeInsets.all(10),
                              decoration: BoxDecoration(
                                color: a.color.withValues(alpha: 0.16),
                                shape: BoxShape.circle,
                              ),
                              child: Icon(a.icon, color: a.color, size: 24),
                            ),
                            const SizedBox(height: 10),
                            Text(
                              a.label,
                              textAlign: TextAlign.center,
                              style: TextStyle(
                                fontWeight: FontWeight.w700,
                                fontSize: 12,
                                color: a.color,
                              ),
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ],
                        ),
                      ),
                    ),
                ],
              );
            },
          ),
        ],
      ),
    );
  }

  // ─────────────────── 4. Pending Stock Receiving List ───────────────────
  Widget _buildPendingReceivingList(
    BuildContext context,
    StaffDashboardProvider staffDash,
  ) {
    final muted = _muted(context);
    final list = staffDash.pendingReceiving;

    return _card(
      context,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _sectionTitle(
            context,
            Icons.move_to_inbox_rounded,
            'Pending Stock Receiving',
            color: Colors.teal,
            trailing: TextButton.icon(
              icon: const Icon(Icons.arrow_forward_rounded, size: 16),
              label: const Text('View All'),
              onPressed: () =>
                  Navigator.pushNamed(context, AppRoutes.staffReceiving),
            ),
          ),
          const SizedBox(height: 10),
          if (list.isEmpty)
            SizedBox(
              height: 120,
              child: _emptyState(
                Icons.check_circle_outline_rounded,
                'No incoming shipments pending arrival.',
                AppColors.success,
              ),
            )
          else
            for (final item in list)
              Container(
                margin: const EdgeInsets.symmetric(vertical: 5),
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: Colors.teal.withValues(alpha: 0.05),
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(
                    color: Colors.teal.withValues(alpha: 0.18),
                  ),
                ),
                child: Row(
                  children: [
                    Container(
                      padding: const EdgeInsets.all(10),
                      decoration: BoxDecoration(
                        color: Colors.teal.withValues(alpha: 0.14),
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: const Icon(
                        Icons.inventory_2_outlined,
                        color: Colors.teal,
                        size: 20,
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            item.productName,
                            style: const TextStyle(
                              fontWeight: FontWeight.w700,
                              fontSize: 13.5,
                            ),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                          const SizedBox(height: 3),
                          Text(
                            'PO #: ${item.orderNumber}${item.supplierName != null ? " • ${item.supplierName}" : ""}',
                            style: TextStyle(fontSize: 11.5, color: muted),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 8),
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.end,
                      children: [
                        Text(
                          '${item.remaining.toStringAsFixed(0)} Pcs',
                          style: const TextStyle(
                            fontWeight: FontWeight.w800,
                            color: Colors.teal,
                            fontSize: 13,
                          ),
                        ),
                        const SizedBox(height: 4),
                        ElevatedButton(
                          style: ElevatedButton.styleFrom(
                            backgroundColor: AppColors.success,
                            foregroundColor: Colors.white,
                            padding: const EdgeInsets.symmetric(
                              horizontal: 12,
                              vertical: 4,
                            ),
                            visualDensity: VisualDensity.compact,
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(8),
                            ),
                          ),
                          onPressed: () => Navigator.pushNamed(
                            context,
                            AppRoutes.staffReceiving,
                          ),
                          child: const Text('Receive'),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
        ],
      ),
    );
  }

  // ─────────────────── 5. My Recent Activity ───────────────────
  Widget _buildMyRecentActivity(
    BuildContext context,
    StaffDashboardProvider staffDash,
  ) {
    final muted = _muted(context);
    final list = staffDash.recentActivities;

    return _card(
      context,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _sectionTitle(
            context,
            Icons.history_rounded,
            'My Recent Activity',
            color: AppColors.info,
          ),
          const SizedBox(height: 10),
          if (list.isEmpty)
            SizedBox(
              height: 120,
              child: _emptyState(
                Icons.history_toggle_off_rounded,
                'No activity logged yet today.',
                muted,
              ),
            )
          else
            for (final act in list.take(6))
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 6),
                child: Row(
                  children: [
                    Container(
                      padding: const EdgeInsets.all(7),
                      decoration: BoxDecoration(
                        color: AppColors.info.withValues(alpha: 0.12),
                        shape: BoxShape.circle,
                      ),
                      child: const Icon(
                        Icons.bolt_rounded,
                        color: AppColors.info,
                        size: 15,
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            act.activityType
                                .replaceAll('_', ' ')
                                .toUpperCase(),
                            style: const TextStyle(
                              fontWeight: FontWeight.w700,
                              fontSize: 12.5,
                            ),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                          if (act.details != null)
                            Text(
                              act.details!,
                              style: TextStyle(fontSize: 11, color: muted),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                        ],
                      ),
                    ),
                    Text(
                      act.createdAt.length >= 10
                          ? act.createdAt.substring(0, 10)
                          : '',
                      style: TextStyle(fontSize: 10.5, color: muted),
                    ),
                  ],
                ),
              ),
        ],
      ),
    );
  }

  // ─────────────────── Low Stock Section ───────────────────
  Widget _buildLowStockSection(
    BuildContext context,
    StaffDashboardProvider staffDash,
  ) {
    final list = staffDash.lowStockAlerts;

    return _card(
      context,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _sectionTitle(
            context,
            Icons.warning_amber_rounded,
            'Low Stock Alerts',
            color: AppColors.warning,
          ),
          const SizedBox(height: 10),
          if (list.isEmpty)
            SizedBox(
              height: 100,
              child: _emptyState(
                Icons.check_circle_outline_rounded,
                'All items are adequately stocked.',
                AppColors.success,
              ),
            )
          else
            for (final p in list.take(5))
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 5),
                child: Row(
                  children: [
                    Icon(
                      Icons.inventory_2_outlined,
                      color: AppColors.warning,
                      size: 18,
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text(
                        p.name,
                        style: const TextStyle(
                          fontWeight: FontWeight.w600,
                          fontSize: 13,
                        ),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                    _pillWidget(
                      '${p.currentStock.toStringAsFixed(0)} ${p.unit} left',
                      p.currentStock <= 0
                          ? AppColors.danger
                          : AppColors.warning,
                    ),
                  ],
                ),
              ),
        ],
      ),
    );
  }

  // ─────────────────── My Recent Sales Section ───────────────────
  Widget _buildMyRecentSales(
    BuildContext context,
    StaffDashboardProvider staffDash,
    String symbol,
  ) {
    final muted = _muted(context);
    final list = staffDash.recentSales;

    return _card(
      context,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _sectionTitle(
            context,
            Icons.receipt_long_rounded,
            'My Recent Sales',
            color: AppColors.success,
          ),
          const SizedBox(height: 10),
          if (list.isEmpty)
            SizedBox(
              height: 100,
              child: _emptyState(
                Icons.receipt_outlined,
                'No sales recorded today.',
                muted,
              ),
            )
          else
            for (final s in list.take(5))
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 5),
                child: Row(
                  children: [
                    const Icon(
                      Icons.receipt_outlined,
                      color: AppColors.success,
                      size: 18,
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text(
                        '#${s.invoiceNumber}${s.customerName != null ? " — ${s.customerName}" : ""}',
                        style: const TextStyle(
                          fontWeight: FontWeight.w600,
                          fontSize: 12.5,
                        ),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                    const SizedBox(width: 6),
                    _pricingTypeBadge(s.pricingType),
                    const SizedBox(width: 8),
                    Text(
                      Formatters.currency(s.grandTotal, symbol: symbol),
                      style: const TextStyle(
                        fontWeight: FontWeight.w800,
                        fontSize: 12.5,
                        color: AppColors.success,
                      ),
                    ),
                  ],
                ),
              ),
        ],
      ),
    );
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

  // ─────────────────── Helpers ───────────────────
  bool _isDark(BuildContext c) => Theme.of(c).brightness == Brightness.dark;
  Color _muted(BuildContext c) =>
      _isDark(c) ? Colors.white60 : Colors.black54;

  Widget _card(
    BuildContext context, {
    required Widget child,
    EdgeInsets padding = const EdgeInsets.all(20),
  }) {
    final dark = _isDark(context);
    return Container(
      width: double.infinity,
      padding: padding,
      decoration: BoxDecoration(
        color: Theme.of(context).cardColor,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(
          color: dark ? Colors.white12 : Colors.black.withValues(alpha: 0.05),
        ),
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

  Widget _sectionTitle(
    BuildContext context,
    IconData icon,
    String title, {
    required Color color,
    Widget? trailing,
  }) {
    return Row(
      children: [
        Container(
          padding: const EdgeInsets.all(7),
          decoration: BoxDecoration(
            color: color.withValues(alpha: 0.13),
            borderRadius: BorderRadius.circular(10),
          ),
          child: Icon(icon, color: color, size: 18),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: Text(
            title,
            style: const TextStyle(fontSize: 15.5, fontWeight: FontWeight.w800),
          ),
        ),
        if (trailing != null) trailing,
      ],
    );
  }

  Widget _pillWidget(String text, Color color) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
        decoration: BoxDecoration(
          color: color.withValues(alpha: 0.13),
          borderRadius: BorderRadius.circular(20),
        ),
        child: Text(
          text,
          style: TextStyle(
            color: color,
            fontSize: 11,
            fontWeight: FontWeight.w700,
          ),
        ),
      );

  Widget _emptyState(IconData icon, String text, Color color) => Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 30, color: color.withValues(alpha: 0.7)),
            const SizedBox(height: 6),
            Text(
              text,
              textAlign: TextAlign.center,
              style: TextStyle(color: color, fontSize: 12),
            ),
          ],
        ),
      );
}

// ─────────────────── Small Data Models ───────────────────

class _KpiItem {
  final String title;
  final String value;
  final String unit;
  final IconData icon;
  final Color color;
  final Color bgColor;

  const _KpiItem({
    required this.title,
    required this.value,
    required this.unit,
    required this.icon,
    required this.color,
    required this.bgColor,
  });
}

class _QuickAction {
  final String label;
  final IconData icon;
  final Color color;
  final String route;

  const _QuickAction({
    required this.label,
    required this.icon,
    required this.color,
    required this.route,
  });
}

// ─────────────────── Animation Widgets ───────────────────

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
