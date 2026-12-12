import 'dart:math' as math;

import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:intl/intl.dart';
import 'package:csv/csv.dart';
import '../../components/app_layout.dart';
import '../../core/constants/app_colors.dart';
import '../../core/utils/formatters.dart';
import '../../models/expense_model.dart';
import '../../providers/auth_provider.dart';
import '../../providers/expense_provider.dart';
import '../../providers/settings_provider.dart';
import '../../routes/app_routes.dart';
import '../../services/audit_service.dart';

/// Colours used to tell categories apart (purely visual).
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

Color _colorFor(String name) => _palette[name.toLowerCase().hashCode.abs() % _palette.length];

IconData _iconFor(String name) {
  final n = name.toLowerCase();
  bool has(List<String> words) => words.any(n.contains);
  if (has(['rent', 'lease', 'building'])) return Icons.home_work_rounded;
  if (has(['electric', 'power', 'utility', 'utilities', 'bill', 'water'])) return Icons.bolt_rounded;
  if (has(['salary', 'wage', 'staff', 'payroll', 'employee'])) return Icons.groups_rounded;
  if (has(['transport', 'fuel', 'freight', 'delivery', 'travel', 'vehicle'])) return Icons.local_shipping_rounded;
  if (has(['internet', 'phone', 'mobile', 'telecom', 'wifi'])) return Icons.wifi_rounded;
  if (has(['tea', 'food', 'snack', 'meal', 'canteen'])) return Icons.restaurant_rounded;
  if (has(['repair', 'maintenance', 'service'])) return Icons.build_rounded;
  if (has(['market', 'advert', 'promo', 'ads'])) return Icons.campaign_rounded;
  if (has(['tax', 'gst', 'license', 'insurance', 'legal'])) return Icons.gavel_rounded;
  if (has(['office', 'stationery', 'supplies'])) return Icons.inventory_2_rounded;
  return Icons.account_balance_wallet_rounded;
}

class ExpensesScreen extends StatefulWidget {
  const ExpensesScreen({super.key});

  @override
  State<ExpensesScreen> createState() => _ExpensesScreenState();
}

class _ExpensesScreenState extends State<ExpensesScreen> {
  int _selectedTab = 0; // 0: Expense History, 1: Analytics, 2: Categories & Budget
  final TextEditingController _searchController = TextEditingController();
  int? _selectedCategoryFilter;
  String _selectedStatusFilter = 'All';
  String _selectedSortBy = 'Newest';
  double _monthlyBudget = 50000.0; // Default budget

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  // ───────────────────────────── style helpers ─────────────────────────────

  bool _isDark(BuildContext c) => Theme.of(c).brightness == Brightness.dark;
  Color _muted(BuildContext c) => _isDark(c) ? Colors.white60 : Colors.black54;

  BoxDecoration _cardDeco(BuildContext c) {
    final dark = _isDark(c);
    return BoxDecoration(
      color: Theme.of(c).cardColor,
      borderRadius: BorderRadius.circular(20),
      border: Border.all(color: dark ? Colors.white10 : Colors.black.withValues(alpha: 0.05)),
      boxShadow: dark
          ? null
          : [BoxShadow(color: Colors.black.withValues(alpha: 0.05), blurRadius: 18, offset: const Offset(0, 6))],
    );
  }

  Color _statusColor(String status) {
    switch (status) {
      case 'Paid':
        return AppColors.success;
      case 'Overdue':
        return AppColors.danger;
      default:
        return AppColors.warning;
    }
  }

