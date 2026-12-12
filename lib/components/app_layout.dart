import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../core/constants/app_colors.dart';
import '../core/constants/app_constants.dart';
import '../core/localization/app_localizations.dart';
import '../core/utils/responsive.dart';
import '../core/widgets/notification_sheet.dart';
import '../providers/auth_provider.dart';
import '../providers/localization_provider.dart';
import '../providers/settings_provider.dart';
import '../providers/theme_provider.dart';
import '../routes/app_routes.dart';
import '../services/torch_service.dart';

class NavigationItem {
  final String title;
  final IconData icon;
  final IconData selectedIcon;
  final String route;
  final String section;
  final bool adminOnly;

  const NavigationItem({
    required this.title,
    required this.icon,
    IconData? selectedIcon,
    required this.route,
    this.section = 'CORE',
    this.adminOnly = false,
  }) : selectedIcon = selectedIcon ?? icon;
}

class AppLayout extends StatefulWidget {
  final String currentRoute;
  final String title;
  final Widget body;
  final List<Widget>? actions;
  final Widget? floatingActionButton;

  const AppLayout({
    super.key,
    required this.currentRoute,
    required this.title,
    required this.body,
    this.actions,
    this.floatingActionButton,
  });

  @override
  State<AppLayout> createState() => _AppLayoutState();
}

class _AppLayoutState extends State<AppLayout> {
  final TorchService _torchService = TorchService();

  @override
  void initState() {
    super.initState();
    _torchService.initialize(
      isEnabled: () {
        if (!mounted) return false;
        try {
          return Provider.of<SettingsProvider>(context, listen: false)
              .shakeToFlashlight;
        } catch (_) {
          return false;
        }
      },
    );
  }

  @override
  void dispose() {
    _torchService.dispose();
    super.dispose();
  }

  List<NavigationItem> _getNavItems(BuildContext context) {
    return [
      NavigationItem(
        title: context.tr('dashboard'),
        icon: Icons.space_dashboard_outlined,
        selectedIcon: Icons.space_dashboard_rounded,
        route: AppRoutes.dashboard,
        section: 'OVERVIEW',
      ),
      NavigationItem(
        title: context.tr('sales'),
        icon: Icons.point_of_sale_outlined,
        selectedIcon: Icons.point_of_sale_rounded,
        route: AppRoutes.sales,
        section: 'COMMERCE',
      ),
      NavigationItem(
        title: context.tr('customers'),
        icon: Icons.people_outline_rounded,
        selectedIcon: Icons.people_rounded,
        route: AppRoutes.customers,
        section: 'COMMERCE',
      ),
      NavigationItem(
        title: context.tr('discounts'),
        icon: Icons.local_offer_outlined,
        selectedIcon: Icons.local_offer_rounded,
        route: AppRoutes.discounts,
        section: 'COMMERCE',
        adminOnly: true,
      ),
      NavigationItem(
        title: context.tr('products'),
        icon: Icons.inventory_2_outlined,
        selectedIcon: Icons.inventory_2_rounded,
        route: AppRoutes.products,
        section: 'CATALOG & STOCK',
      ),
      NavigationItem(
        title: context.tr('categories'),
        icon: Icons.category_outlined,
        selectedIcon: Icons.category_rounded,
        route: AppRoutes.categories,
        section: 'CATALOG & STOCK',
      ),
      NavigationItem(
        title: context.tr('inventory'),
        icon: Icons.warehouse_outlined,
        selectedIcon: Icons.warehouse_rounded,
        route: AppRoutes.inventory,
        section: 'CATALOG & STOCK',
      ),
      NavigationItem(
        title: 'Stock Receiving',
        icon: Icons.move_to_inbox_outlined,
        selectedIcon: Icons.move_to_inbox_rounded,
        route: AppRoutes.staffReceiving,
        section: 'CATALOG & STOCK',
      ),
      NavigationItem(
        title: context.tr('purchases'),
        icon: Icons.shopping_bag_outlined,
        selectedIcon: Icons.shopping_bag_rounded,
        route: AppRoutes.purchases,
        section: 'PROCUREMENT',
        adminOnly: true,
      ),
      NavigationItem(
        title: context.tr('suppliers'),
        icon: Icons.local_shipping_outlined,
        selectedIcon: Icons.local_shipping_rounded,
        route: AppRoutes.suppliers,
        section: 'PROCUREMENT',
        adminOnly: true,
      ),
      NavigationItem(
        title: context.tr('expenses'),
        icon: Icons.account_balance_wallet_outlined,
        selectedIcon: Icons.account_balance_wallet_rounded,
        route: AppRoutes.expenses,
        section: 'FINANCE & INSIGHTS',
        adminOnly: true,
      ),
      NavigationItem(
        title: context.tr('reports'),
        icon: Icons.bar_chart_outlined,
        selectedIcon: Icons.bar_chart_rounded,
        route: AppRoutes.reports,
        section: 'FINANCE & INSIGHTS',
        adminOnly: true,
      ),
      NavigationItem(
        title: context.tr('gst_calculator'),
        icon: Icons.calculate_outlined,
        selectedIcon: Icons.calculate_rounded,
        route: AppRoutes.gstCalculator,
        section: 'FINANCE & INSIGHTS',
      ),
      NavigationItem(
        title: context.tr('discount_reports'),
        icon: Icons.discount_outlined,
        selectedIcon: Icons.discount_rounded,
        route: AppRoutes.discountReports,
        section: 'FINANCE & INSIGHTS',
        adminOnly: true,
      ),
      NavigationItem(
        title: context.tr('gst_reports'),
        icon: Icons.receipt_long_outlined,
        selectedIcon: Icons.receipt_long_rounded,
        route: AppRoutes.gstReports,
        section: 'FINANCE & INSIGHTS',
        adminOnly: true,
      ),
      NavigationItem(
        title: context.tr('settings'),
        icon: Icons.settings_outlined,
        selectedIcon: Icons.settings_rounded,
        route: AppRoutes.settings,
        section: 'SYSTEM',
        adminOnly: true,
      ),
    ];
  }

