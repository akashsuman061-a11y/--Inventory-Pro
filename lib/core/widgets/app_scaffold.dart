import 'package:flutter/material.dart';
import '../constants/app_colors.dart';
import '../utils/responsive.dart';

class AppScaffold extends StatefulWidget {
  final String title;
  final Widget body;
  final List<Widget>? actions;
  final Widget? floatingActionButton;

  const AppScaffold({
    super.key,
    required this.title,
    required this.body,
    this.actions,
    this.floatingActionButton,
  });

  @override
  State<AppScaffold> createState() => _AppScaffoldState();
}

class _AppScaffoldState extends State<AppScaffold> {
  int _selectedIndex = 0;

  static const List<_ScaffoldNavItem> _desktopNavItems = [
    _ScaffoldNavItem(
      icon: Icons.space_dashboard_outlined,
      selectedIcon: Icons.space_dashboard_rounded,
      label: 'Dashboard',
    ),
    _ScaffoldNavItem(
      icon: Icons.inventory_2_outlined,
      selectedIcon: Icons.inventory_2_rounded,
      label: 'Products',
    ),
    _ScaffoldNavItem(
      icon: Icons.point_of_sale_outlined,
      selectedIcon: Icons.point_of_sale_rounded,
      label: 'POS / Billing',
    ),
    _ScaffoldNavItem(
      icon: Icons.people_outline,
      selectedIcon: Icons.people_rounded,
      label: 'Parties',
    ),
    _ScaffoldNavItem(
      icon: Icons.bar_chart_outlined,
      selectedIcon: Icons.bar_chart_rounded,
      label: 'Reports',
    ),
    _ScaffoldNavItem(
      icon: Icons.settings_outlined,
      selectedIcon: Icons.settings_rounded,
      label: 'Settings',
    ),
  ];

  static const List<_ScaffoldNavItem> _drawerNavItems = [
    _ScaffoldNavItem(
      icon: Icons.space_dashboard_rounded,
      selectedIcon: Icons.space_dashboard_rounded,
      label: 'Dashboard',
    ),
    _ScaffoldNavItem(
      icon: Icons.inventory_2_rounded,
      selectedIcon: Icons.inventory_2_rounded,
      label: 'Products & Stock',
    ),
    _ScaffoldNavItem(
      icon: Icons.point_of_sale_rounded,
      selectedIcon: Icons.point_of_sale_rounded,
      label: 'POS & Billing',
    ),
    _ScaffoldNavItem(
      icon: Icons.people_rounded,
      selectedIcon: Icons.people_rounded,
      label: 'Customers & Suppliers',
    ),
    _ScaffoldNavItem(
      icon: Icons.bar_chart_rounded,
      selectedIcon: Icons.bar_chart_rounded,
      label: 'Reports',
    ),
    _ScaffoldNavItem(
      icon: Icons.settings_rounded,
      selectedIcon: Icons.settings_rounded,
      label: 'Settings',
    ),
  ];

  @override
  Widget build(BuildContext context) {
    final bool isDesktop = Responsive.isDesktop(context);
    final bool isDark = Theme.of(context).brightness == Brightness.dark;
    final Color primary = Theme.of(context).colorScheme.primary;
    final Color accent = Theme.of(context).colorScheme.secondary;

    if (isDesktop) {
      return Scaffold(
        body: Row(
          children: [
            Container(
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
              child: NavigationRail(
                selectedIndex: _selectedIndex,
                onDestinationSelected: (int index) {
                  setState(() {
                    _selectedIndex = index;
                  });
                },
                labelType: NavigationRailLabelType.all,
                backgroundColor: Colors.transparent,
                indicatorColor: primary.withValues(alpha: isDark ? 0.24 : 0.12),
                selectedIconTheme: IconThemeData(
                  color: primary,
                  size: 24,
                ),
                unselectedIconTheme: IconThemeData(
                  color: isDark ? Colors.white60 : AppColors.textMuted,
                  size: 22,
                ),
                selectedLabelTextStyle: TextStyle(
                  color: primary,
                  fontWeight: FontWeight.w800,
                  fontSize: 11.5,
                ),
                unselectedLabelTextStyle: TextStyle(
                  color: isDark ? Colors.white60 : AppColors.textMuted,
                  fontWeight: FontWeight.w600,
                  fontSize: 11,
                ),
                leading: Container(
                  margin: const EdgeInsets.only(top: 12, bottom: 10),
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    gradient: LinearGradient(colors: [primary, accent]),
                    borderRadius: BorderRadius.circular(14),
                    boxShadow: [
                      BoxShadow(
                        color: primary.withValues(alpha: 0.28),
                        blurRadius: 12,
                        offset: const Offset(0, 4),
                      ),
                    ],
                  ),
                  child: const Icon(
                    Icons.inventory_rounded,
                    color: Colors.white,
                    size: 22,
                  ),
                ),
                destinations: _desktopNavItems
                    .map(
                      (item) => NavigationRailDestination(
                        icon: Icon(item.icon),
                        selectedIcon: Icon(item.selectedIcon),
                        label: Text(item.label),
                      ),
                    )
                    .toList(),
              ),
            ),
            Expanded(
              child: Scaffold(
                appBar: AppBar(
                  elevation: 0,
                  scrolledUnderElevation: 0,
                  backgroundColor: isDark ? const Color(0xFF0B1120) : Colors.white,
                  surfaceTintColor: Colors.transparent,
                  title: Text(
                    widget.title,
                    style: const TextStyle(
                      fontWeight: FontWeight.w800,
                      fontSize: 18,
                      letterSpacing: -0.3,
                    ),
                  ),
                  actions: widget.actions,
                ),
                body: widget.body,
                floatingActionButton: widget.floatingActionButton,
              ),
            ),
          ],
        ),
      );
    }

