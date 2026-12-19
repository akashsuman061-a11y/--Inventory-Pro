import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../components/app_layout.dart';
import '../../core/constants/app_colors.dart';
import '../../core/utils/formatters.dart';
import '../../models/purchase_model.dart';
import '../../providers/purchase_provider.dart';
import '../../providers/settings_provider.dart';
import '../../providers/supplier_provider.dart';
import '../../routes/app_routes.dart';

import 'purchase_details_screen.dart';
import 'purchase_form_dialog.dart';
import '../suppliers/supplier_payment_dialog.dart';

class PurchasesScreen extends StatefulWidget {
  const PurchasesScreen({super.key});

  @override
  State<PurchasesScreen> createState() => _PurchasesScreenState();
}

class _PurchasesScreenState extends State<PurchasesScreen> {
  static const Color _royalIndigo = Color(0xFF1E1B4B);
  static const Color _royalGold = Color(0xFFD97706);

  final TextEditingController _searchController = TextEditingController();

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  Color _statusColor(String status) {
    switch (status) {
      case 'Received':
      case 'Paid':
        return AppColors.success;
      case 'Ordered':
      case 'Partially Received':
      case 'Partially Paid':
        return AppColors.warning;
      case 'Draft':
        return Colors.blue;
      case 'Unpaid':
      case 'Cancelled':
        return AppColors.danger;
      default:
        return AppColors.info;
    }
  }

  IconData _statusSymbol(String status) {
    switch (status) {
      case 'Received':
      case 'Paid':
        return Icons.check_circle_rounded;
      case 'Ordered':
      case 'Partially Received':
      case 'Partially Paid':
        return Icons.hourglass_top_rounded;
      case 'Draft':
        return Icons.edit_note_rounded;
      case 'Unpaid':
        return Icons.account_balance_wallet_rounded;
      case 'Cancelled':
        return Icons.cancel_rounded;
      default:
        return Icons.info_outline_rounded;
    }
  }