  void _navigateTo(BuildContext context, String route) {
    if (widget.currentRoute == route) return;
    Navigator.pushReplacementNamed(context, route);
  }

  int _mobileNavIndex() {
    switch (widget.currentRoute) {
      case AppRoutes.dashboard:
        return 0;
      case AppRoutes.sales:
        return 1;
      case AppRoutes.inventory:
        return 2;
      case AppRoutes.products:
        return 3;
      default:
        return 4;
    }
  }

  @override
  Widget build(BuildContext context) {
    final auth = Provider.of<AuthProvider>(context);
    Provider.of<LocalizationProvider>(context); // watch language changes
    final isDesktop = Responsive.isDesktop(context);
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final primary = Theme.of(context).colorScheme.primary;
    final accent = Theme.of(context).colorScheme.secondary;

    final navItems = _getNavItems(context);
    final filteredNavItems = navItems.where((item) {
      if (item.adminOnly && !auth.isAdmin) return false;
      return true;
    }).toList();

    return Scaffold(
      appBar: AppBar(
        elevation: 0,
        scrolledUnderElevation: 0,
        toolbarHeight: 64,
        backgroundColor: isDark ? const Color(0xFF0B1120) : Colors.white,
        foregroundColor: isDark ? Colors.white : AppColors.textPrimary,
        surfaceTintColor: Colors.transparent,
        title: Row(
          children: [
            Flexible(
              child: Text(
                widget.title,
                style: const TextStyle(
                  fontWeight: FontWeight.w800,
                  fontSize: 18,
                  letterSpacing: -0.3,
                ),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
            ),
            if (isDesktop) ...[
              const SizedBox(width: 10),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 3.5),
                decoration: BoxDecoration(
                  color: primary.withValues(alpha: isDark ? 0.18 : 0.08),
                  borderRadius: BorderRadius.circular(20),
                  border: Border.all(
                    color: primary.withValues(alpha: 0.22),
                  ),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Container(
                      width: 6,
                      height: 6,
                      decoration: const BoxDecoration(
                        color: AppColors.success,
                        shape: BoxShape.circle,
                      ),
                    ),
                    const SizedBox(width: 6),
                    Text(
                      auth.isAdmin ? 'Admin Console' : 'Staff Portal',
                      style: TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w700,
                        color: isDark ? Colors.white70 : primary,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ],
        ),
        bottom: PreferredSize(
          preferredSize: const Size.fromHeight(1),
          child: Container(
            height: 1,
            color: isDark
                ? Colors.white.withValues(alpha: 0.07)
                : AppColors.border,
          ),
        ),
        actions: [
          const NotificationBellIcon(),
          const SizedBox(width: 4),
          if (widget.actions != null) ...widget.actions!,
          const SizedBox(width: 4),
          PopupMenuButton<String>(
            offset: const Offset(0, 52),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(18),
            ),
            icon: Container(
              padding: const EdgeInsets.all(2),
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                gradient: LinearGradient(
                  colors: [primary, accent],
                ),
              ),
              child: CircleAvatar(
                radius: 16,
                backgroundColor: isDark ? const Color(0xFF0F172A) : Colors.white,
                child: Text(
                  auth.currentUser?.name.isNotEmpty == true
                      ? auth.currentUser!.name[0].toUpperCase()
                      : 'U',
                  style: TextStyle(
                    color: primary,
                    fontWeight: FontWeight.w900,
                    fontSize: 13.5,
                  ),
                ),
              ),
            ),
            onSelected: (value) async {
              if (value == 'profile') {
                Navigator.pushNamed(context, AppRoutes.profile);
              } else if (value == 'logout') {
                await auth.logout();
                if (context.mounted) {
                  Navigator.pushReplacementNamed(context, AppRoutes.login);
                }
              }
            },
            itemBuilder: (context) => [
              PopupMenuItem(
                enabled: false,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      auth.currentUser?.name ?? 'User',
                      style: const TextStyle(fontWeight: FontWeight.w800),
                    ),
                    Text(
                      auth.currentUser?.email ?? '',
                      style: TextStyle(
                        fontSize: 12,
                        color: isDark ? Colors.white60 : AppColors.textMuted,
                      ),
                    ),
                    const SizedBox(height: 8),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 4,
                      ),
                      decoration: BoxDecoration(
                        gradient: LinearGradient(colors: [primary, accent]),
                        borderRadius: BorderRadius.circular(20),
                      ),
                      child: Text(
                        auth.currentUser?.roleName ?? 'Staff',
                        style: const TextStyle(
                          fontSize: 10.5,
                          fontWeight: FontWeight.w700,
                          color: Colors.white,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              const PopupMenuDivider(),
              const PopupMenuItem(
                value: 'profile',
                child: Row(
                  children: [
                    Icon(Icons.person_outline_rounded, size: 19),
                    SizedBox(width: 10),
                    Text('My Profile'),
                  ],
                ),
              ),
              const PopupMenuItem(
                value: 'logout',
                child: Row(
                  children: [
                    Icon(Icons.logout_rounded, size: 19, color: AppColors.danger),
                    SizedBox(width: 10),
                    Text(
                      'Logout',
                      style: TextStyle(
                        color: AppColors.danger,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(width: 10),
        ],
      ),
      drawer: isDesktop
          ? null
          : Drawer(
              width: 284,
              backgroundColor: isDark ? const Color(0xFF0B1120) : Colors.white,
              shape: const RoundedRectangleBorder(
                borderRadius: BorderRadius.horizontal(
                  right: Radius.circular(24),
                ),
              ),
              child: _buildSidebar(context, filteredNavItems, auth),
            ),
      bottomNavigationBar: isDesktop
          ? null
          : Builder(
              builder: (ctx) => Container(
                decoration: BoxDecoration(
                  border: Border(
                    top: BorderSide(
                      color: isDark
                          ? Colors.white.withValues(alpha: 0.08)
                          : AppColors.border,
                    ),
                  ),
                ),
                child: NavigationBar(
                  selectedIndex: _mobileNavIndex(),
                  onDestinationSelected: (idx) {
                    switch (idx) {
                      case 0:
                        _navigateTo(ctx, AppRoutes.dashboard);
                        break;
                      case 1:
                        _navigateTo(ctx, AppRoutes.sales);
                        break;
                      case 2:
                        _navigateTo(ctx, AppRoutes.inventory);
                        break;
                      case 3:
                        _navigateTo(ctx, AppRoutes.products);
                        break;
                      case 4:
                        Scaffold.of(ctx).openDrawer();
                        break;
                    }
                  },
                  destinations: const [
                    NavigationDestination(
                      icon: Icon(Icons.space_dashboard_outlined),
                      selectedIcon: Icon(Icons.space_dashboard_rounded),
                      label: 'Home',
                    ),
                    NavigationDestination(
                      icon: Icon(Icons.point_of_sale_outlined),
                      selectedIcon: Icon(Icons.point_of_sale_rounded),
                      label: 'POS',
                    ),
                    NavigationDestination(
                      icon: Icon(Icons.warehouse_outlined),
                      selectedIcon: Icon(Icons.warehouse_rounded),
                      label: 'Stock',
                    ),
                    NavigationDestination(
                      icon: Icon(Icons.inventory_2_outlined),
                      selectedIcon: Icon(Icons.inventory_2_rounded),
                      label: 'Items',
                    ),
                    NavigationDestination(
                      icon: Icon(Icons.grid_view_outlined),
                      selectedIcon: Icon(Icons.grid_view_rounded),
                      label: 'More',
                    ),
                  ],
                ),
              ),
            ),
      floatingActionButton: widget.floatingActionButton,
      body: Row(
        children: [
          if (isDesktop)
            SizedBox(
              width: 268,
              child: Container(
                decoration: BoxDecoration(
                  color: isDark ? const Color(0xFF0B1120) : Colors.white,
                  border: Border(
                    right: BorderSide(
                      color: isDark
                          ? Colors.white.withValues(alpha: 0.08)
                          : AppColors.border,
                    ),
                  ),
                ),
                child: _buildSidebar(context, filteredNavItems, auth),
              ),
            ),
          Expanded(
            child: Padding(
              padding: EdgeInsets.all(isDesktop ? 20.0 : 14.0),
              child: widget.body,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildSidebar(
    BuildContext context,
    List<NavigationItem> items,
    AuthProvider auth,
  ) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final primary = Theme.of(context).colorScheme.primary;
    final accent = Theme.of(context).colorScheme.secondary;

    // Group items by section while preserving order
    final List<Widget> sidebarEntries = [];
    String? lastSection;
    for (final item in items) {
      if (item.section != lastSection) {
        lastSection = item.section;
        sidebarEntries.add(
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 14, 16, 6),
            child: Text(
              item.section,
              style: TextStyle(
                fontSize: 10.5,
                fontWeight: FontWeight.w800,
                letterSpacing: 1.1,
                color: isDark ? Colors.white38 : AppColors.textMuted,
              ),
            ),
          ),
        );
      }

      final isSelected = widget.currentRoute == item.route;

      sidebarEntries.add(
        AnimatedContainer(
          duration: const Duration(milliseconds: 180),
          margin: const EdgeInsets.symmetric(horizontal: 10, vertical: 2),
          decoration: BoxDecoration(
            gradient: isSelected
                ? LinearGradient(
                    colors: [
                      primary.withValues(alpha: isDark ? 0.24 : 0.12),
                      accent.withValues(alpha: isDark ? 0.10 : 0.04),
                    ],
                  )
                : null,
            borderRadius: BorderRadius.circular(13),
            border: isSelected
                ? Border.all(
                    color: primary.withValues(alpha: isDark ? 0.45 : 0.22),
                  )
                : null,
          ),
          child: ListTile(
            dense: true,
            visualDensity: const VisualDensity(vertical: -1),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(13),
            ),
            leading: Container(
              width: 32,
              height: 32,
              decoration: BoxDecoration(
                color: isSelected
                    ? primary
                    : (isDark
                        ? Colors.white.withValues(alpha: 0.05)
                        : const Color(0xFFF1F5F9)),
                borderRadius: BorderRadius.circular(9),
              ),
              child: Icon(
                isSelected ? item.selectedIcon : item.icon,
                size: 18,
                color: isSelected
                    ? Colors.white
                    : (isDark ? Colors.white70 : AppColors.textSecondary),
              ),
            ),
            title: Text(
              item.title,
              style: TextStyle(
                fontSize: 13.5,
                fontWeight: isSelected ? FontWeight.w800 : FontWeight.w600,
                color: isSelected
                    ? (isDark ? Colors.white : primary)
                    : (isDark ? Colors.white70 : AppColors.textPrimary),
              ),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
            trailing: isSelected
                ? Container(
                    width: 6,
                    height: 18,
                    decoration: BoxDecoration(
                      color: primary,
                      borderRadius: BorderRadius.circular(4),
                    ),
                  )
                : null,
            onTap: () {
              if (!Responsive.isDesktop(context)) {
                Navigator.pop(context);
              }
              _navigateTo(context, item.route);
            },
          ),
        ),
      );
    }

    return SafeArea(
      bottom: false,
      child: Column(
        children: [
          // 2026 Primary Brand Card
          Container(
            margin: const EdgeInsets.fromLTRB(12, 12, 12, 6),
            padding: const EdgeInsets.all(14),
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
              borderRadius: BorderRadius.circular(18),
              boxShadow: [
                BoxShadow(
                  color: primary.withValues(alpha: 0.28),
                  blurRadius: 18,
                  offset: const Offset(0, 6),
                ),
              ],
            ),
            child: Row(
              children: [
                Container(
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: Colors.white.withValues(alpha: 0.18),
                    borderRadius: BorderRadius.circular(13),
                    border: Border.all(
                      color: Colors.white.withValues(alpha: 0.28),
                    ),
                  ),
                  child: const Icon(
                    Icons.inventory_rounded,
                    color: Colors.white,
                    size: 22,
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        AppConstants.appName,
                        style: TextStyle(
                          color: Colors.white,
                          fontWeight: FontWeight.w900,
                          fontSize: 15.5,
                          letterSpacing: -0.2,
                        ),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                      const SizedBox(height: 4),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 7,
                          vertical: 2,
                        ),
                        decoration: BoxDecoration(
                          color: Colors.white.withValues(alpha: 0.18),
                          borderRadius: BorderRadius.circular(20),
                        ),
                        child: const Text(
                          '2026 PRIMARY OS',
                          style: TextStyle(
                            color: Colors.white,
                            fontSize: 9.5,
                            fontWeight: FontWeight.w800,
                            letterSpacing: 0.8,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),

          Expanded(
            child: ListView(
              padding: const EdgeInsets.only(bottom: 12),
              children: sidebarEntries,
            ),
          ),

          // Footer User Pill
          Container(
            margin: const EdgeInsets.fromLTRB(12, 4, 12, 12),
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
            decoration: BoxDecoration(
              color: isDark
                  ? Colors.white.withValues(alpha: 0.04)
                  : const Color(0xFFF8FAFC),
              borderRadius: BorderRadius.circular(15),
              border: Border.all(
                color: isDark
                    ? Colors.white.withValues(alpha: 0.08)
                    : AppColors.border,
              ),
            ),
            child: Row(
              children: [
                Stack(
                  children: [
                    CircleAvatar(
                      radius: 17,
                      backgroundColor: primary,
                      child: Text(
                        auth.currentUser?.name.isNotEmpty == true
                            ? auth.currentUser!.name[0].toUpperCase()
                            : 'U',
                        style: const TextStyle(
                          color: Colors.white,
                          fontWeight: FontWeight.w800,
                          fontSize: 13,
                        ),
                      ),
                    ),
                    Positioned(
                      right: 0,
                      bottom: 0,
                      child: Container(
                        width: 10,
                        height: 10,
                        decoration: BoxDecoration(
                          color: AppColors.success,
                          shape: BoxShape.circle,
                          border: Border.all(
                            color: isDark ? const Color(0xFF0B1120) : Colors.white,
                            width: 1.8,
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        auth.currentUser?.name ?? 'User',
                        style: const TextStyle(
                          fontWeight: FontWeight.w700,
                          fontSize: 12.5,
                        ),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                      Text(
                        auth.currentUser?.roleName ?? 'Staff',
                        style: TextStyle(
                          fontSize: 11,
                          color: isDark ? Colors.white60 : AppColors.textMuted,
                          fontWeight: FontWeight.w600,
                        ),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