    return Scaffold(
      appBar: AppBar(
        elevation: 0,
        scrolledUnderElevation: 0,
        backgroundColor: isDark ? const Color(0xFF0B1120) : Colors.white,
        surfaceTintColor: Colors.transparent,
        title: Text(
          widget.title,
          style: const TextStyle(
            fontWeight: FontWeight.w800,
            fontSize: 18,
            letterSpacing: -0.3,
          ),
        ),
        actions: widget.actions,
      ),
      drawer: Drawer(
        backgroundColor: isDark ? const Color(0xFF0B1120) : Colors.white,
        shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.horizontal(
            right: Radius.circular(24),
          ),
        ),
        child: Column(
          children: [
            Container(
              width: double.infinity,
              padding: const EdgeInsets.fromLTRB(20, 46, 20, 22),
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                  colors: [primary, accent],
                ),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisAlignment: MainAxisAlignment.end,
                children: [
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 4,
                    ),
                    decoration: BoxDecoration(
                      color: Colors.white.withValues(alpha: 0.18),
                      borderRadius: BorderRadius.circular(20),
                    ),
                    child: const Text(
                      '2026 PRIMARY SUITE',
                      style: TextStyle(
                        color: Colors.white,
                        fontSize: 10,
                        fontWeight: FontWeight.w800,
                        letterSpacing: 0.9,
                      ),
                    ),
                  ),
                  const SizedBox(height: 10),
                  const Text(
                    'StockMaster Pro',
                    style: TextStyle(
                      color: Colors.white,
                      fontSize: 22,
                      fontWeight: FontWeight.w900,
                      letterSpacing: -0.2,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    'Business & Inventory System',
                    style: TextStyle(
                      color: Colors.white.withValues(alpha: 0.85),
                      fontSize: 13.5,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                ],
              ),
            ),
            Expanded(
              child: ListView.builder(
                padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 10),
                itemCount: _drawerNavItems.length,
                itemBuilder: (context, index) {
                  final item = _drawerNavItems[index];
                  final isSelected = _selectedIndex == index;
                  return Container(
                    margin: const EdgeInsets.symmetric(vertical: 2),
                    decoration: BoxDecoration(
                      color: isSelected
                          ? primary.withValues(alpha: isDark ? 0.22 : 0.10)
                          : Colors.transparent,
                      borderRadius: BorderRadius.circular(13),
                      border: isSelected
                          ? Border.all(
                              color: primary.withValues(alpha: 0.35),
                            )
                          : null,
                    ),
                    child: ListTile(
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(13),
                      ),
                      leading: Icon(
                        item.icon,
                        size: 20,
                        color: isSelected
                            ? primary
                            : Theme.of(context).iconTheme.color,
                      ),
                      title: Text(
                        item.label,
                        style: TextStyle(
                          fontSize: 13.5,
                          fontWeight:
                              isSelected ? FontWeight.w800 : FontWeight.w600,
                          color: isSelected ? primary : null,
                        ),
                      ),
                      onTap: () {
                        setState(() => _selectedIndex = index);
                        Navigator.pop(context);
                      },
                    ),
                  );
                },
              ),
            ),
          ],
        ),
      ),
      body: widget.body,
      floatingActionButton: widget.floatingActionButton,
    );
  }
}

class _ScaffoldNavItem {
  final IconData icon;
  final IconData selectedIcon;
  final String label;

  const _ScaffoldNavItem({
    required this.icon,
    required this.selectedIcon,
    required this.label,
  });
}