  void _showNewPurchaseDialog(BuildContext context) {
    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => const PurchaseFormDialog(),
    ).then((_) {
      if (mounted) {
        Provider.of<PurchaseProvider>(context, listen: false).loadPurchases();
        Provider.of<SupplierProvider>(context, listen: false).loadSuppliers();
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final purchaseProvider = Provider.of<PurchaseProvider>(context);
    final symbol = Provider.of<SettingsProvider>(context).currencySymbol;
    final isDark = Theme.of(context).brightness == Brightness.dark;

    final purchases = purchaseProvider.purchases;
    final totalPurchasesCount = purchases.length;
    final receivedCount = purchases.where((p) => p.isReceived).length;
    final pendingCount = purchases
        .where((p) => p.isOrdered || p.isPartiallyReceived || p.isDraft)
        .length;
    final totalDue = purchases
        .where((p) => !p.isCancelled)
        .fold<double>(0.0, (sum, p) => sum + p.dueAmount);

    final accentPrimary = isDark ? _royalGold : _royalIndigo;

    return AppLayout(
      currentRoute: AppRoutes.purchases,
      title: 'Purchase Management & Orders',
      actions: const [],
      floatingActionButton: FloatingActionButton.extended(
        backgroundColor: _royalIndigo,
        foregroundColor: _royalGold,
        elevation: 5,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(14),
          side: const BorderSide(color: _royalGold, width: 1.1),
        ),
        onPressed: () => _showNewPurchaseDialog(context),
        icon: const Icon(Icons.add_shopping_cart_rounded, size: 20),
        label: const Text(
          'New PO',
          style: TextStyle(fontWeight: FontWeight.w800),
        ),
      ),
      body: RefreshIndicator(
        onRefresh: () async {
          await Provider.of<PurchaseProvider>(context, listen: false).loadPurchases();
          await Provider.of<SupplierProvider>(context, listen: false).loadSuppliers();
        },
        child: SingleChildScrollView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 96),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // 1. Single Horizontal Scrollable Line for KPI Cards
              Container(
                width: double.infinity,
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 10),
                decoration: BoxDecoration(
                  gradient: const LinearGradient(
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                    colors: [Color(0xFF141136), _royalIndigo],
                  ),
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(
                    color: _royalGold.withValues(alpha: 0.45),
                    width: 1,
                  ),
                ),
                child: SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  child: Row(
                    children: [
                      _compactStatTile(
                        'Total POs',
                        '$totalPurchasesCount',
                        Icons.shopping_bag_rounded,
                        _royalGold,
                      ),
                      const SizedBox(width: 8),
                      _compactStatTile(
                        'Received',
                        '$receivedCount',
                        Icons.check_circle_rounded,
                        const Color(0xFF34D399),
                      ),
                      const SizedBox(width: 8),
                      _compactStatTile(
                        'Pending',
                        '$pendingCount',
                        Icons.hourglass_top_rounded,
                        const Color(0xFFFBBF24),
                      ),
                      const SizedBox(width: 8),
                      _compactStatTile(
                        'Payable Due',
                        Formatters.currency(totalDue, symbol: symbol),
                        Icons.account_balance_wallet_rounded,
                        const Color(0xFFF87171),
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 12),

              // 2. Search & Status Filter Row (Below KPIs)
              Align(
                alignment: Alignment.centerLeft,
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 680),
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                    decoration: BoxDecoration(
                      color: Theme.of(context).cardColor,
                      borderRadius: BorderRadius.circular(13),
                      border: Border.all(
                        color: isDark
                            ? Colors.white12
                            : _royalIndigo.withValues(alpha: 0.12),
                      ),
                    ),
                    child: LayoutBuilder(builder: (context, constraints) {
                      final isNarrow = constraints.maxWidth < 620;

                      final searchField = TextField(
                        controller: _searchController,
                        style: const TextStyle(fontSize: 13),
                        decoration: InputDecoration(
                          hintText: 'Search PO / supplier...',
                          hintStyle: const TextStyle(fontSize: 12),
                          prefixIcon: Icon(Icons.search_rounded,
                              size: 18, color: accentPrimary),
                          isDense: true,
                          contentPadding: const EdgeInsets.symmetric(
                              horizontal: 8, vertical: 8),
                          filled: true,
                          fillColor: isDark
                              ? Colors.white.withValues(alpha: 0.04)
                              : _royalIndigo.withValues(alpha: 0.03),
                          border: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(10),
                            borderSide: BorderSide.none,
                          ),
                        ),
                        onChanged: (val) =>
                            purchaseProvider.setSearchQuery(val),
                      );

                      final statusDropdown = DropdownButtonFormField<String>(
                        initialValue: purchaseProvider.statusFilter,
                        isExpanded: true,
                        style: TextStyle(
                          fontSize: 12.5,
                          color: isDark ? Colors.white : Colors.black87,
                        ),
                        decoration: InputDecoration(
                          labelText: 'Status',
                          labelStyle: const TextStyle(fontSize: 11),
                          isDense: true,
                          contentPadding: const EdgeInsets.symmetric(
                              horizontal: 10, vertical: 7),
                          border: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(10),
                          ),
                        ),
                        items: const [
                          DropdownMenuItem(
                              value: 'All',
                              child: Text('All Status',
                                  overflow: TextOverflow.ellipsis)),
                          DropdownMenuItem(
                              value: 'Draft',
                              child: Text('Draft',
                                  overflow: TextOverflow.ellipsis)),
                          DropdownMenuItem(
                              value: 'Ordered',
                              child: Text('Ordered',
                                  overflow: TextOverflow.ellipsis)),
                          DropdownMenuItem(
                              value: 'Partially Received',
                              child: Text('Partially Recv',
                                  overflow: TextOverflow.ellipsis)),
                          DropdownMenuItem(
                              value: 'Received',
                              child: Text('Received',
                                  overflow: TextOverflow.ellipsis)),
                          DropdownMenuItem(
                              value: 'Unpaid',
                              child: Text('Unpaid',
                                  overflow: TextOverflow.ellipsis)),
                          DropdownMenuItem(
                              value: 'Cancelled',
                              child: Text('Cancelled',
                                  overflow: TextOverflow.ellipsis)),
                        ],
                        onChanged: (val) {
                          if (val != null) {
                            purchaseProvider.setStatusFilter(val);
                          }
                        },
                      );

                      if (isNarrow) {
                        return Column(
                          children: [
                            searchField,
                            const SizedBox(height: 8),
                            statusDropdown,
                          ],
                        );
                      }

                      return Row(
                        children: [
                          Expanded(flex: 3, child: searchField),
                          const SizedBox(width: 8),
                          Expanded(flex: 2, child: statusDropdown),
                        ],
                      );
                    }),
                  ),
                ),
              ),
              const SizedBox(height: 12),