  InputDecoration _filterDeco(String label) {
    final dark = _isDark(context);
    OutlineInputBorder b() => OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: BorderSide(color: Colors.grey.shade300));
    return InputDecoration(
      labelText: label,
      isDense: true,
      filled: true,
      fillColor: dark ? Colors.white10 : Colors.grey.shade50,
      contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
      border: b(),
      enabledBorder: b(),
    );
  }

  // ───────────────────────────── dialogs (behaviour unchanged) ─────────────────────────────

  void _showExpenseDialog(BuildContext context, {ExpenseModel? expense}) {
    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (context) => ExpenseFormDialog(expense: expense),
    );
  }

  void _confirmDelete(BuildContext context, ExpenseModel expense) {
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        icon: Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(color: AppColors.danger.withValues(alpha: 0.12), shape: BoxShape.circle),
          child: const Icon(Icons.delete_forever_rounded, color: AppColors.danger, size: 30),
        ),
        title: const Text('Delete Expense'),
        content: Text('Are you sure you want to delete expense "${expense.title}"?', textAlign: TextAlign.center),
        actionsAlignment: MainAxisAlignment.center,
        actions: [
          OutlinedButton(onPressed: () => Navigator.pop(context), child: const Text('Cancel')),
          ElevatedButton(
            style: ElevatedButton.styleFrom(backgroundColor: AppColors.danger, foregroundColor: Colors.white),
            onPressed: () async {
              Navigator.pop(context);
              await Provider.of<ExpenseProvider>(context, listen: false).deleteExpense(expense.id!);
              if (context.mounted) {
                ScaffoldMessenger.of(context).showSnackBar(
                  const SnackBar(content: Text('Expense deleted successfully'), backgroundColor: AppColors.success),
                );
              }
            },
            child: const Text('Delete'),
          ),
        ],
      ),
    );
  }

  Widget _dialogTitle(IconData icon, String text, Color color) {
    return Row(
      children: [
        Container(
          padding: const EdgeInsets.all(9),
          decoration: BoxDecoration(color: color.withValues(alpha: 0.13), borderRadius: BorderRadius.circular(12)),
          child: Icon(icon, color: color, size: 20),
        ),
        const SizedBox(width: 12),
        Expanded(child: Text(text, style: const TextStyle(fontWeight: FontWeight.w800))),
      ],
    );
  }

  void _showCategoryDialog(BuildContext context) {
    final controller = TextEditingController();
    final descController = TextEditingController();
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        title: _dialogTitle(Icons.category_rounded, 'Manage Expense Categories', AppColors.primary),
        content: SizedBox(
          width: 320,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(
                controller: controller,
                decoration: const InputDecoration(labelText: 'Category Name *', prefixIcon: Icon(Icons.category)),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: descController,
                decoration: const InputDecoration(labelText: 'Description (Optional)', prefixIcon: Icon(Icons.notes)),
              ),
            ],
          ),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
          ElevatedButton(
            style: ElevatedButton.styleFrom(backgroundColor: AppColors.primary, foregroundColor: Colors.white),
            onPressed: () async {
              if (controller.text.trim().isNotEmpty) {
                final success = await Provider.of<ExpenseProvider>(context, listen: false)
                    .addExpenseCategory(controller.text.trim(), descController.text.trim().isEmpty ? null : descController.text.trim());
                if (ctx.mounted) {
                  Navigator.pop(ctx);
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(
                      content: Text(success ? 'Category added successfully' : 'Failed to add category'),
                      backgroundColor: success ? AppColors.success : AppColors.danger,
                    ),
                  );
                }
              }
            },
            child: const Text('Save Category'),
          ),
        ],
      ),
    );
  }

  void _showBudgetDialog(BuildContext context, String symbol) {
    final controller = TextEditingController(text: _monthlyBudget.toString());
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        title: _dialogTitle(Icons.savings_rounded, 'Manage Monthly Budget', Colors.teal),
        content: SizedBox(
          width: 360,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(
                controller: controller,
                keyboardType: const TextInputType.numberWithOptions(decimal: true),
                decoration: InputDecoration(labelText: 'Monthly Budget Amount ($symbol) *', prefixIcon: const Icon(Icons.account_balance)),
              ),
            ],
          ),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
          ElevatedButton(
            style: ElevatedButton.styleFrom(backgroundColor: AppColors.primary, foregroundColor: Colors.white),
            onPressed: () {
              final val = double.tryParse(controller.text.trim());
              if (val != null && val >= 0) {
                setState(() => _monthlyBudget = val);
                Navigator.pop(ctx);
                ScaffoldMessenger.of(context).showSnackBar(
                  const SnackBar(content: Text('Monthly budget updated successfully'), backgroundColor: AppColors.success),
                );
              }
            },
            child: const Text('Update Budget'),
          ),
        ],
      ),
    );
  }

  void _exportCsv(List<ExpenseModel> expenses, String symbol) {
    final List<List<dynamic>> rows = [];
    rows.add(['ID', 'Title', 'Category', 'Amount ($symbol)', 'Date', 'Payment Method', 'Status', 'Payee / Vendor', 'Invoice #', 'Notes']);
    for (var e in expenses) {
      rows.add([e.id ?? '', e.title, e.categoryName ?? 'General', e.amount, e.expenseDate, e.paymentMethod, e.paymentStatus, e.payeeName ?? '', e.invoiceNumber ?? '', e.description ?? '']);
    }
    final csvData = const ListToCsvConverter().convert(rows);
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        title: _dialogTitle(Icons.download_rounded, 'Exported Expense Report (CSV)', Colors.purple),
        content: SizedBox(
          width: 520,
          height: 300,
          child: Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: _isDark(ctx) ? Colors.white10 : Colors.grey.shade100,
              borderRadius: BorderRadius.circular(12),
            ),
            child: SingleChildScrollView(child: Text(csvData, style: const TextStyle(fontFamily: 'monospace', fontSize: 12))),
          ),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Close')),
        ],
      ),
    );
  }

  // ───────────────────────────── build ─────────────────────────────

  @override
  Widget build(BuildContext context) {
    final expenseProvider = Provider.of<ExpenseProvider>(context);
    final auth = Provider.of<AuthProvider>(context);
    final symbol = Provider.of<SettingsProvider>(context).currencySymbol;

    final isAdmin = auth.isAdmin;
    final currentUserId = auth.currentUser?.id;
    final todayIso = DateFormat('yyyy-MM-dd').format(DateTime.now());

    final now = DateTime.now();
    final thisMonthPrefix = DateFormat('yyyy-MM').format(now);

    final rawExpenses = expenseProvider.expenses;
    final allExpenses = isAdmin
        ? rawExpenses
        : rawExpenses
            .where((e) => e.createdBy == currentUserId && e.expenseDate.startsWith(todayIso))
            .toList();

    final totalExpenses = allExpenses.fold<double>(0.0, (sum, e) => sum + e.amount);
    final thisMonthsExpenses = allExpenses.where((e) => e.expenseDate.startsWith(thisMonthPrefix)).fold<double>(0.0, (sum, e) => sum + e.amount);
    final paidExpenses = allExpenses.where((e) => e.paymentStatus == 'Paid').fold<double>(0.0, (sum, e) => sum + e.amount);
    final pendingExpenses = allExpenses.where((e) => e.paymentStatus != 'Paid').fold<double>(0.0, (sum, e) => sum + e.amount);
    final budgetUsagePercent = _monthlyBudget > 0 ? (thisMonthsExpenses / _monthlyBudget) * 100 : 0.0;

    final filteredExpenses = allExpenses.where((e) {
      final matchesSearch = _searchController.text.trim().isEmpty ||
          e.title.toLowerCase().contains(_searchController.text.trim().toLowerCase()) ||
          (e.payeeName?.toLowerCase().contains(_searchController.text.trim().toLowerCase()) ?? false) ||
          (e.invoiceNumber?.toLowerCase().contains(_searchController.text.trim().toLowerCase()) ?? false);

      final matchesCategory = _selectedCategoryFilter == null || _selectedCategoryFilter == 0 || e.categoryId == _selectedCategoryFilter;
      final matchesStatus = _selectedStatusFilter == 'All' || e.paymentStatus == _selectedStatusFilter;

      return matchesSearch && matchesCategory && matchesStatus;
    }).toList();

    // Sorting
    filteredExpenses.sort((a, b) {
      if (_selectedSortBy == 'Highest Amount') return b.amount.compareTo(a.amount);
      if (_selectedSortBy == 'Lowest Amount') return a.amount.compareTo(b.amount);
      if (_selectedSortBy == 'Oldest') return a.expenseDate.compareTo(b.expenseDate);
      return b.expenseDate.compareTo(a.expenseDate); // Newest
    });

    return AppLayout(
      currentRoute: AppRoutes.expenses,
      title: 'Expense Management',
      actions: [
        IconButton(
          icon: const Icon(Icons.refresh),
          tooltip: 'Refresh Data',
          onPressed: () => expenseProvider.loadData(),
        ),
      ],
      floatingActionButton: FloatingActionButton.extended(
        backgroundColor: AppColors.primary,
        foregroundColor: Colors.white,
        onPressed: () => _showExpenseDialog(context),
        icon: const Icon(Icons.add),
        label: const Text('Add Expense'),
      ),
      body: RefreshIndicator(
        onRefresh: () async => expenseProvider.loadData(),
        child: SingleChildScrollView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 96),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _Reveal(index: 0, child: _buildHero(thisMonthsExpenses, totalExpenses, paidExpenses, pendingExpenses, budgetUsagePercent, symbol)),
              const SizedBox(height: 14),
              _Reveal(index: 1, child: _buildKpis(totalExpenses, thisMonthsExpenses, paidExpenses, pendingExpenses, symbol)),
              const SizedBox(height: 14),
              if (budgetUsagePercent >= 80) ...[
                _Reveal(index: 2, child: _buildBudgetBanner(budgetUsagePercent)),
                const SizedBox(height: 14),
              ],
              _Reveal(index: 3, child: _buildActions(context, filteredExpenses, symbol)),
              const SizedBox(height: 16),
              _Reveal(index: 4, child: _buildTabBar()),
              const SizedBox(height: 14),
              AnimatedSwitcher(
                duration: const Duration(milliseconds: 280),
                switchInCurve: Curves.easeOutCubic,
                transitionBuilder: (child, anim) => FadeTransition(
                  opacity: anim,
                  child: SlideTransition(position: Tween(begin: const Offset(0, 0.03), end: Offset.zero).animate(anim), child: child),
                ),
                child: KeyedSubtree(
                  key: ValueKey(_selectedTab),
                  child: _buildActiveTabContent(expenseProvider, filteredExpenses, allExpenses, symbol),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  // ───────────────────────────── hero ─────────────────────────────

  Widget _buildHero(double month, double total, double paid, double pending, double usedPct, String symbol) {
    final remaining = _monthlyBudget - month;
    final over = remaining < 0;
    final ringColor = usedPct >= 100 ? const Color(0xFFFB7185) : (usedPct >= 80 ? const Color(0xFFFBBF24) : const Color(0xFF34D399));
    final dark = Color.lerp(AppColors.primary, const Color(0xFF0F172A), 0.6)!;

    return ClipRRect(
      borderRadius: BorderRadius.circular(24),
      child: Container(
        decoration: BoxDecoration(
          gradient: LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight, colors: [AppColors.primary, dark]),
          boxShadow: [BoxShadow(color: AppColors.primary.withValues(alpha: 0.30), blurRadius: 26, offset: const Offset(0, 12))],
        ),
        child: Stack(
          children: [
            Positioned(right: -50, top: -60, child: _glow(200, 0.10)),
            Positioned(left: -40, bottom: -80, child: _glow(180, 0.07)),
            Padding(
              padding: const EdgeInsets.all(22),
              child: LayoutBuilder(builder: (context, c) {
                final wide = c.maxWidth >= 560;

                final left = Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Container(
                          padding: const EdgeInsets.all(8),
                          decoration: BoxDecoration(color: Colors.white.withValues(alpha: 0.16), borderRadius: BorderRadius.circular(10)),
                          child: const Icon(Icons.account_balance_wallet_rounded, color: Colors.white, size: 18),
                        ),
                        const SizedBox(width: 10),
                        const Expanded(
                          child: Text('Business Expenses', style: TextStyle(color: Colors.white, fontSize: 16, fontWeight: FontWeight.w700)),
                        ),
                      ],
                    ),
                    const SizedBox(height: 4),
                    Text('Track expenses, vendor payments, and category budgets.',
                        style: TextStyle(color: Colors.white.withValues(alpha: 0.7), fontSize: 12)),
                    const SizedBox(height: 18),
                    Text('SPENT THIS MONTH',
                        style: TextStyle(color: Colors.white.withValues(alpha: 0.7), fontSize: 11, letterSpacing: 1.4, fontWeight: FontWeight.w600)),
                    const SizedBox(height: 2),
                    _CountUp(
                      value: month,
                      format: (v) => Formatters.currency(v, symbol: symbol),
                      style: const TextStyle(color: Colors.white, fontSize: 34, fontWeight: FontWeight.w800, height: 1.1),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      over
                          ? 'Over budget by ${Formatters.currency(remaining.abs(), symbol: symbol)}'
                          : '${Formatters.currency(remaining, symbol: symbol)} left of ${Formatters.currency(_monthlyBudget, symbol: symbol)} budget',
                      style: TextStyle(color: over ? const Color(0xFFFDA4AF) : Colors.white.withValues(alpha: 0.8), fontSize: 12.5, fontWeight: FontWeight.w600),
                    ),
                  ],
                );

                final ring = SizedBox(
                  width: 118,
                  height: 118,
                  child: TweenAnimationBuilder<double>(
                    tween: Tween(begin: 0, end: (usedPct / 100).clamp(0.0, 1.0)),
                    duration: const Duration(milliseconds: 1100),
                    curve: Curves.easeOutCubic,
                    builder: (_, v, __) => Stack(
                      alignment: Alignment.center,
                      children: [
                        SizedBox(
                          width: 118,
                          height: 118,
                          child: CircularProgressIndicator(
                            value: v,
                            strokeWidth: 11,
                            strokeCap: StrokeCap.round,
                            color: ringColor,
                            backgroundColor: Colors.white.withValues(alpha: 0.15),
                          ),
                        ),
                        Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Text('${usedPct.toStringAsFixed(0)}%', style: const TextStyle(color: Colors.white, fontSize: 24, fontWeight: FontWeight.w800)),
                            Text('of budget', style: TextStyle(color: Colors.white.withValues(alpha: 0.7), fontSize: 10.5)),
                          ],
                        ),
                      ],
                    ),
                  ),
                );

                final stats = Container(
                  padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 6),
                  decoration: BoxDecoration(color: Colors.white.withValues(alpha: 0.12), borderRadius: BorderRadius.circular(16)),
                  child: Row(
                    children: [
                      _heroStat(Icons.summarize_rounded, 'Total', Formatters.currency(total, symbol: symbol)),
                      _heroDivider(),
                      _heroStat(Icons.check_circle_rounded, 'Paid', Formatters.currency(paid, symbol: symbol)),
                      _heroDivider(),
                      _heroStat(Icons.pending_actions_rounded, 'Pending', Formatters.currency(pending, symbol: symbol)),
                    ],
                  ),
                );

                return Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    wide
                        ? Row(crossAxisAlignment: CrossAxisAlignment.center, children: [Expanded(child: left), const SizedBox(width: 20), ring])
                        : Column(crossAxisAlignment: CrossAxisAlignment.start, children: [left, const SizedBox(height: 16), Center(child: ring)]),
                    const SizedBox(height: 18),
                    stats,
                    const SizedBox(height: 14),
                    Align(
                      alignment: Alignment.centerRight,
                      child: ElevatedButton.icon(
                        style: ElevatedButton.styleFrom(
                          backgroundColor: Colors.white,
                          foregroundColor: AppColors.primary,
                          padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 12),
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                        ),
                        icon: const Icon(Icons.add, size: 18),
                        label: const Text('Add Expense', style: TextStyle(fontWeight: FontWeight.bold)),
                        onPressed: () => _showExpenseDialog(context),
                      ),
                    ),
                  ],
                );
              }),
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
                Flexible(child: Text(label, style: const TextStyle(color: Colors.white70, fontSize: 11.5), overflow: TextOverflow.ellipsis)),
              ],
            ),
            const SizedBox(height: 4),
            FittedBox(
              fit: BoxFit.scaleDown,
              child: Text(value, style: const TextStyle(color: Colors.white, fontSize: 14.5, fontWeight: FontWeight.w700)),
            ),
          ],
        ),
      ),
    );
  }

  // ───────────────────────────── KPI tiles ─────────────────────────────

  Widget _buildKpis(double total, double month, double paid, double pending, String symbol) {
    final items = <(String, double, IconData, Color)>[
      ('Total Expenses', total, Icons.account_balance_wallet_rounded, AppColors.primary),
      ('This Month', month, Icons.calendar_month_rounded, Colors.indigo),
      ('Paid', paid, Icons.check_circle_rounded, AppColors.success),
      ('Pending Due', pending, Icons.pending_actions_rounded, AppColors.warning),
    ];

    return LayoutBuilder(builder: (context, c) {
      final cols = c.maxWidth >= 860 ? 4 : 2;
      const gap = 12.0;
      final w = (c.maxWidth - gap * (cols - 1)) / cols;
      return Wrap(
        spacing: gap,
        runSpacing: gap,
        children: [
          for (final it in items)
            SizedBox(
              width: w,
              child: Container(
                padding: const EdgeInsets.all(14),
                decoration: _cardDeco(context),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Container(
                          padding: const EdgeInsets.all(8),
                          decoration: BoxDecoration(color: it.$4.withValues(alpha: 0.13), borderRadius: BorderRadius.circular(11)),
                          child: Icon(it.$3, color: it.$4, size: 18),
                        ),
                        const SizedBox(width: 8),
                        Expanded(child: Text(it.$1, style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: _muted(context)), maxLines: 1, overflow: TextOverflow.ellipsis)),
                      ],
                    ),
                    const SizedBox(height: 12),
                    FittedBox(
                      fit: BoxFit.scaleDown,
                      alignment: Alignment.centerLeft,
                      child: _CountUp(
                        value: it.$2,
                        format: (v) => Formatters.currency(v, symbol: symbol),
                        style: TextStyle(fontSize: 20, fontWeight: FontWeight.w800, color: it.$4),
                      ),
                    ),
                  ],
                ),
              ),
            ),
        ],
      );
    });
  }

  // ───────────────────────────── budget banner ─────────────────────────────

  Widget _buildBudgetBanner(double pct) {
    final critical = pct >= 100;
    final color = critical ? AppColors.danger : AppColors.warning;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.10),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: color.withValues(alpha: 0.4)),
      ),
      child: Row(
        children: [
          Container(
            padding: const EdgeInsets.all(8),
            decoration: BoxDecoration(color: color.withValues(alpha: 0.15), shape: BoxShape.circle),
            child: Icon(critical ? Icons.error_rounded : Icons.warning_amber_rounded, size: 20, color: color),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Text(
              critical
                  ? 'CRITICAL ALERT: Monthly budget exceeded 100% (${pct.toStringAsFixed(1)}% used).'
                  : 'BUDGET WARNING: Monthly spending reached ${pct.toStringAsFixed(1)}% of budget.',
              style: TextStyle(fontWeight: FontWeight.bold, color: color, fontSize: 12.5),
            ),
          ),
        ],
      ),
    );
  }

  // ───────────────────────────── action buttons ─────────────────────────────

  Widget _buildActions(BuildContext context, List<ExpenseModel> filtered, String symbol) {
    return LayoutBuilder(builder: (context, c) {
      final narrow = c.maxWidth < 520;
      final children = [
        _actionButton(context, 'Add Category', 'New expense group', Icons.category_rounded, AppColors.primary, () => _showCategoryDialog(context)),
        _actionButton(context, 'Manage Budget', 'Set monthly limit', Icons.savings_rounded, Colors.teal, () => _showBudgetDialog(context, symbol)),
        _actionButton(context, 'Export CSV', 'Download report', Icons.download_rounded, Colors.purple, () => _exportCsv(filtered, symbol)),
      ];
      if (narrow) {
        return Column(
          children: [for (var i = 0; i < children.length; i++) Padding(padding: EdgeInsets.only(bottom: i == children.length - 1 ? 0 : 10), child: children[i])],
        );
      }
      return Row(
        children: [for (var i = 0; i < children.length; i++) ...[if (i > 0) const SizedBox(width: 12), Expanded(child: children[i])]],
      );
    });
  }

  Widget _actionButton(BuildContext context, String label, String sub, IconData icon, Color color, VoidCallback onTap) {
    return Material(
      color: color.withValues(alpha: 0.09),
      borderRadius: BorderRadius.circular(16),
      child: InkWell(
        borderRadius: BorderRadius.circular(16),
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
          decoration: BoxDecoration(borderRadius: BorderRadius.circular(16), border: Border.all(color: color.withValues(alpha: 0.28))),
          child: Row(
            children: [
              Container(
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(color: color.withValues(alpha: 0.16), borderRadius: BorderRadius.circular(12)),
                child: Icon(icon, color: color, size: 20),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(label, style: TextStyle(fontWeight: FontWeight.w800, fontSize: 13.5, color: color), maxLines: 1, overflow: TextOverflow.ellipsis),
                    Text(sub, style: TextStyle(fontSize: 11, color: _muted(context)), maxLines: 1, overflow: TextOverflow.ellipsis),
                  ],
                ),
              ),
              Icon(Icons.chevron_right_rounded, color: color.withValues(alpha: 0.7)),
            ],
          ),
        ),
      ),
    );
  }

  // ───────────────────────────── tabs ─────────────────────────────

  Widget _buildTabBar() {
    final dark = _isDark(context);
    return Container(
      padding: const EdgeInsets.all(5),
      decoration: BoxDecoration(
        color: dark ? Colors.white10 : Colors.grey.shade200.withValues(alpha: 0.7),
        borderRadius: BorderRadius.circular(16),
      ),
      child: Row(
        children: [
          _tabButton(0, 'Expense History', Icons.receipt_long_rounded),
          _tabButton(1, 'Analytics', Icons.analytics_rounded),
          _tabButton(2, 'Categories', Icons.category_rounded),
        ],
      ),
    );
  }

  Widget _tabButton(int index, String label, IconData icon) {
    final selected = _selectedTab == index;
    return Expanded(
      child: GestureDetector(
        onTap: () => setState(() => _selectedTab = index),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 220),
          curve: Curves.easeOut,
          padding: const EdgeInsets.symmetric(vertical: 11, horizontal: 6),
          decoration: BoxDecoration(
            color: selected ? AppColors.primary : Colors.transparent,
            borderRadius: BorderRadius.circular(12),
            boxShadow: selected ? [BoxShadow(color: AppColors.primary.withValues(alpha: 0.35), blurRadius: 12, offset: const Offset(0, 4))] : null,
          ),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(icon, size: 16, color: selected ? Colors.white : _muted(context)),
              const SizedBox(width: 6),
              Flexible(
                child: Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700, color: selected ? Colors.white : _muted(context)),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildActiveTabContent(ExpenseProvider expenseProvider, List<ExpenseModel> filteredExpenses, List<ExpenseModel> allExpenses, String symbol) {
    switch (_selectedTab) {
      case 0:
        return _buildHistoryTab(expenseProvider, filteredExpenses, symbol);
      case 1:
        return _buildAnalyticsTab(allExpenses, expenseProvider.categories, symbol);
      case 2:
        return _buildCategoriesTab(expenseProvider, symbol);
      default:
        return _buildHistoryTab(expenseProvider, filteredExpenses, symbol);
    }
  }

  Widget _emptyState(IconData icon, String text) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 40),
      child: Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 48, color: _muted(context)),
            const SizedBox(height: 10),
            Text(text, style: TextStyle(color: _muted(context), fontSize: 14.5)),
          ],
        ),
      ),
    );
  }

  // ───────────────────────────── TAB 0: EXPENSE HISTORY ─────────────────────────────

  Widget _buildHistoryTab(ExpenseProvider expenseProvider, List<ExpenseModel> expenses, String symbol) {
    final listTotal = expenses.fold<double>(0.0, (s, e) => s + e.amount);
    final dark = _isDark(context);

    return Column(
      children: [
        Container(
          padding: const EdgeInsets.all(14),
          decoration: _cardDeco(context),
          child: Wrap(
            spacing: 10,
            runSpacing: 10,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              SizedBox(
                width: 240,
                child: TextField(
                  controller: _searchController,
                  decoration: InputDecoration(
                    hintText: 'Search title, payee...',
                    prefixIcon: const Icon(Icons.search, size: 18),
                    isDense: true,
                    filled: true,
                    fillColor: dark ? Colors.white10 : Colors.grey.shade50,
                    border: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: BorderSide(color: Colors.grey.shade300)),
                    enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: BorderSide(color: Colors.grey.shade300)),
                  ),
                  onChanged: (_) => setState(() {}),
                ),
              ),
              SizedBox(
                width: 160,
                child: DropdownButtonFormField<int>(
                  key: ValueKey('cat-$_selectedCategoryFilter'),
                  initialValue: _selectedCategoryFilter,
                  isExpanded: true,
                  decoration: _filterDeco('Category'),
                  items: [
                    const DropdownMenuItem(value: 0, child: Text('All Categories')),
                    ...expenseProvider.categories.map((c) => DropdownMenuItem(value: c.id, child: Text(c.name, overflow: TextOverflow.ellipsis))),
                  ],
                  onChanged: (val) => setState(() => _selectedCategoryFilter = val),
                ),
              ),
              SizedBox(
                width: 140,
                child: DropdownButtonFormField<String>(
                  initialValue: _selectedStatusFilter,
                  isExpanded: true,
                  decoration: _filterDeco('Status'),
                  items: const [
                    DropdownMenuItem(value: 'All', child: Text('All Status')),
                    DropdownMenuItem(value: 'Paid', child: Text('Paid')),
                    DropdownMenuItem(value: 'Pending', child: Text('Pending')),
                  ],
                  onChanged: (val) => setState(() => _selectedStatusFilter = val ?? 'All'),
                ),
              ),
              SizedBox(
                width: 140,
                child: DropdownButtonFormField<String>(
                  initialValue: _selectedSortBy,
                  isExpanded: true,
                  decoration: _filterDeco('Sort By'),
                  items: const [
                    DropdownMenuItem(value: 'Newest', child: Text('Newest')),
                    DropdownMenuItem(value: 'Oldest', child: Text('Oldest')),
                    DropdownMenuItem(value: 'Highest Amount', child: Text('Highest Amt')),
                    DropdownMenuItem(value: 'Lowest Amount', child: Text('Lowest Amt')),
                  ],
                  onChanged: (val) => setState(() => _selectedSortBy = val ?? 'Newest'),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 12),
        Container(
          decoration: _cardDeco(context),
          clipBehavior: Clip.antiAlias,
          child: expenseProvider.isLoading
              ? const SizedBox(height: 160, child: Center(child: CircularProgressIndicator()))
              : expenses.isEmpty
              ? _emptyState(Icons.receipt_long_outlined, 'No expense records found.')
              : Column(
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 14, 16, 8),
                child: Row(
                  children: [
                    Text('${expenses.length} records', style: TextStyle(fontWeight: FontWeight.w700, color: _muted(context), fontSize: 12.5)),
                    const Spacer(),
                    Text('Total ', style: TextStyle(color: _muted(context), fontSize: 12.5)),
                    Text(Formatters.currency(listTotal, symbol: symbol), style: const TextStyle(fontWeight: FontWeight.w800, color: AppColors.danger, fontSize: 13.5)),
                  ],
                ),
              ),
              const Divider(height: 1),
              ListView.separated(
                shrinkWrap: true,
                physics: const NeverScrollableScrollPhysics(),
                itemCount: expenses.length,
                separatorBuilder: (_, __) => const Divider(height: 1),
                itemBuilder: (context, index) => _expenseRow(expenses[index], symbol),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _expenseRow(ExpenseModel e, String symbol) {
    final statusColor = _statusColor(e.paymentStatus);
    final catName = e.categoryName ?? 'General';
    final catColor = _colorFor(catName);

    Widget chip(IconData icon, String text) => Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(color: _isDark(context) ? Colors.white10 : Colors.grey.shade100, borderRadius: BorderRadius.circular(20)),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 11, color: _muted(context)),
          const SizedBox(width: 4),
          Text(text, style: TextStyle(fontSize: 11, color: _muted(context), fontWeight: FontWeight.w600)),
        ],
      ),
    );

    return Padding(
      padding: const EdgeInsets.fromLTRB(14, 12, 4, 12),
      child: Row(
        children: [
          Container(
            width: 44,
            height: 44,
            decoration: BoxDecoration(color: catColor.withValues(alpha: 0.13), borderRadius: BorderRadius.circular(14)),
            child: Icon(_iconFor(catName), color: catColor, size: 22),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Flexible(child: Text(e.title, style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 14.5), maxLines: 1, overflow: TextOverflow.ellipsis)),
                    const SizedBox(width: 8),
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                      decoration: BoxDecoration(color: statusColor.withValues(alpha: 0.13), borderRadius: BorderRadius.circular(20)),
                      child: Text(e.paymentStatus, style: TextStyle(color: statusColor, fontSize: 10, fontWeight: FontWeight.w800)),
                    ),
                  ],
                ),
                const SizedBox(height: 6),
                Wrap(
                  spacing: 6,
                  runSpacing: 4,
                  children: [
                    chip(Icons.category_outlined, catName),
                    chip(Icons.calendar_today_outlined, e.expenseDate),
                    chip(Icons.payment_outlined, e.paymentMethod),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          Text(Formatters.currency(e.amount, symbol: symbol), style: const TextStyle(fontWeight: FontWeight.w800, color: AppColors.danger, fontSize: 14.5)),
          if (Provider.of<AuthProvider>(context, listen: false).isAdmin)
            PopupMenuButton<String>(
              onSelected: (val) {
                if (val == 'edit') _showExpenseDialog(context, expense: e);
                if (val == 'delete') _confirmDelete(context, e);
              },
              itemBuilder: (_) => const [
                PopupMenuItem(value: 'edit', child: Row(children: [Icon(Icons.edit_outlined, size: 18, color: AppColors.primary), SizedBox(width: 8), Text('Edit')])),
                PopupMenuItem(value: 'delete', child: Row(children: [Icon(Icons.delete_outline, size: 18, color: AppColors.danger), SizedBox(width: 8), Text('Delete', style: TextStyle(color: AppColors.danger))])),
              ],
            ),
        ],
      ),
    );
  }

  // ───────────────────────────── TAB 1: ANALYTICS ─────────────────────────────

  Widget _buildAnalyticsTab(List<ExpenseModel> allExpenses, List<ExpenseCategoryModel> categories, String symbol) {
    final double totalAll = allExpenses.fold(0.0, (sum, e) => sum + e.amount);

    final Map<String, double> catMap = {};
    for (var e in allExpenses) {
      final catName = e.categoryName ?? 'General';
      catMap[catName] = (catMap[catName] ?? 0.0) + e.amount;
    }
    final entries = catMap.entries.toList()..sort((a, b) => b.value.compareTo(a.value));
    final maxValue = entries.isEmpty ? 0.0 : entries.first.value;

    return Container(
      padding: const EdgeInsets.all(18),
      decoration: _cardDeco(context),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _sectionTitle(Icons.pie_chart_rounded, 'Category-Wise Expense Breakdown', const Color(0xFF8B5CF6)),
          const SizedBox(height: 14),
          if (entries.isEmpty)
            _emptyState(Icons.insights_outlined, 'No analytics data available.')
          else ...[
            LayoutBuilder(builder: (context, c) {
              final wide = c.maxWidth >= 620;
              final donut = SizedBox(
                height: 210,
                width: wide ? 210 : double.infinity,
                child: Stack(
                  alignment: Alignment.center,
                  children: [
                    PieChart(
                      PieChartData(
                        sectionsSpace: 3,
                        centerSpaceRadius: 64,
                        startDegreeOffset: -90,
                        sections: [
                          for (final en in entries)
                            PieChartSectionData(
                              value: math.max(en.value, 0.0001),
                              color: _colorFor(en.key),
                              radius: 26,
                              showTitle: false,
                            ),
                        ],
                      ),
                    ),
                    Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text('Total', style: TextStyle(fontSize: 11, color: _muted(context))),
                        const SizedBox(height: 2),
                        Text(Formatters.currency(totalAll, symbol: symbol), style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w800)),
                      ],
                    ),
                  ],
                ),
              );

              final legend = Column(
                children: [
                  for (final en in entries.take(6))
                    Padding(
                      padding: const EdgeInsets.symmetric(vertical: 5),
                      child: Row(
                        children: [
                          Container(width: 10, height: 10, decoration: BoxDecoration(color: _colorFor(en.key), shape: BoxShape.circle)),
                          const SizedBox(width: 10),
                          Expanded(child: Text(en.key, style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 13), maxLines: 1, overflow: TextOverflow.ellipsis)),
                          Text('${(totalAll > 0 ? en.value / totalAll * 100 : 0).toStringAsFixed(1)}%', style: TextStyle(fontSize: 12, color: _muted(context), fontWeight: FontWeight.w700)),
                        ],
                      ),
                    ),
                ],
              );

              return wide
                  ? Row(crossAxisAlignment: CrossAxisAlignment.center, children: [donut, const SizedBox(width: 24), Expanded(child: legend)])
                  : Column(children: [donut, const SizedBox(height: 10), legend]);
            }),
            const Divider(height: 28),
            for (final en in entries)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 8),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Container(
                          padding: const EdgeInsets.all(7),
                          decoration: BoxDecoration(color: _colorFor(en.key).withValues(alpha: 0.13), borderRadius: BorderRadius.circular(10)),
                          child: Icon(_iconFor(en.key), size: 16, color: _colorFor(en.key)),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(en.key, style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 13.5)),
                              Text('${(totalAll > 0 ? en.value / totalAll * 100 : 0).toStringAsFixed(1)}% of total expenses', style: TextStyle(fontSize: 11.5, color: _muted(context))),
                            ],
                          ),
                        ),
                        Text(Formatters.currency(en.value, symbol: symbol), style: const TextStyle(fontWeight: FontWeight.w800, color: AppColors.danger, fontSize: 13.5)),
                      ],
                    ),
                    const SizedBox(height: 8),
                    ClipRRect(
                      borderRadius: BorderRadius.circular(6),
                      child: TweenAnimationBuilder<double>(
                        tween: Tween(begin: 0, end: maxValue <= 0 ? 0 : en.value / maxValue),
                        duration: const Duration(milliseconds: 700),
                        curve: Curves.easeOutCubic,
                        builder: (_, v, __) => LinearProgressIndicator(
                          value: v,
                          minHeight: 6,
                          color: _colorFor(en.key),
                          backgroundColor: _colorFor(en.key).withValues(alpha: 0.12),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
          ],
        ],
      ),
    );
  }

  Widget _sectionTitle(IconData icon, String title, Color color, {Widget? trailing}) {
    return Row(
      children: [
        Container(
          padding: const EdgeInsets.all(8),
          decoration: BoxDecoration(color: color.withValues(alpha: 0.13), borderRadius: BorderRadius.circular(11)),
          child: Icon(icon, color: color, size: 18),
        ),
        const SizedBox(width: 10),
        Expanded(child: Text(title, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w800))),
        if (trailing != null) trailing,
      ],
    );
  }

  // ───────────────────────────── TAB 2: CATEGORIES ─────────────────────────────

  Widget _buildCategoriesTab(ExpenseProvider expenseProvider, String symbol) {
    final cats = expenseProvider.categories;
    return Container(
      padding: const EdgeInsets.all(18),
      decoration: _cardDeco(context),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _sectionTitle(
            Icons.category_rounded,
            'Expense Categories',
            AppColors.primary,
            trailing: ElevatedButton.icon(
              style: ElevatedButton.styleFrom(
                backgroundColor: AppColors.primary,
                foregroundColor: Colors.white,
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
              ),
              icon: const Icon(Icons.add, size: 16),
              label: const Text('Add Category'),
              onPressed: () => _showCategoryDialog(context),
            ),
          ),
          const SizedBox(height: 14),
          if (cats.isEmpty)
            _emptyState(Icons.category_outlined, 'No expense categories found.')
          else
            LayoutBuilder(builder: (context, c) {
              final cols = c.maxWidth >= 760 ? 3 : (c.maxWidth >= 480 ? 2 : 1);
              const gap = 12.0;
              final w = (c.maxWidth - gap * (cols - 1)) / cols;
              return Wrap(
                spacing: gap,
                runSpacing: gap,
                children: [
                  for (final cat in cats)
                    SizedBox(
                      width: w,
                      child: Container(
                        padding: const EdgeInsets.all(14),
                        decoration: BoxDecoration(
                          color: _colorFor(cat.name).withValues(alpha: 0.07),
                          borderRadius: BorderRadius.circular(16),
                          border: Border.all(color: _colorFor(cat.name).withValues(alpha: 0.22)),
                        ),
                        child: Row(
                          children: [
                            Container(
                              width: 42,
                              height: 42,
                              decoration: BoxDecoration(color: _colorFor(cat.name).withValues(alpha: 0.16), borderRadius: BorderRadius.circular(13)),
                              child: Icon(_iconFor(cat.name), color: _colorFor(cat.name), size: 21),
                            ),
                            const SizedBox(width: 12),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(cat.name, style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 14), maxLines: 1, overflow: TextOverflow.ellipsis),
                                  const SizedBox(height: 2),
                                  Text(cat.description ?? 'No description', style: TextStyle(fontSize: 11.5, color: _muted(context)), maxLines: 2, overflow: TextOverflow.ellipsis),
                                ],
                              ),
                            ),
                          ],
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
}

// ───────────────────────────── small shared widgets ─────────────────────────────

/// Fade + slide-up entrance, staggered by [index].
class _Reveal extends StatelessWidget {
  final int index;
  final Widget child;
  const _Reveal({required this.index, required this.child});

  @override
  Widget build(BuildContext context) {
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: 0, end: 1),
      duration: Duration(milliseconds: 380 + index * 80),
      curve: Curves.easeOutCubic,
      builder: (_, v, c) => Opacity(opacity: v, child: Transform.translate(offset: Offset(0, (1 - v) * 16), child: c)),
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

// ───────────────────────────── EXPENSE FORM DIALOG ─────────────────────────────

class ExpenseFormDialog extends StatefulWidget {
  final ExpenseModel? expense;

  const ExpenseFormDialog({super.key, this.expense});

  @override
  State<ExpenseFormDialog> createState() => _ExpenseFormDialogState();
}

class _ExpenseFormDialogState extends State<ExpenseFormDialog> {
  final _formKey = GlobalKey<FormState>();
  int? _selectedCategoryId;
  late TextEditingController _titleController;
  late TextEditingController _amountController;
  late TextEditingController _payeeController;
  late TextEditingController _invoiceController;
  late TextEditingController _descController;
  String _paymentMethod = 'Cash';
  String _paymentStatus = 'Paid';
  DateTime _selectedDate = DateTime.now();
  bool _isSaving = false;

  @override
  void initState() {
    super.initState();
    final e = widget.expense;
    _selectedCategoryId = e?.categoryId;
    _titleController = TextEditingController(text: e?.title ?? '');
    _amountController = TextEditingController(text: e?.amount.toString() ?? '');
    _payeeController = TextEditingController(text: e?.payeeName ?? '');
    _invoiceController = TextEditingController(text: e?.invoiceNumber ?? '');
    _descController = TextEditingController(text: e?.description ?? '');
    _paymentMethod = e?.paymentMethod ?? 'Cash';
    _paymentStatus = e?.paymentStatus ?? 'Paid';
    if (e != null && e.expenseDate.isNotEmpty) {
      try {
        _selectedDate = DateTime.parse(e.expenseDate);
      } catch (_) {}
    }
  }

  @override
  void dispose() {
    _titleController.dispose();
    _amountController.dispose();
    _payeeController.dispose();
    _invoiceController.dispose();
    _descController.dispose();
    super.dispose();
  }

  void _saveExpense() async {
    if (_isSaving || !_formKey.currentState!.validate() || _selectedCategoryId == null) return;
    final provider = Provider.of<ExpenseProvider>(context, listen: false);
    final auth = Provider.of<AuthProvider>(context, listen: false);
    final now = DateTime.now().toIso8601String();

    setState(() => _isSaving = true);

    final expense = ExpenseModel(
      id: widget.expense?.id,
      categoryId: _selectedCategoryId!,
      title: _titleController.text.trim(),
      amount: double.parse(_amountController.text.trim()),
      expenseDate: Formatters.dateIso(_selectedDate),
      paymentMethod: _paymentMethod,
      paymentStatus: _paymentStatus,
      payeeName: _payeeController.text.trim().isEmpty ? null : _payeeController.text.trim(),
      invoiceNumber: _invoiceController.text.trim().isEmpty ? null : _invoiceController.text.trim(),
      description: _descController.text.trim().isEmpty ? null : _descController.text.trim(),
      createdBy: auth.currentUser?.id ?? 1,
      createdAt: widget.expense?.createdAt ?? now,
      updatedAt: now,
    );

    bool success;
    if (widget.expense != null) {
      success = await provider.updateExpense(expense);
    } else {
      success = await provider.addExpense(expense);
      if (success && auth.currentUser != null) {
        AuditService.logActivity(
          staffId: auth.currentUser!.id!,
          staffName: auth.currentUser!.name,
          activityType: 'expense_added',
          details: 'Added shop expense "${expense.title}": ${double.parse(_amountController.text.trim()).toStringAsFixed(2)}',
        );
      }
    }

    if (mounted) {
      setState(() => _isSaving = false);
      if (success) {
        Navigator.pop(context);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(widget.expense == null ? 'Expense recorded successfully!' : 'Expense updated successfully!'),
            backgroundColor: AppColors.success,
          ),
        );
      }
    }
  }

  InputDecoration _deco({required String labelText, Widget? prefixIcon, String? hintText}) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    OutlineInputBorder border(Color c, [double w = 1]) =>
        OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: BorderSide(color: c, width: w));
    return InputDecoration(
      labelText: labelText,
      hintText: hintText,
      prefixIcon: prefixIcon,
      filled: true,
      fillColor: dark ? Colors.grey.shade900 : Colors.grey.shade50,
      contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      border: border(Colors.grey.shade300),
      enabledBorder: border(Colors.grey.shade300),
      focusedBorder: border(AppColors.primary, 2),
    );
  }

  Widget _section(IconData icon, String title, Widget child) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    return Container(
      width: double.infinity,
      margin: const EdgeInsets.only(bottom: 14),
      padding: const EdgeInsets.fromLTRB(14, 12, 14, 14),
      decoration: BoxDecoration(
        color: dark ? Colors.white.withValues(alpha: 0.03) : Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: dark ? Colors.white10 : Colors.black.withValues(alpha: 0.07)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(icon, size: 16, color: AppColors.danger),
              const SizedBox(width: 8),
              Text(title, style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w800, color: Colors.grey, letterSpacing: 0.9)),
            ],
          ),
          const SizedBox(height: 12),
          child,
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final categories = Provider.of<ExpenseProvider>(context).categories;
    final mediaQuery = MediaQuery.of(context);

    if (_selectedCategoryId == null && categories.isNotEmpty) {
      _selectedCategoryId = categories.first.id;
    }

    return Dialog(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(22)),
      insetPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 24),
      clipBehavior: Clip.antiAlias,
      child: Container(
        width: 560,
        constraints: BoxConstraints(maxHeight: mediaQuery.size.height * 0.9),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              padding: const EdgeInsets.fromLTRB(20, 16, 12, 16),
              decoration: const BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                  colors: [AppColors.danger, Color(0xFF9F1239)],
                ),
              ),
              child: Row(
                children: [
                  Container(
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(color: Colors.white.withValues(alpha: 0.2), borderRadius: BorderRadius.circular(13)),
                    child: const Icon(Icons.account_balance_wallet_rounded, color: Colors.white, size: 22),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(widget.expense == null ? 'Record New Expense' : 'Edit Expense Record', style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800, color: Colors.white)),
                        const Text('Log business expenses, payee details and payment status', style: TextStyle(fontSize: 11.5, color: Colors.white70)),
                      ],
                    ),
                  ),
                  IconButton(icon: const Icon(Icons.close, color: Colors.white), onPressed: () => Navigator.pop(context)),
                ],
              ),
            ),
            Expanded(
              child: SingleChildScrollView(
                padding: EdgeInsets.fromLTRB(18, 16, 18, mediaQuery.viewInsets.bottom + 20),
                child: Form(
                  key: _formKey,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      _section(
                        Icons.edit_note_rounded,
                        'EXPENSE DETAILS',
                        Column(
                          children: [
                            TextFormField(
                              controller: _titleController,
                              decoration: _deco(labelText: 'Expense Title *', hintText: 'e.g. Office Rent, Electricity Bill', prefixIcon: const Icon(Icons.title, size: 18)),
                              validator: (v) => v == null || v.trim().isEmpty ? 'Enter expense title' : null,
                            ),
                            const SizedBox(height: 14),
                            Row(
                              children: [
                                Expanded(
                                  child: TextFormField(
                                    controller: _amountController,
                                    keyboardType: const TextInputType.numberWithOptions(decimal: true),
                                    decoration: _deco(labelText: 'Amount *', hintText: '0.00', prefixIcon: const Icon(Icons.attach_money, size: 18)),
                                    validator: (v) => v == null || double.tryParse(v) == null || double.parse(v) <= 0 ? 'Enter valid amount' : null,
                                  ),
                                ),
                                const SizedBox(width: 12),
                                Expanded(
                                  child: DropdownButtonFormField<int>(
                                    initialValue: _selectedCategoryId,
                                    isExpanded: true,
                                    decoration: _deco(labelText: 'Category *', prefixIcon: const Icon(Icons.category, size: 18)),
                                    items: categories.map((c) => DropdownMenuItem(value: c.id, child: Text(c.name, overflow: TextOverflow.ellipsis))).toList(),
                                    onChanged: (val) => setState(() => _selectedCategoryId = val),
                                    validator: (v) => v == null ? 'Select category' : null,
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 14),
                            InkWell(
                              borderRadius: BorderRadius.circular(12),
                              onTap: () async {
                                final picked = await showDatePicker(
                                  context: context,
                                  initialDate: _selectedDate,
                                  firstDate: DateTime(2020),
                                  lastDate: DateTime(2030),
                                );
                                if (picked != null) setState(() => _selectedDate = picked);
                              },
                              child: InputDecorator(
                                decoration: _deco(labelText: 'Expense Date *', prefixIcon: const Icon(Icons.calendar_today, size: 18)),
                                child: Text(Formatters.dateIso(_selectedDate), style: const TextStyle(fontSize: 14)),
                              ),
                            ),
                          ],
                        ),
                      ),
                      _section(
                        Icons.payments_outlined,
                        'PAYMENT',
                        Row(
                          children: [
                            Expanded(
                              child: DropdownButtonFormField<String>(
                                initialValue: _paymentMethod,
                                isExpanded: true,
                                decoration: _deco(labelText: 'Payment Method', prefixIcon: const Icon(Icons.payment, size: 18)),
                                items: const [
                                  DropdownMenuItem(value: 'Cash', child: Text('Cash')),
                                  DropdownMenuItem(value: 'UPI', child: Text('UPI')),
                                  DropdownMenuItem(value: 'Bank Transfer', child: Text('Bank Transfer')),
                                  DropdownMenuItem(value: 'Credit Card', child: Text('Credit Card')),
                                  DropdownMenuItem(value: 'Debit Card', child: Text('Debit Card')),
                                  DropdownMenuItem(value: 'Other', child: Text('Other')),
                                ],
                                onChanged: (val) {
                                  if (val != null) setState(() => _paymentMethod = val);
                                },
                              ),
                            ),
                            const SizedBox(width: 12),
                            Expanded(
                              child: DropdownButtonFormField<String>(
                                initialValue: _paymentStatus,
                                isExpanded: true,
                                decoration: _deco(labelText: 'Payment Status', prefixIcon: const Icon(Icons.flag, size: 18)),
                                items: const [
                                  DropdownMenuItem(value: 'Paid', child: Text('Paid')),
                                  DropdownMenuItem(value: 'Pending', child: Text('Pending')),
                                  DropdownMenuItem(value: 'Partially Paid', child: Text('Partially Paid')),
                                  DropdownMenuItem(value: 'Overdue', child: Text('Overdue')),
                                ],
                                onChanged: (val) {
                                  if (val != null) setState(() => _paymentStatus = val);
                                },
                              ),
                            ),
                          ],
                        ),
                      ),
                      _section(
                        Icons.business_center_outlined,
                        'VENDOR & NOTES',
                        Column(
                          children: [
                            Row(
                              children: [
                                Expanded(
                                  child: TextFormField(
                                    controller: _payeeController,
                                    decoration: _deco(labelText: 'Payee / Vendor Name', hintText: 'e.g. Landlord, Electric Board', prefixIcon: const Icon(Icons.business, size: 18)),
                                  ),
                                ),
                                const SizedBox(width: 12),
                                Expanded(
                                  child: TextFormField(
                                    controller: _invoiceController,
                                    decoration: _deco(labelText: 'Invoice / Bill Reference #', hintText: 'e.g. INV-988', prefixIcon: const Icon(Icons.receipt, size: 18)),
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 14),
                            TextFormField(
                              controller: _descController,
                              maxLines: 2,
                              decoration: _deco(labelText: 'Description / Notes', hintText: 'Additional remarks or breakdown...', prefixIcon: const Icon(Icons.notes, size: 18)),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
            const Divider(height: 1),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.end,
                children: [
                  OutlinedButton(
                    style: OutlinedButton.styleFrom(
                      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                    ),
                    onPressed: _isSaving ? null : () => Navigator.pop(context),
                    child: const Text('Cancel'),
                  ),
                  const SizedBox(width: 12),
                  ElevatedButton.icon(
                    style: ElevatedButton.styleFrom(
                      backgroundColor: AppColors.danger,
                      foregroundColor: Colors.white,
                      padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 12),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                    ),
                    icon: _isSaving
                        ? const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(color: Colors.white, strokeWidth: 2))
                        : const Icon(Icons.save),
                    label: Text(_isSaving ? 'Saving...' : 'Save Expense', style: const TextStyle(fontWeight: FontWeight.bold)),
                    onPressed: _isSaving ? null : _saveExpense,
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}