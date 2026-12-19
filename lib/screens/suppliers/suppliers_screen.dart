import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../components/app_layout.dart';
import '../../core/constants/app_colors.dart';
import '../../core/utils/formatters.dart';
import '../../models/supplier_model.dart';
import '../../providers/settings_provider.dart';
import '../../providers/supplier_provider.dart';
import '../../providers/purchase_provider.dart';
import '../../routes/app_routes.dart';
import 'supplier_details_screen.dart';
import 'supplier_form_dialog.dart';
import 'supplier_payment_dialog.dart';

class SuppliersScreen extends StatefulWidget {
  const SuppliersScreen({super.key});

  @override
  State<SuppliersScreen> createState() => _SuppliersScreenState();
}

class _SuppliersScreenState extends State<SuppliersScreen> {
  final TextEditingController _searchController = TextEditingController();
  final ScrollController _scrollController = ScrollController();
  bool _isFilterBarVisible = true;
  double _lastScrollOffset = 0.0;
  Offset? _fabOffset;

  @override
  void initState() {
    super.initState();
    _scrollController.addListener(_onScroll);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      Provider.of<SupplierProvider>(context, listen: false).loadSuppliers();
    });
  }

  void _onScroll() {
    if (!_scrollController.hasClients) return;
    final offset = _scrollController.offset;
    if (offset > _lastScrollOffset + 15 && offset > 50 && _isFilterBarVisible) {
      setState(() {
        _isFilterBarVisible = false;
      });
    } else if ((offset < _lastScrollOffset - 15 || offset <= 10) && !_isFilterBarVisible) {
      setState(() {
        _isFilterBarVisible = true;
      });
    }
    _lastScrollOffset = offset;
  }

  @override
  void dispose() {
    _scrollController.removeListener(_onScroll);
    _scrollController.dispose();
    _searchController.dispose();
    super.dispose();
  }

  void _showSupplierDialog(BuildContext context, {SupplierModel? supplier}) {
    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (context) => SupplierFormDialog(supplier: supplier),
    );
  }

  void _showPaymentDialog(BuildContext context, SupplierModel supplier) {
    showDialog(
      context: context,
      builder: (context) => SupplierPaymentDialog(preselectedSupplier: supplier),
    );
  }

  void _confirmDeleteSupplier(BuildContext context, SupplierModel supplier) {
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Delete / Archive Supplier'),
        content: Text('Are you sure you want to delete or archive "${supplier.name}"? If the supplier is linked to purchase orders, it will be safely archived instead of deleted.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
          ElevatedButton(
            style: ElevatedButton.styleFrom(backgroundColor: AppColors.danger),
            onPressed: () async {
              Navigator.pop(ctx);
              final provider = Provider.of<SupplierProvider>(context, listen: false);
              final success = await provider.deleteSupplier(supplier.id!);
              if (mounted && context.mounted) {
                if (success) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(content: Text('Supplier removed or archived successfully'), backgroundColor: AppColors.success),
                  );
                } else if (provider.errorMessage != null) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(content: Text(provider.errorMessage!), backgroundColor: AppColors.warning),
                  );
                }
              }
            },
            child: const Text('Confirm'),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final supplierProvider = Provider.of<SupplierProvider>(context);
    final symbol = Provider.of<SettingsProvider>(context).currencySymbol;

    final suppliers = supplierProvider.suppliers;
    final totalSuppliers = suppliers.length;
    final activeSuppliers = suppliers.where((s) => s.isActive).length;
    final totalOutstanding = suppliers.fold<double>(0.0, (sum, s) => sum + s.outstandingBalance);
    final totalPurchases = suppliers.fold<double>(0.0, (sum, s) => sum + s.totalPurchases);

    final screenSize = MediaQuery.of(context).size;
    final defaultFabX = screenSize.width - 200.0;
    final defaultFabY = screenSize.height - 180.0;
    final fabPosition = _fabOffset ?? Offset(defaultFabX > 10 ? defaultFabX : 10, defaultFabY > 10 ? defaultFabY : 10);

    return AppLayout(
      currentRoute: AppRoutes.suppliers,
      title: 'Supplier & Vendor Management',
      actions: [
        IconButton(
          icon: const Icon(Icons.person_add_alt_1_rounded, color: AppColors.primary),
          tooltip: 'Add Supplier',
          onPressed: () => _showSupplierDialog(context),
        ),
      ],
      floatingActionButton: FloatingActionButton.extended(
        backgroundColor: AppColors.primary,
        foregroundColor: Colors.white,
        onPressed: () => _showSupplierDialog(context),
        icon: const Icon(Icons.business_rounded),
        label: const Text('Add Supplier'),
      ),
      body: RefreshIndicator(
        onRefresh: () async {
          final supplierProv = Provider.of<SupplierProvider>(context, listen: false);
          final purchaseProv = Provider.of<PurchaseProvider>(context, listen: false);
          await supplierProv.loadSuppliers();
          await purchaseProv.loadPurchases();
        },
        child: Stack(
          children: [
            Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
              // Collapsible Metric & Filter Section on Scroll
              AnimatedCrossFade(
                alignment: Alignment.topCenter,
                firstChild: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    // KPI Metric Header Cards
                    LayoutBuilder(builder: (ctx, c) {
                      final isMobile = c.maxWidth < 700;
                      return GridView.count(
                        crossAxisCount: isMobile ? 2 : 4,
                        shrinkWrap: true,
                        physics: const NeverScrollableScrollPhysics(),
                        childAspectRatio: isMobile ? 1.8 : 2.2,
                        crossAxisSpacing: 10,
                        mainAxisSpacing: 10,
                        children: [
                          _kpiCard('Total Suppliers', '$totalSuppliers', Icons.business, AppColors.primary),
                          _kpiCard('Active Vendors', '$activeSuppliers', Icons.check_circle, AppColors.success),
                          _kpiCard('Total Due Balance', Formatters.currency(totalOutstanding, symbol: symbol), Icons.account_balance_wallet, AppColors.danger),
                          _kpiCard('Total Purchase Value', Formatters.currency(totalPurchases, symbol: symbol), Icons.shopping_bag, AppColors.info),
                        ],
                      );
                    }),
                    const SizedBox(height: 8),

                    // Search & Filter Bar Card (Adaptive Layout)
                    Card(
                      child: Padding(
                        padding: const EdgeInsets.all(12.0),
                        child: LayoutBuilder(builder: (ctx, constraints) {
                          final isMobile = constraints.maxWidth < 720;

                          final searchField = TextField(
                            controller: _searchController,
                            decoration: const InputDecoration(
                              hintText: 'Search supplier by name, company, phone, code or GSTIN...',
                              prefixIcon: Icon(Icons.search),
                              isDense: true,
                            ),
                            onChanged: (val) => supplierProvider.setSearchQuery(val),
                          );

                          final statusDropdown = DropdownButtonFormField<String>(
                            initialValue: supplierProvider.statusFilter,
                            isExpanded: true,
                            decoration: const InputDecoration(labelText: 'Status Filter', isDense: true),
                            items: const [
                              DropdownMenuItem(value: 'all', child: Text('All Suppliers', overflow: TextOverflow.ellipsis)),
                              DropdownMenuItem(value: 'active', child: Text('Active Only', overflow: TextOverflow.ellipsis)),
                              DropdownMenuItem(value: 'inactive', child: Text('Inactive Only', overflow: TextOverflow.ellipsis)),
                              DropdownMenuItem(value: 'archived', child: Text('Archived', overflow: TextOverflow.ellipsis)),
                            ],
                            onChanged: (val) {
                              if (val != null) supplierProvider.setStatusFilter(val);
                            },
                          );

                          final sortDropdown = DropdownButtonFormField<String>(
                            initialValue: supplierProvider.sortBy,
                            isExpanded: true,
                            decoration: const InputDecoration(labelText: 'Sort By', isDense: true),
                            items: const [
                              DropdownMenuItem(value: 'name_asc', child: Text('Name (A-Z)', overflow: TextOverflow.ellipsis)),
                              DropdownMenuItem(value: 'name_desc', child: Text('Name (Z-A)', overflow: TextOverflow.ellipsis)),
                              DropdownMenuItem(value: 'balance_desc', child: Text('Highest Due', overflow: TextOverflow.ellipsis)),
                              DropdownMenuItem(value: 'balance_asc', child: Text('Lowest Due', overflow: TextOverflow.ellipsis)),
                              DropdownMenuItem(value: 'last_purchase', child: Text('Recent Purchase', overflow: TextOverflow.ellipsis)),
                            ],
                            onChanged: (val) {
                              if (val != null) supplierProvider.setSortBy(val);
                            },
                          );

                          if (isMobile) {
                            return Column(
                              children: [
                                searchField,
                                const SizedBox(height: 10),
                                Row(
                                  children: [
                                    Expanded(child: statusDropdown),
                                    const SizedBox(width: 8),
                                    Expanded(child: sortDropdown),
                                  ],
                                ),
                              ],
                            );
                          }

                          return Row(
                            children: [
                              Expanded(flex: 2, child: searchField),
                              const SizedBox(width: 12),
                              Expanded(flex: 1, child: statusDropdown),
                              const SizedBox(width: 12),
                              Expanded(flex: 1, child: sortDropdown),
                            ],
                          );
                        }),
                      ),
                    ),
                    const SizedBox(height: 6),
                  ],
                ),
                secondChild: Container(
                  width: double.infinity,
                  margin: const EdgeInsets.only(bottom: 6),
                  padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                  decoration: BoxDecoration(
                    color: AppColors.primary.withValues(alpha: 0.08),
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(color: AppColors.primary.withValues(alpha: 0.2)),
                  ),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      InkWell(
                        onTap: () => setState(() => _isFilterBarVisible = true),
                        child: const Row(
                          children: [
                            Icon(Icons.filter_list, size: 16, color: AppColors.primary),
                            SizedBox(width: 6),
                            Text(
                              'Filters & Search Collapsed (Tap to Show)',
                              style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: AppColors.primary),
                            ),
                            SizedBox(width: 4),
                            Icon(Icons.keyboard_arrow_down, size: 16, color: AppColors.primary),
                          ],
                        ),
                      ),
                      Text(
                        '${suppliers.length} Suppliers',
                        style: const TextStyle(fontSize: 11, fontWeight: FontWeight.bold, color: Colors.grey),
                      ),
                    ],
                  ),
                ),
                crossFadeState: _isFilterBarVisible ? CrossFadeState.showFirst : CrossFadeState.showSecond,
                duration: const Duration(milliseconds: 250),
              ),

              // Suppliers List / Grid View (Adaptive & Scroll Connected)
              Expanded(
                child: supplierProvider.isLoading
                    ? const Center(child: CircularProgressIndicator())
                    : suppliers.isEmpty
                        ? const Center(child: Text('No suppliers found matching your criteria.'))
                        : LayoutBuilder(builder: (ctx, constraints) {
                            final isMobile = constraints.maxWidth < 750;

                            if (isMobile) {
                              return ListView.separated(
                                controller: _scrollController,
                                padding: const EdgeInsets.only(bottom: 110),
                                itemCount: suppliers.length,
                                separatorBuilder: (_, __) => const SizedBox(height: 10),
                                itemBuilder: (ctx, idx) {
                                  final s = suppliers[idx];
                                  return _buildMobileSupplierCard(s, symbol);
                                },
                              );
                            }

                            return Card(
                              child: SingleChildScrollView(
                                controller: _scrollController,
                                scrollDirection: Axis.vertical,
                                child: SingleChildScrollView(
                                  scrollDirection: Axis.horizontal,
                                  child: DataTable(
                                    headingRowColor: WidgetStatePropertyAll(AppColors.primary.withValues(alpha: 0.06)),
                                    columns: const [
                                      DataColumn(label: Text('Code')),
                                      DataColumn(label: Text('Supplier Name')),
                                      DataColumn(label: Text('Company Name')),
                                      DataColumn(label: Text('Mobile / Phone')),
                                      DataColumn(label: Text('GSTIN')),
                                      DataColumn(label: Text('Payment Terms')),
                                      DataColumn(label: Text('Outstanding Due')),
                                      DataColumn(label: Text('Status')),
                                      DataColumn(label: Text('Actions')),
                                    ],
                                    rows: suppliers.map((s) {
                                      return DataRow(cells: [
                                        DataCell(Text(s.supplierCode ?? 'SUP-${s.id}', style: const TextStyle(fontWeight: FontWeight.bold))),
                                        DataCell(
                                          InkWell(
                                            onTap: () => Navigator.push(
                                              context,
                                              MaterialPageRoute(builder: (_) => SupplierDetailsScreen(supplierId: s.id!)),
                                            ),
                                            child: Text(s.name, style: const TextStyle(fontWeight: FontWeight.bold, color: AppColors.primary)),
                                          ),
                                        ),
                                        DataCell(Text(s.companyName ?? '-')),
                                        DataCell(Text(s.effectivePhone)),
                                        DataCell(Text(s.gstin ?? 'Unregistered')),
                                        DataCell(Text(s.paymentTerms ?? 'Net 30')),
                                        DataCell(
                                          Text(
                                            Formatters.currency(s.outstandingBalance, symbol: symbol),
                                            style: TextStyle(
                                              fontWeight: FontWeight.bold,
                                              color: s.outstandingBalance > 0 ? AppColors.danger : AppColors.success,
                                            ),
                                          ),
                                        ),
                                        DataCell(
                                          Chip(
                                            label: Text(s.status.toUpperCase(), style: const TextStyle(color: Colors.white, fontSize: 10, fontWeight: FontWeight.bold)),
                                            backgroundColor: s.isActive ? AppColors.success : AppColors.danger,
                                            visualDensity: VisualDensity.compact,
                                          ),
                                        ),
                                        DataCell(
                                          PopupMenuButton<String>(
                                            icon: const Icon(Icons.more_vert, size: 20),
                                            onSelected: (val) {
                                              if (val == 'details') {
                                                Navigator.push(context, MaterialPageRoute(builder: (_) => SupplierDetailsScreen(supplierId: s.id!)));
                                              } else if (val == 'edit') {
                                                _showSupplierDialog(context, supplier: s);
                                              } else if (val == 'payment') {
                                                _showPaymentDialog(context, s);
                                              } else if (val == 'delete') {
                                                _confirmDeleteSupplier(context, s);
                                              }
                                            },
                                            itemBuilder: (ctx) => [
                                              const PopupMenuItem(value: 'details', child: Row(children: [Icon(Icons.visibility, size: 18, color: AppColors.primary), SizedBox(width: 8), Text('View Full Details & Ledger')])),
                                              const PopupMenuItem(value: 'edit', child: Row(children: [Icon(Icons.edit, size: 18, color: AppColors.info), SizedBox(width: 8), Text('Edit Supplier')])),
                                              const PopupMenuItem(value: 'payment', child: Row(children: [Icon(Icons.payment, size: 18, color: AppColors.success), SizedBox(width: 8), Text('Record Payment')])),
                                              const PopupMenuItem(value: 'delete', child: Row(children: [Icon(Icons.archive, size: 18, color: AppColors.danger), SizedBox(width: 8), Text('Delete / Archive')])),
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

          // Draggable Floating Button ("Add Supplier")
          Positioned(
            left: fabPosition.dx,
            top: fabPosition.dy,
            child: GestureDetector(
              onPanUpdate: (details) {
                setState(() {
                  final newX = fabPosition.dx + details.delta.dx;
                  final newY = fabPosition.dy + details.delta.dy;
                  final clampedX = newX.clamp(10.0, (screenSize.width - 180.0).clamp(10.0, 2000.0));
                  final clampedY = newY.clamp(10.0, (screenSize.height - 120.0).clamp(10.0, 2000.0));
                  _fabOffset = Offset(clampedX, clampedY);
                });
              },
              child: Material(
                elevation: 8,
                borderRadius: BorderRadius.circular(30),
                color: AppColors.primary,
                shadowColor: Colors.black.withValues(alpha: 0.4),
                child: InkWell(
                  borderRadius: BorderRadius.circular(30),
                  onTap: () => _showSupplierDialog(context),
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(30),
                      gradient: LinearGradient(
                        colors: [
                          AppColors.primary,
                          AppColors.primary.withValues(alpha: 0.85),
                        ],
                      ),
                    ),
                    child: const Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(Icons.person_add, color: Colors.white, size: 20),
                        SizedBox(width: 8),
                        Text(
                          'Add Supplier',
                          style: TextStyle(
                            color: Colors.white,
                            fontWeight: FontWeight.bold,
                            fontSize: 13,
                          ),
                        ),
                        SizedBox(width: 6),
                        Icon(Icons.drag_indicator, color: Colors.white70, size: 16),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
      ),
    );
  }

  Widget _buildMobileSupplierCard(SupplierModel s, String symbol) {
    return Card(
      child: InkWell(
        borderRadius: BorderRadius.circular(12),
        onTap: () => Navigator.push(
          context,
          MaterialPageRoute(builder: (_) => SupplierDetailsScreen(supplierId: s.id!)),
        ),
        child: Padding(
          padding: const EdgeInsets.all(14.0),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // Header Row: Code Badge + Supplier Name + Status Chip
              Row(
                children: [
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                    decoration: BoxDecoration(
                      color: AppColors.primary.withValues(alpha: 0.12),
                      borderRadius: BorderRadius.circular(6),
                    ),
                    child: Text(
                      s.supplierCode ?? 'SUP-${s.id}',
                      style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 11, color: AppColors.primary),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      s.name,
                      style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 15),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                  Chip(
                    label: Text(s.status.toUpperCase(), style: const TextStyle(color: Colors.white, fontSize: 9, fontWeight: FontWeight.bold)),
                    backgroundColor: s.isActive ? AppColors.success : AppColors.danger,
                    visualDensity: VisualDensity.compact,
                  ),
                ],
              ),
              const SizedBox(height: 6),

              // Company Name & Contact Details
              if (s.companyName != null && s.companyName!.isNotEmpty)
                Text(
                  '🏢 ${s.companyName}',
                  style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: Colors.grey),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              const SizedBox(height: 4),
              Row(
                children: [
                  const Icon(Icons.phone, size: 14, color: AppColors.primary),
                  const SizedBox(width: 4),
                  Text(s.effectivePhone.isNotEmpty ? s.effectivePhone : 'No Phone', style: const TextStyle(fontSize: 12)),
                  const SizedBox(width: 12),
                  const Icon(Icons.receipt_long, size: 14, color: Colors.grey),
                  const SizedBox(width: 4),
                  Expanded(
                    child: Text(
                      s.gstin ?? 'Unregistered',
                      style: const TextStyle(fontSize: 11, color: Colors.grey),
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              const Divider(height: 1),
              const SizedBox(height: 10),

              // Bottom Row: Due Balance + Action Buttons
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text('Total Outstanding Due:', style: TextStyle(fontSize: 10, color: Colors.grey)),
                      Text(
                        Formatters.currency(s.outstandingBalance, symbol: symbol),
                        style: TextStyle(
                          fontWeight: FontWeight.bold,
                          fontSize: 14,
                          color: s.outstandingBalance > 0 ? AppColors.danger : AppColors.success,
                        ),
                      ),
                    ],
                  ),
                  Wrap(
                    spacing: 6,
                    children: [
                      ElevatedButton.icon(
                        style: ElevatedButton.styleFrom(
                          backgroundColor: AppColors.success,
                          visualDensity: VisualDensity.compact,
                          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                        ),
                        icon: const Icon(Icons.payment, size: 14),
                        label: const Text('Pay', style: TextStyle(fontSize: 11)),
                        onPressed: () => _showPaymentDialog(context, s),
                      ),
                      OutlinedButton.icon(
                        style: OutlinedButton.styleFrom(
                          visualDensity: VisualDensity.compact,
                          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                        ),
                        icon: const Icon(Icons.visibility, size: 14),
                        label: const Text('Ledger', style: TextStyle(fontSize: 11)),
                        onPressed: () => Navigator.push(
                          context,
                          MaterialPageRoute(builder: (_) => SupplierDetailsScreen(supplierId: s.id!)),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _kpiCard(String title, String value, IconData icon, Color color) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 12.0, vertical: 10.0),
        child: Row(
          children: [
            Container(
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(color: color.withValues(alpha: 0.12), borderRadius: BorderRadius.circular(8)),
              child: Icon(icon, color: color, size: 22),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisAlignment: MainAxisAlignment.center,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(title, style: const TextStyle(fontSize: 11, color: Colors.grey)),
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