              // 3. Purchases List & Scrollable View
              purchaseProvider.isLoading
                  ? const Center(
                      child: Padding(
                        padding: EdgeInsets.all(40),
                        child: CircularProgressIndicator(),
                      ),
                    )
                  : purchases.isEmpty
                      ? Center(
                          child: Padding(
                            padding: const EdgeInsets.all(40),
                            child: Column(
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: [
                                Icon(Icons.shopping_bag_outlined,
                                    size: 48,
                                    color: _royalGold.withValues(alpha: 0.7)),
                                const SizedBox(height: 10),
                                Text(
                                  'No purchase orders found.',
                                  style: TextStyle(
                                    color: isDark ? Colors.white60 : Colors.black54,
                                    fontSize: 14.5,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        )
                      : LayoutBuilder(builder: (context, constraints) {
                          final isMobile = constraints.maxWidth < 850;

                          if (isMobile) {
                            return ListView.separated(
                              shrinkWrap: true,
                              physics: const NeverScrollableScrollPhysics(),
                              itemCount: purchases.length,
                              separatorBuilder: (_, __) =>
                                  const SizedBox(height: 8),
                              itemBuilder: (context, index) {
                                final p = purchases[index];
                                final supplierLabel =
                                    p.supplierName ?? 'Supplier #${p.supplierId}';
                                return Container(
                                  decoration: BoxDecoration(
                                    color: Theme.of(context).cardColor,
                                    borderRadius: BorderRadius.circular(14),
                                    border: Border.all(
                                      color: isDark
                                          ? Colors.white12
                                          : _royalIndigo.withValues(alpha: 0.1),
                                    ),
                                  ),
                                  child: InkWell(
                                    borderRadius: BorderRadius.circular(14),
                                    onTap: () => Navigator.push(
                                      context,
                                      MaterialPageRoute(
                                        builder: (_) => PurchaseDetailsScreen(
                                            purchaseId: p.id!),
                                      ),
                                    ),
                                    child: Padding(
                                      padding: const EdgeInsets.all(13.0),
                                      child: Column(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.start,
                                        children: [
                                          Row(
                                            mainAxisAlignment:
                                                MainAxisAlignment.spaceBetween,
                                            children: [
                                              Expanded(
                                                child: Text(
                                                  'PO #${p.purchaseNumber}',
                                                  style: TextStyle(
                                                    fontWeight: FontWeight.w800,
                                                    fontSize: 14,
                                                    color: accentPrimary,
                                                  ),
                                                  overflow: TextOverflow.ellipsis,
                                                ),
                                              ),
                                              Container(
                                                padding: const EdgeInsets.symmetric(
                                                    horizontal: 8, vertical: 3),
                                                decoration: BoxDecoration(
                                                  color: _statusBg(p.purchaseStatus),
                                                  borderRadius:
                                                      BorderRadius.circular(8),
                                                ),
                                                child: Text(
                                                  p.purchaseStatus,
                                                  style: TextStyle(
                                                    fontSize: 11,
                                                    fontWeight: FontWeight.w800,
                                                    color: _statusFg(p.purchaseStatus),
                                                  ),
                                                ),
                                              ),
                                            ],
                                          ),
                                          const SizedBox(height: 6),
                                          Row(
                                            children: [
                                              const Icon(Icons.storefront_rounded,
                                                  size: 14, color: _royalGold),
                                              const SizedBox(width: 5),
                                              Expanded(
                                                child: Text(
                                                  supplierLabel,
                                                  style: TextStyle(
                                                    fontSize: 13,
                                                    fontWeight: FontWeight.w600,
                                                    color: isDark
                                                        ? Colors.white
                                                        : Colors.black87,
                                                  ),
                                                  overflow: TextOverflow.ellipsis,
                                                ),
                                              ),
                                              Text(
                                                '${p.purchaseDate.split("T").first} • ${p.items.length} item${p.items.length == 1 ? '' : 's'}',
                                                style: TextStyle(
                                                  fontSize: 11.5,
                                                  color: isDark
                                                      ? Colors.white60
                                                      : Colors.black54,
                                                ),
                                              ),
                                            ],
                                          ),
                                          const SizedBox(height: 8),
                                          Wrap(
                                            spacing: 6,
                                            runSpacing: 4,
                                            crossAxisAlignment:
                                                WrapCrossAlignment.center,
                                            children: [
                                              _symbolBadge(p.purchaseStatus),
                                              _symbolBadge(p.paymentStatus),
                                              if (p.dueAmount > 0)
                                                Text(
                                                  'Due: ${Formatters.currency(p.dueAmount, symbol: symbol)}',
                                                  style: const TextStyle(
                                                      color: AppColors.danger,
                                                      fontWeight: FontWeight.bold,
                                                      fontSize: 12),
                                                ),
                                            ],
                                          ),
                                        ],
                                      ),
                                    ),
                                  ),
                                );
                              },
                            );
                          }

                          return _buildDesktopTable(context, purchases, symbol, isDark);
                        }),
            ],
          ),
        ),
      ),
    );
  }

  Widget _symbolBadge(String status) {
    final color = _statusColor(status);
    final symbolIcon = _statusSymbol(status);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: color,
        borderRadius: BorderRadius.circular(20),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(symbolIcon, size: 12, color: Colors.white),
          const SizedBox(width: 4),
          Text(
            status,
            style: const TextStyle(
              color: Colors.white,
              fontSize: 10,
              fontWeight: FontWeight.bold,
            ),
          ),
        ],
      ),
    );
  }

  Widget _compactStatTile(
      String title, String value, IconData icon, Color accent) {
    return Container(
      width: 145,
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: Colors.white.withValues(alpha: 0.15)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, color: accent, size: 18),
          const SizedBox(width: 8),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisAlignment: MainAxisAlignment.center,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  title,
                  style: TextStyle(
                    fontSize: 10.5,
                    color: Colors.white.withValues(alpha: 0.75),
                    fontWeight: FontWeight.w600,
                  ),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
                FittedBox(
                  fit: BoxFit.scaleDown,
                  alignment: Alignment.centerLeft,
                  child: Text(
                    value,
                    style: TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.w800,
                      color: accent,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Color _statusBg(String status) {
    return _statusColor(status).withValues(alpha: 0.15);
  }

  Color _statusFg(String status) {
    return _statusColor(status);
  }

  Widget _buildDesktopTable(
      BuildContext context, List<PurchaseModel> purchases, String symbol, bool isDark) {
    return SingleChildScrollView(
      scrollDirection: Axis.vertical,
      child: SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        child: DataTable(
          headingRowColor: WidgetStatePropertyAll(
              _royalIndigo.withValues(alpha: isDark ? 0.25 : 0.08)),
          columns: const [
            DataColumn(label: Text('PO #')),
            DataColumn(label: Text('Supplier')),
            DataColumn(label: Text('Invoice Ref #')),
            DataColumn(label: Text('Date')),
            DataColumn(label: Text('Status')),
            DataColumn(label: Text('Payment')),
            DataColumn(label: Text('Total')),
            DataColumn(label: Text('Paid')),
            DataColumn(label: Text('Due')),
            DataColumn(label: Text('Actions')),
          ],
          rows: purchases.map((p) {
            final supplierLabel = p.supplierName ?? 'Supplier #${p.supplierId}';
            return DataRow(cells: [
              DataCell(
                InkWell(
                  onTap: () => Navigator.push(
                    context,
                    MaterialPageRoute(
                      builder: (_) => PurchaseDetailsScreen(purchaseId: p.id!),
                    ),
                  ),
                  child: Text(
                    'PO #${p.purchaseNumber}',
                    style: const TextStyle(
                      fontWeight: FontWeight.w800,
                      color: AppColors.primary,
                    ),
                  ),
                ),
              ),
              DataCell(Text(supplierLabel, style: const TextStyle(fontWeight: FontWeight.w600))),
              DataCell(Text(p.supplierInvoiceNumber ?? p.invoiceNumber)),
              DataCell(Text(p.purchaseDate.split("T").first)),
              DataCell(_symbolBadge(p.purchaseStatus)),
              DataCell(_symbolBadge(p.paymentStatus)),
              DataCell(Text(Formatters.currency(p.grandTotal, symbol: symbol), style: const TextStyle(fontWeight: FontWeight.bold))),
              DataCell(Text(Formatters.currency(p.paidAmount, symbol: symbol))),
              DataCell(Text(Formatters.currency(p.dueAmount, symbol: symbol), style: TextStyle(fontWeight: FontWeight.bold, color: p.dueAmount > 0 ? AppColors.danger : AppColors.success))),
              DataCell(
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    IconButton(
                      icon: const Icon(Icons.receipt_long_outlined, size: 19, color: AppColors.primary),
                      tooltip: 'View Purchase Bill',
                      onPressed: () => Navigator.push(
                        context,
                        MaterialPageRoute(
                          builder: (_) => PurchaseDetailsScreen(purchaseId: p.id!),
                        ),
                      ),
                    ),
                    if (p.dueAmount > 0 && !p.isCancelled)
                      IconButton(
                        icon: const Icon(Icons.payment, size: 19, color: AppColors.success),
                        tooltip: 'Record Payment',
                        onPressed: () => showDialog(
                          context: context,
                          builder: (_) => SupplierPaymentDialog(preselectedPurchase: p),
                        ),
                      ),
                  ],
                ),
              ),
            ]);
          }).toList(),
        ),
      ),
    );
  }
}
