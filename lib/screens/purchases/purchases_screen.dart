import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../components/app_layout.dart';
import '../../core/constants/app_colors.dart';
import '../../core/utils/formatters.dart';
import '../../providers/purchase_provider.dart';
import '../../providers/settings_provider.dart';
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
  final TextEditingController _searchController = TextEditingController();

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  void _showNewPurchaseDialog(BuildContext context) {
    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (context) => const PurchaseFormDialog(),
    );
  }

  Color _statusColor(String status) {
    switch (status.toLowerCase()) {
      case 'received':
      case 'paid':
        return AppColors.success;
      case 'partially received':
      case 'partially paid':
      case 'ordered':
        return AppColors.warning;
      case 'draft':
      case 'unpaid':
        return AppColors.info;
      case 'cancelled':
        return AppColors.danger;
      default:
        return AppColors.primary;
    }
  }

  @override
  Widget build(BuildContext context) {
    final purchaseProvider = Provider.of<PurchaseProvider>(context);
    final symbol = Provider.of<SettingsProvider>(context).currencySymbol;

    final purchases = purchaseProvider.purchases;
    final totalPurchasesCount = purchases.length;
    final receivedCount = purchases.where((p) => p.isReceived).length;
    final pendingCount = purchases.where((p) => p.isOrdered || p.isPartiallyReceived || p.isDraft).length;
    final totalDue = purchases.where((p) => !p.isCancelled).fold<double>(0.0, (sum, p) => sum + p.dueAmount);

    return AppLayout(
      currentRoute: AppRoutes.purchases,
      title: 'Purchase Management & Orders',
      actions: [
        IconButton(
          icon: const Icon(Icons.download_for_offline, color: AppColors.primary),
          tooltip: 'Export Purchases CSV',
          onPressed: () {
            final csvStr = purchaseProvider.exportToCsv();
            showDialog(
              context: context,
              builder: (ctx) => AlertDialog(
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
                title: const Text('Exported Purchase Data (CSV)'),
                content: SizedBox(
                  width: 500,
                  child: TextField(
                    controller: TextEditingController(text: csvStr),
                    maxLines: 10,
                    readOnly: true,
                    decoration: const InputDecoration(border: OutlineInputBorder()),
                  ),
                ),
                actions: [TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Close'))],
              ),
            );
          },
        ),
      ],
      floatingActionButton: FloatingActionButton.extended(
        backgroundColor: AppColors.primary,
        foregroundColor: Colors.white,
        onPressed: () => _showNewPurchaseDialog(context),
        icon: const Icon(Icons.add_shopping_cart),
        label: const Text('New Purchase Order'),
      ),
      body: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Metric Summary Cards
          LayoutBuilder(builder: (ctx, c) {
            final isMobile = c.maxWidth < 700;
            return GridView.count(
              crossAxisCount: isMobile ? 2 : 4,
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              childAspectRatio: isMobile ? 1.8 : 2.2,
              crossAxisSpacing: 12,
              mainAxisSpacing: 12,
              children: [
                _kpiCard('Total Purchase Orders', '$totalPurchasesCount', Icons.shopping_bag, AppColors.primary),
                _kpiCard('Received Orders', '$receivedCount', Icons.check_circle, AppColors.success),
                _kpiCard('Pending / Ordered POs', '$pendingCount', Icons.pending_actions, AppColors.warning),
                _kpiCard('Total Payable Due', Formatters.currency(totalDue, symbol: symbol), Icons.account_balance_wallet, AppColors.danger),
              ],
            );
          }),
          const SizedBox(height: 16),

          // Search & Filter Header Card
          Card(
            elevation: 0,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(14),
              side: BorderSide(color: Theme.of(context).dividerColor.withValues(alpha: 0.35)),
            ),
            child: Padding(
              padding: const EdgeInsets.all(16.0),
              child: Row(
                children: [
                  Expanded(
                    flex: 2,
                    child: TextField(
                      controller: _searchController,
                      decoration: InputDecoration(
                        hintText: 'Search purchase PO #, invoice #, or supplier name...',
                        prefixIcon: const Icon(Icons.search),
                        isDense: true,
                        border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
                      ),
                      onChanged: (val) => purchaseProvider.setSearchQuery(val),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    flex: 1,
                    child: DropdownButtonFormField<String>(
                      initialValue: purchaseProvider.statusFilter,
                      isExpanded: true,
                      decoration: InputDecoration(
                        labelText: 'Status Filter',
                        isDense: true,
                        border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
                      ),
                      items: const [
                        DropdownMenuItem(value: 'All', child: Text('All Status', overflow: TextOverflow.ellipsis)),
                        DropdownMenuItem(value: 'Draft', child: Text('Draft', overflow: TextOverflow.ellipsis)),
                        DropdownMenuItem(value: 'Ordered', child: Text('Ordered', overflow: TextOverflow.ellipsis)),
                        DropdownMenuItem(value: 'Partially Received', child: Text('Partially Recv', overflow: TextOverflow.ellipsis)),
                        DropdownMenuItem(value: 'Received', child: Text('Received', overflow: TextOverflow.ellipsis)),
                        DropdownMenuItem(value: 'Unpaid', child: Text('Unpaid', overflow: TextOverflow.ellipsis)),
                        DropdownMenuItem(value: 'Cancelled', child: Text('Cancelled', overflow: TextOverflow.ellipsis)),
                      ],
                      onChanged: (val) {
                        if (val != null) purchaseProvider.setStatusFilter(val);
                      },
                    ),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 16),

          // Purchases List / Cards View
          Expanded(
            child: purchaseProvider.isLoading
                ? const Center(child: CircularProgressIndicator())
                : purchases.isEmpty
                    ? Center(
                        child: Column(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            Icon(Icons.shopping_bag_outlined, size: 54, color: Colors.grey.shade400),
                            const SizedBox(height: 12),
                            const Text('No purchase orders found.', style: TextStyle(color: Colors.grey, fontSize: 15)),
                          ],
                        ),
                      )
                    : LayoutBuilder(builder: (context, constraints) {
                        final isMobile = constraints.maxWidth < 850;

                        if (isMobile) {
                          return ListView.separated(
                            padding: const EdgeInsets.symmetric(vertical: 4),
                            itemCount: purchases.length,
                            separatorBuilder: (_, __) => const SizedBox(height: 10),
                            itemBuilder: (context, index) {
                              final p = purchases[index];
                              return Card(
                                elevation: 0,
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(14),
                                  side: BorderSide(color: Theme.of(context).dividerColor.withValues(alpha: 0.35)),
                                ),
                                child: InkWell(
                                  borderRadius: BorderRadius.circular(14),
                                  onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => PurchaseDetailsScreen(purchaseId: p.id!))),
                                  child: Padding(
                                    padding: const EdgeInsets.all(16.0),
                                    child: Column(
                                      crossAxisAlignment: CrossAxisAlignment.start,
                                      children: [
                                        Row(
                                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                          children: [
                                            Text(
                                              'PO #${p.purchaseNumber}',
                                              style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 15, color: AppColors.primary),
                                            ),
                                            Text(
                                              Formatters.currency(p.grandTotal, symbol: symbol),
                                              style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16),
                                            ),
                                          ],
                                        ),
                                        const SizedBox(height: 6),
                                        Text(
                                          'Supplier: ${p.supplierName ?? "Supplier #${p.supplierId}"}  •  ${p.purchaseDate.split("T").first}  •  ${p.items.length} item${p.items.length == 1 ? '' : 's'}',
                                          style: const TextStyle(fontSize: 12.5, color: Colors.grey),
                                        ),
                                        const SizedBox(height: 8),
                                        Row(
                                          children: [
                                            Chip(
                                              label: Text(p.purchaseStatus, style: const TextStyle(color: Colors.white, fontSize: 10, fontWeight: FontWeight.bold)),
                                              backgroundColor: _statusColor(p.purchaseStatus),
                                              visualDensity: VisualDensity.compact,
                                            ),
                                            const SizedBox(width: 6),
                                            Chip(
                                              label: Text(p.paymentStatus, style: const TextStyle(color: Colors.white, fontSize: 10, fontWeight: FontWeight.bold)),
                                              backgroundColor: _statusColor(p.paymentStatus),
                                              visualDensity: VisualDensity.compact,
                                            ),
                                            const Spacer(),
                                            if (p.dueAmount > 0)
                                              Text(
                                                'Due: ${Formatters.currency(p.dueAmount, symbol: symbol)}',
                                                style: const TextStyle(color: AppColors.danger, fontWeight: FontWeight.bold, fontSize: 12),
                                              )
                                            else
                                              const Text(
                                                'View Bill ›',
                                                style: TextStyle(color: AppColors.primary, fontWeight: FontWeight.w600, fontSize: 12),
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

                        return Card(
                          elevation: 0,
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(14),
                            side: BorderSide(color: Theme.of(context).dividerColor.withValues(alpha: 0.35)),
                          ),
                          child: SingleChildScrollView(
                            scrollDirection: Axis.vertical,
                            child: SingleChildScrollView(
                              scrollDirection: Axis.horizontal,
                              child: DataTable(
                                headingRowColor: WidgetStatePropertyAll(AppColors.primary.withValues(alpha: 0.05)),
                                columns: const [
                                  DataColumn(label: Text('PO Number')),
                                  DataColumn(label: Text('Supplier Invoice Ref #')),
                                  DataColumn(label: Text('Supplier Vendor')),
                                  DataColumn(label: Text('Date')),
                                  DataColumn(label: Text('Purchase Status')),
                                  DataColumn(label: Text('Payment Status')),
                                  DataColumn(label: Text('Grand Total')),
                                  DataColumn(label: Text('Paid Amount')),
                                  DataColumn(label: Text('Due Amount')),
                                  DataColumn(label: Text('Actions')),
                                ],
                                rows: purchases.map((p) {
                                  return DataRow(cells: [
                                    DataCell(
                                      InkWell(
                                        onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => PurchaseDetailsScreen(purchaseId: p.id!))),
                                        child: Text(p.purchaseNumber, style: const TextStyle(fontWeight: FontWeight.bold, color: AppColors.primary)),
                                      ),
                                    ),
                                    DataCell(Text(p.supplierInvoiceNumber ?? p.invoiceNumber)),
                                    DataCell(Text(p.supplierName ?? 'Supplier #${p.supplierId}')),
                                    DataCell(Text(p.purchaseDate.split("T").first)),
                                    DataCell(
                                      Chip(
                                        label: Text(p.purchaseStatus, style: const TextStyle(color: Colors.white, fontSize: 10, fontWeight: FontWeight.bold)),
                                        backgroundColor: _statusColor(p.purchaseStatus),
                                        visualDensity: VisualDensity.compact,
                                      ),
                                    ),
                                    DataCell(
                                      Chip(
                                        label: Text(p.paymentStatus, style: const TextStyle(color: Colors.white, fontSize: 10, fontWeight: FontWeight.bold)),
                                        backgroundColor: _statusColor(p.paymentStatus),
                                        visualDensity: VisualDensity.compact,
                                      ),
                                    ),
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
                                            onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => PurchaseDetailsScreen(purchaseId: p.id!))),
                                          ),
                                          PopupMenuButton<String>(
                                            icon: const Icon(Icons.more_vert, size: 20),
                                            onSelected: (val) {
                                              if (val == 'details') {
                                                Navigator.push(context, MaterialPageRoute(builder: (_) => PurchaseDetailsScreen(purchaseId: p.id!)));
                                              } else if (val == 'payment') {
                                                showDialog(
                                                  context: context,
                                                  builder: (_) => SupplierPaymentDialog(preselectedPurchase: p),
                                                );
                                              }
                                            },
                                            itemBuilder: (ctx) => [
                                              const PopupMenuItem(value: 'details', child: Row(children: [Icon(Icons.visibility, size: 18, color: AppColors.primary), SizedBox(width: 8), Text('View Purchase Bill & Items')])),
                                              if (p.dueAmount > 0 && !p.isCancelled)
                                                const PopupMenuItem(value: 'payment', child: Row(children: [Icon(Icons.payment, size: 18, color: AppColors.success), SizedBox(width: 8), Text('Record Payment')])),
                                            ],
                                          ),
                                        ],
                                      ),
                                    ),
                                  ]);
                                }).toList(),
                              ),
                            ),
                          ),
                        );
                      }),
          ),
        ],
      ),
    );
  }

  Widget _kpiCard(String title, String value, IconData icon, Color color) {
    return Card(
      elevation: 0,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(14),
        side: BorderSide(color: color.withValues(alpha: 0.25)),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
        child: Row(
          children: [
            Container(
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(color: color.withValues(alpha: 0.12), borderRadius: BorderRadius.circular(10)),
              child: Icon(icon, color: color, size: 22),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisAlignment: MainAxisAlignment.center,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(title, style: const TextStyle(fontSize: 11, color: Colors.grey, fontWeight: FontWeight.w500)),
                  Text(value, style: TextStyle(fontSize: 15, fontWeight: FontWeight.bold, color: color)),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
