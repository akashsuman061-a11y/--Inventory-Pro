import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../components/app_layout.dart';
import '../../core/constants/app_colors.dart';
import '../../core/utils/formatters.dart';
import '../../models/product_supplier_model.dart';
import '../../models/purchase_model.dart';
import '../../models/purchase_return_model.dart';
import '../../models/supplier_ledger_model.dart';
import '../../models/supplier_model.dart';
import '../../models/supplier_payment_model.dart';
import '../../providers/purchase_provider.dart';
import '../../providers/settings_provider.dart';
import '../../providers/supplier_provider.dart';
import '../../routes/app_routes.dart';
import '../../services/product_supplier_service.dart';
import '../../services/purchase_return_service.dart';
import '../../services/supplier_ledger_service.dart';
import '../../services/supplier_payment_service.dart';
import '../purchases/purchase_details_screen.dart';
import '../purchases/purchase_form_dialog.dart';
import '../purchases/purchase_return_dialog.dart';
import 'supplier_form_dialog.dart';
import 'supplier_payment_dialog.dart';

class SupplierDetailsScreen extends StatefulWidget {
  final int supplierId;

  const SupplierDetailsScreen({super.key, required this.supplierId});

  @override
  State<SupplierDetailsScreen> createState() => _SupplierDetailsScreenState();
}

class _SupplierDetailsScreenState extends State<SupplierDetailsScreen> with SingleTickerProviderStateMixin {
  late TabController _tabController;

  SupplierModel? _supplier;
  bool _isLoading = true;

  final SupplierLedgerService _ledgerService = SupplierLedgerService();
  final SupplierPaymentService _paymentService = SupplierPaymentService();
  final PurchaseReturnService _returnService = PurchaseReturnService();
  final ProductSupplierService _productSupplierService = ProductSupplierService();

  List<SupplierLedgerModel> _ledgerEntries = [];
  List<SupplierPaymentModel> _payments = [];
  List<PurchaseReturnModel> _returns = [];
  List<ProductSupplierModel> _productLinks = [];

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 6, vsync: this);
    _loadAllSupplierData();
  }

  @override
  void dispose() {
    _tabController.dispose();
    super.dispose();
  }

  Future<void> _loadAllSupplierData() async {
    setState(() => _isLoading = true);

    final suppProvider = Provider.of<SupplierProvider>(context, listen: false);
    final supp = await suppProvider.getSupplierById(widget.supplierId);

    if (supp != null) {
      final ledger = await _ledgerService.getLedgerForSupplier(widget.supplierId);
      final pmts = await _paymentService.getPaymentsForSupplier(widget.supplierId);
      final rets = await _returnService.getReturnsForSupplier(widget.supplierId);
      final prods = await _productSupplierService.getProductsForSupplier(widget.supplierId);

      if (mounted) {
        setState(() {
          _supplier = supp;
          _ledgerEntries = ledger;
          _payments = pmts;
          _returns = rets;
          _productLinks = prods;
          _isLoading = false;
        });
      }
    } else if (mounted) {
      setState(() => _isLoading = false);
    }
  }

  void _showRecordPaymentDialog() {
    if (_supplier == null) return;
    showDialog(
      context: context,
      builder: (ctx) => SupplierPaymentDialog(preselectedSupplier: _supplier),
    ).then((_) => _loadAllSupplierData());
  }

  void _showCreatePurchaseDialog() {
    if (_supplier == null) return;
    showDialog(
      context: context,
      builder: (ctx) => const PurchaseFormDialog(),
    ).then((_) => _loadAllSupplierData());
  }

  void _showPurchaseSelectionForReturnDialog() {
    final supplierPurchases = Provider.of<PurchaseProvider>(context, listen: false)
        .purchases
        .where((p) => p.supplierId == widget.supplierId && (p.isReceived || p.isPartiallyReceived) && !p.isCancelled)
        .toList();

    if (supplierPurchases.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('No received purchase orders eligible for return for this supplier.'),
          backgroundColor: AppColors.warning,
        ),
      );
      return;
    }

    PurchaseModel selectedPur = supplierPurchases.first;

    showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDlgState) => AlertDialog(
          title: Row(
            children: [
              const Icon(Icons.assignment_return, color: AppColors.danger),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  'Select Purchase Order to Return',
                  style: const TextStyle(fontSize: 18),
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
            ],
          ),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text('Select an eligible received purchase order from this supplier:'),
              const SizedBox(height: 12),
              DropdownButtonFormField<int>(
                value: selectedPur.id,
                isExpanded: true,
                decoration: const InputDecoration(labelText: 'Purchase Order / Bill *'),
                items: supplierPurchases.map((p) {
                  final total = Formatters.currency(p.grandTotal, symbol: Provider.of<SettingsProvider>(context, listen: false).currencySymbol);
                  return DropdownMenuItem<int>(
                    value: p.id,
                    child: Text('PO #${p.purchaseNumber} - Total $total', overflow: TextOverflow.ellipsis),
                  );
                }).toList(),
                onChanged: (val) {
                  if (val != null) {
                    setDlgState(() => selectedPur = supplierPurchases.firstWhere((p) => p.id == val));
                  }
                },
              ),
            ],
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
            ElevatedButton(
              style: ElevatedButton.styleFrom(backgroundColor: AppColors.danger),
              onPressed: () {
                Navigator.pop(ctx);
                showDialog(
                  context: context,
                  builder: (_) => PurchaseReturnDialog(purchase: selectedPur),
                ).then((_) => _loadAllSupplierData());
              },
              child: const Text('Proceed to Return Items'),
            ),
          ],
        ),
      ),
    );
  }

  void _editSupplier() {
    if (_supplier == null) return;
    showDialog(
      context: context,
      builder: (ctx) => SupplierFormDialog(supplier: _supplier),
    ).then((_) => _loadAllSupplierData());
  }

  @override
  Widget build(BuildContext context) {
    final symbol = Provider.of<SettingsProvider>(context).currencySymbol;
    final allPurchases = Provider.of<PurchaseProvider>(context).purchases;
    final supplierPurchases = allPurchases.where((p) => p.supplierId == widget.supplierId).toList();
    final isMobile = MediaQuery.of(context).size.width < 800;

    return AppLayout(
      currentRoute: AppRoutes.suppliers,
      title: _supplier != null ? _supplier!.name : 'Supplier Profile',
      actions: [
        IconButton(
          icon: const Icon(Icons.refresh, color: AppColors.primary),
          tooltip: 'Refresh Supplier Data',
          onPressed: _loadAllSupplierData,
        ),
      ],
      body: _isLoading
          ? const Center(child: CircularProgressIndicator())
          : _supplier == null
              ? const Center(child: Text('Supplier record not found.'))
              : Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    // Top Profile Banner Card
                    Card(
                      child: Padding(
                        padding: const EdgeInsets.all(16.0),
                        child: isMobile
                            ? Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Row(
                                    children: [
                                      CircleAvatar(
                                        radius: 24,
                                        backgroundColor: AppColors.primary.withValues(alpha: 0.15),
                                        child: Text(
                                          _supplier!.name.isNotEmpty ? _supplier!.name[0].toUpperCase() : 'S',
                                          style: const TextStyle(fontSize: 20, fontWeight: FontWeight.bold, color: AppColors.primary),
                                        ),
                                      ),
                                      const SizedBox(width: 12),
                                      Expanded(
                                        child: Column(
                                          crossAxisAlignment: CrossAxisAlignment.start,
                                          children: [
                                            Row(
                                              children: [
                                                Expanded(child: Text(_supplier!.name, style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold), overflow: TextOverflow.ellipsis)),
                                                const SizedBox(width: 8),
                                                Chip(
                                                  label: Text(_supplier!.status.toUpperCase(), style: const TextStyle(color: Colors.white, fontSize: 10, fontWeight: FontWeight.bold)),
                                                  backgroundColor: _supplier!.isActive ? AppColors.success : AppColors.danger,
                                                  visualDensity: VisualDensity.compact,
                                                ),
                                              ],
                                            ),
                                            Text(
                                              [if (_supplier!.companyName != null) _supplier!.companyName!, if (_supplier!.supplierCode != null) 'Code: ${_supplier!.supplierCode!}'].join(' • '),
                                              style: const TextStyle(fontSize: 12, color: Colors.grey),
                                            ),
                                          ],
                                        ),
                                      ),
                                    ],
                                  ),
                                  const SizedBox(height: 12),
                                  Wrap(
                                    spacing: 8,
                                    runSpacing: 8,
                                    children: [
                                      ElevatedButton.icon(
                                        style: ElevatedButton.styleFrom(backgroundColor: AppColors.primary, visualDensity: VisualDensity.compact),
                                        icon: const Icon(Icons.payment, size: 14),
                                        label: const Text('Record Payment', style: TextStyle(fontSize: 12)),
                                        onPressed: _showRecordPaymentDialog,
                                      ),
                                      ElevatedButton.icon(
                                        style: ElevatedButton.styleFrom(backgroundColor: AppColors.success, visualDensity: VisualDensity.compact),
                                        icon: const Icon(Icons.add_shopping_cart, size: 14),
                                        label: const Text('New Purchase PO', style: TextStyle(fontSize: 12)),
                                        onPressed: _showCreatePurchaseDialog,
                                      ),
                                      ElevatedButton.icon(
                                        style: ElevatedButton.styleFrom(backgroundColor: AppColors.danger, visualDensity: VisualDensity.compact),
                                        icon: const Icon(Icons.assignment_return, size: 14),
                                        label: const Text('Purchase Return', style: TextStyle(fontSize: 12)),
                                        onPressed: _showPurchaseSelectionForReturnDialog,
                                      ),
                                      OutlinedButton.icon(
                                        style: OutlinedButton.styleFrom(visualDensity: VisualDensity.compact),
                                        icon: const Icon(Icons.edit, size: 14),
                                        label: const Text('Edit Supplier', style: TextStyle(fontSize: 12)),
                                        onPressed: _editSupplier,
                                      ),
                                    ],
                                  ),
                                ],
                              )
                            : Row(
                                children: [
                                  CircleAvatar(
                                    radius: 28,
                                    backgroundColor: AppColors.primary.withValues(alpha: 0.15),
                                    child: Text(
                                      _supplier!.name.isNotEmpty ? _supplier!.name[0].toUpperCase() : 'S',
                                      style: const TextStyle(fontSize: 24, fontWeight: FontWeight.bold, color: AppColors.primary),
                                    ),
                                  ),
                                  const SizedBox(width: 16),
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment: CrossAxisAlignment.start,
                                      children: [
                                        Row(
                                          children: [
                                            Text(_supplier!.name, style: const TextStyle(fontSize: 20, fontWeight: FontWeight.bold)),
                                            const SizedBox(width: 8),
                                            Chip(
                                              label: Text(_supplier!.status.toUpperCase(), style: const TextStyle(color: Colors.white, fontSize: 10, fontWeight: FontWeight.bold)),
                                              backgroundColor: _supplier!.isActive ? AppColors.success : AppColors.danger,
                                              visualDensity: VisualDensity.compact,
                                            ),
                                          ],
                                        ),
                                        Text(
                                          [if (_supplier!.companyName != null) _supplier!.companyName!, if (_supplier!.supplierCode != null) 'Code: ${_supplier!.supplierCode!}'].join(' • '),
                                          style: const TextStyle(fontSize: 12, color: Colors.grey),
                                        ),
                                      ],
                                    ),
                                  ),
                                  Wrap(
                                    spacing: 8,
                                    children: [
                                      ElevatedButton.icon(
                                        style: ElevatedButton.styleFrom(backgroundColor: AppColors.primary),
                                        icon: const Icon(Icons.payment, size: 16),
                                        label: const Text('Record Payment'),
                                        onPressed: _showRecordPaymentDialog,
                                      ),
                                      ElevatedButton.icon(
                                        style: ElevatedButton.styleFrom(backgroundColor: AppColors.success),
                                        icon: const Icon(Icons.add_shopping_cart, size: 16),
                                        label: const Text('New Purchase PO'),
                                        onPressed: _showCreatePurchaseDialog,
                                      ),
                                      ElevatedButton.icon(
                                        style: ElevatedButton.styleFrom(backgroundColor: AppColors.danger),
                                        icon: const Icon(Icons.assignment_return, size: 16),
                                        label: const Text('Purchase Return'),
                                        onPressed: _showPurchaseSelectionForReturnDialog,
                                      ),
                                      OutlinedButton.icon(
                                        icon: const Icon(Icons.edit, size: 16),
                                        label: const Text('Edit Supplier'),
                                        onPressed: _editSupplier,
                                      ),
                                    ],
                                  ),
                                ],
                              ),
                      ),
                    ),
                    const SizedBox(height: 12),

                    // Navigation Tabs Header Bar
                    TabBar(
                      controller: _tabController,
                      labelColor: AppColors.primary,
                      unselectedLabelColor: Colors.grey,
                      indicatorColor: AppColors.primary,
                      isScrollable: isMobile,
                      tabs: [
                        const Tab(icon: Icon(Icons.dashboard_outlined, size: 18), text: 'Overview'),
                        Tab(icon: const Icon(Icons.shopping_bag_outlined, size: 18), text: 'Purchases (${supplierPurchases.length})'),
                        Tab(icon: const Icon(Icons.payment_outlined, size: 18), text: 'Payments (${_payments.length})'),
                        Tab(icon: const Icon(Icons.assignment_return_outlined, size: 18), text: 'Returns (${_returns.length})'),
                        Tab(icon: const Icon(Icons.receipt_long_outlined, size: 18), text: 'Ledger (${_ledgerEntries.length})'),
                        Tab(icon: const Icon(Icons.inventory_2_outlined, size: 18), text: 'Products (${_productLinks.length})'),
                      ],
                    ),
                    const SizedBox(height: 12),

                    // Tab Views Body
                    Expanded(
                      child: TabBarView(
                        controller: _tabController,
                        children: [
                          _buildOverviewTab(symbol, supplierPurchases),
                          _buildPurchasesTab(symbol, supplierPurchases),
                          _buildPaymentsTab(symbol),
                          _buildReturnsTab(symbol),
                          _buildLedgerTab(symbol),
                          _buildProductsTab(symbol),
                        ],
                      ),
                    ),
                  ],
                ),
    );
  }

  Widget _buildOverviewTab(String symbol, List<PurchaseModel> purchases) {
    return SingleChildScrollView(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // KPI Metric Cards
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
                _kpiCard('Total Purchases', Formatters.currency(_supplier!.totalPurchases, symbol: symbol), Icons.shopping_bag, AppColors.primary),
                _kpiCard('Total Paid', Formatters.currency(_supplier!.totalPaid, symbol: symbol), Icons.verified, AppColors.success),
                _kpiCard('Outstanding Balance', Formatters.currency(_supplier!.outstandingBalance, symbol: symbol), Icons.account_balance_wallet, AppColors.danger),
                _kpiCard('Total Returns', Formatters.currency(_supplier!.totalReturns, symbol: symbol), Icons.assignment_return, AppColors.warning),
              ],
            );
          }),
          const SizedBox(height: 16),

          // Supplier Information Panels
          LayoutBuilder(builder: (ctx, constraints) {
            final isMobile = constraints.maxWidth < 700;
            final contactCard = Card(
              child: Padding(
                padding: const EdgeInsets.all(12.0),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text('Contact & Location Details', style: TextStyle(fontSize: 15, fontWeight: FontWeight.bold)),
                    const SizedBox(height: 10),
                    _infoTile(Icons.person, 'Contact Person', _supplier!.contactPerson ?? 'N/A'),
                    _infoTile(Icons.phone, 'Mobile / Phone', _supplier!.effectivePhone),
                    _infoTile(Icons.chat, 'WhatsApp', _supplier!.whatsappNumber ?? 'N/A'),
                    _infoTile(Icons.email, 'Email Address', _supplier!.email ?? 'N/A'),
                    _infoTile(Icons.location_on, 'Address', [_supplier!.address, _supplier!.city, _supplier!.state, _supplier!.pinCode].where((e) => e != null && e.isNotEmpty).join(', ')),
                  ],
                ),
              ),
            );

            final commercialCard = Card(
              child: Padding(
                padding: const EdgeInsets.all(12.0),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text('Commercial & Tax Information', style: TextStyle(fontSize: 15, fontWeight: FontWeight.bold)),
                    const SizedBox(height: 10),
                    _infoTile(Icons.receipt_long, 'GSTIN (Tax ID)', _supplier!.gstin ?? 'Unregistered'),
                    _infoTile(Icons.credit_card, 'PAN Number', _supplier!.panNumber ?? 'N/A'),
                    _infoTile(Icons.schedule, 'Payment Terms', _supplier!.paymentTerms ?? 'Net 30'),
                    _infoTile(Icons.history, 'Last Purchase Date', _supplier!.lastPurchaseDate?.split("T").first ?? 'No purchases yet'),
                    if (_supplier!.notes != null && _supplier!.notes!.isNotEmpty) ...[
                      const SizedBox(height: 8),
                      Text('Notes / Bank Details:\n${_supplier!.notes!}', style: const TextStyle(fontSize: 12, color: Colors.grey)),
                    ],
                  ],
                ),
              ),
            );

            if (isMobile) {
              return Column(
                children: [
                  contactCard,
                  const SizedBox(height: 16),
                  commercialCard,
                ],
              );
            }

            return Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(child: contactCard),
                const SizedBox(width: 16),
                Expanded(child: commercialCard),
              ],
            );
          }),
        ],
      ),
    );
  }

  Widget _buildPurchasesTab(String symbol, List<PurchaseModel> purchases) {
    if (purchases.isEmpty) {
      return const Center(child: Text('No purchase records for this supplier yet.'));
    }

    return LayoutBuilder(builder: (ctx, constraints) {
      final isMobile = constraints.maxWidth < 750;

      if (isMobile) {
        return ListView.separated(
          itemCount: purchases.length,
          separatorBuilder: (_, __) => const SizedBox(height: 10),
          itemBuilder: (ctx, idx) {
            final p = purchases[idx];
            return Card(
              child: Padding(
                padding: const EdgeInsets.all(12.0),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Text('PO #${p.purchaseNumber}', style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 14)),
                        const SizedBox(width: 8),
                        Chip(
                          label: Text(p.purchaseStatus, style: const TextStyle(color: Colors.white, fontSize: 9, fontWeight: FontWeight.bold)),
                          backgroundColor: p.isReceived ? AppColors.success : (p.isCancelled ? AppColors.danger : AppColors.warning),
                          visualDensity: VisualDensity.compact,
                        ),
                        const Spacer(),
                        Text(p.purchaseDate.split("T").first, style: const TextStyle(fontSize: 11, color: Colors.grey)),
                      ],
                    ),
                    const SizedBox(height: 4),
                    Text('Inv Ref: ${p.supplierInvoiceNumber ?? p.invoiceNumber}', style: const TextStyle(fontSize: 12, color: Colors.grey)),
                    const SizedBox(height: 8),
                    const Divider(height: 1),
                    const SizedBox(height: 8),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text('Grand Total: ${Formatters.currency(p.grandTotal, symbol: symbol)}', style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 13)),
                            Text('Due: ${Formatters.currency(p.dueAmount, symbol: symbol)}', style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 12, color: AppColors.danger)),
                          ],
                        ),
                        Wrap(
                          spacing: 6,
                          children: [
                            if ((p.isReceived || p.isPartiallyReceived) && !p.isCancelled)
                              OutlinedButton.icon(
                                style: OutlinedButton.styleFrom(
                                  foregroundColor: AppColors.danger,
                                  visualDensity: VisualDensity.compact,
                                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                                ),
                                icon: const Icon(Icons.assignment_return, size: 14),
                                label: const Text('Return', style: TextStyle(fontSize: 11)),
                                onPressed: () {
                                  showDialog(
                                    context: context,
                                    builder: (_) => PurchaseReturnDialog(purchase: p),
                                  ).then((_) => _loadAllSupplierData());
                                },
                              ),
                            ElevatedButton.icon(
                              style: ElevatedButton.styleFrom(
                                backgroundColor: AppColors.primary,
                                visualDensity: VisualDensity.compact,
                                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                              ),
                              icon: const Icon(Icons.visibility, size: 14),
                              label: const Text('Details', style: TextStyle(fontSize: 11)),
                              onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => PurchaseDetailsScreen(purchaseId: p.id!))),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            );
          },
        );
      }

      return SingleChildScrollView(
        child: SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: Card(
            child: DataTable(
              columns: const [
                DataColumn(label: Text('PO Number')),
                DataColumn(label: Text('Inv Ref #')),
                DataColumn(label: Text('Date')),
                DataColumn(label: Text('Status')),
                DataColumn(label: Text('Grand Total')),
                DataColumn(label: Text('Paid Amount')),
                DataColumn(label: Text('Due Amount')),
                DataColumn(label: Text('Action')),
              ],
              rows: purchases.map((p) {
                return DataRow(cells: [
                  DataCell(Text(p.purchaseNumber, style: const TextStyle(fontWeight: FontWeight.bold))),
                  DataCell(Text(p.supplierInvoiceNumber ?? p.invoiceNumber)),
                  DataCell(Text(p.purchaseDate.split("T").first)),
                  DataCell(Chip(
                    label: Text(p.purchaseStatus, style: const TextStyle(color: Colors.white, fontSize: 10)),
                    backgroundColor: p.isReceived ? AppColors.success : (p.isCancelled ? AppColors.danger : AppColors.warning),
                    visualDensity: VisualDensity.compact,
                  )),
                  DataCell(Text(Formatters.currency(p.grandTotal, symbol: symbol), style: const TextStyle(fontWeight: FontWeight.bold))),
                  DataCell(Text(Formatters.currency(p.paidAmount, symbol: symbol))),
                  DataCell(Text(Formatters.currency(p.dueAmount, symbol: symbol), style: const TextStyle(color: AppColors.danger, fontWeight: FontWeight.bold))),
                  DataCell(IconButton(
                    icon: const Icon(Icons.arrow_forward, color: AppColors.primary),
                    onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => PurchaseDetailsScreen(purchaseId: p.id!))),
                  )),
                ]);
              }).toList(),
            ),
          ),
        ),
      );
    });
  }

  Widget _buildPaymentsTab(String symbol) {
    if (_payments.isEmpty) {
      return const Center(child: Text('No payment transactions recorded for this supplier yet.'));
    }

    return LayoutBuilder(builder: (ctx, constraints) {
      final isMobile = constraints.maxWidth < 750;

      if (isMobile) {
        return ListView.separated(
          itemCount: _payments.length,
          separatorBuilder: (_, __) => const SizedBox(height: 10),
          itemBuilder: (ctx, idx) {
            final pmt = _payments[idx];
            return Card(
              child: Padding(
                padding: const EdgeInsets.all(12.0),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            pmt.paymentNumber,
                            style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 14),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                        const SizedBox(width: 8),
                        Text(Formatters.currency(pmt.amount, symbol: symbol), style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 15, color: AppColors.success)),
                      ],
                    ),
                    const SizedBox(height: 4),
                    Text('Method: ${pmt.paymentMethod} | Date: ${pmt.paymentDate.split("T").first}', style: const TextStyle(fontSize: 12, color: Colors.grey)),
                    if (pmt.purchaseNumber != null) ...[
                      const SizedBox(height: 4),
                      Text('Linked PO: #${pmt.purchaseNumber}', style: const TextStyle(fontSize: 11, color: AppColors.primary, fontWeight: FontWeight.bold)),
                    ],
                    if (pmt.transactionReference != null && pmt.transactionReference!.isNotEmpty) ...[
                      const SizedBox(height: 4),
                      Text('Ref: ${pmt.transactionReference}', style: const TextStyle(fontSize: 11, color: Colors.grey)),
                    ],
                  ],
                ),
              ),
            );
          },
        );
      }

      return SingleChildScrollView(
        child: SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: Card(
            child: DataTable(
              columns: const [
                DataColumn(label: Text('Payment #')),
                DataColumn(label: Text('Date')),
                DataColumn(label: Text('PO Ref')),
                DataColumn(label: Text('Payment Method')),
                DataColumn(label: Text('Amount')),
                DataColumn(label: Text('Reference / UTR')),
              ],
              rows: _payments.map((pmt) {
                return DataRow(cells: [
                  DataCell(Text(pmt.paymentNumber, style: const TextStyle(fontWeight: FontWeight.bold))),
                  DataCell(Text(pmt.paymentDate.split("T").first)),
                  DataCell(Text(pmt.purchaseNumber ?? 'General Account')),
                  DataCell(Text(pmt.paymentMethod)),
                  DataCell(Text(Formatters.currency(pmt.amount, symbol: symbol), style: const TextStyle(fontWeight: FontWeight.bold, color: AppColors.success))),
                  DataCell(Text(pmt.transactionReference ?? '-')),
                ]);
              }).toList(),
            ),
          ),
        ),
      );
    });
  }

  Widget _buildReturnsTab(String symbol) {
    return Column(
      children: [
        // Action Button Header
        Padding(
          padding: const EdgeInsets.only(bottom: 10.0),
          child: Row(
            children: [
              Expanded(
                child: Text(
                  'Purchase Returns (${_returns.length})',
                  style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 15),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              const SizedBox(width: 8),
              ElevatedButton.icon(
                style: ElevatedButton.styleFrom(backgroundColor: AppColors.danger, visualDensity: VisualDensity.compact),
                icon: const Icon(Icons.assignment_return, size: 16),
                label: const Text('Process New Purchase Return'),
                onPressed: _showPurchaseSelectionForReturnDialog,
              ),
            ],
          ),
        ),

        Expanded(
          child: _returns.isEmpty
              ? const Center(child: Text('No purchase returns recorded for this supplier.'))
              : LayoutBuilder(builder: (ctx, constraints) {
                  final isMobile = constraints.maxWidth < 750;

                  if (isMobile) {
                    return ListView.separated(
                      itemCount: _returns.length,
                      separatorBuilder: (_, __) => const SizedBox(height: 10),
                      itemBuilder: (ctx, idx) {
                        final ret = _returns[idx];
                        return Card(
                          child: Padding(
                            padding: const EdgeInsets.all(12.0),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Row(
                                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                  children: [
                                    Expanded(
                                      child: Text(
                                        ret.returnNumber,
                                        style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 14),
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                      ),
                                    ),
                                    const SizedBox(width: 8),
                                    Text(Formatters.currency(ret.refundAmount, symbol: symbol), style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 15, color: AppColors.danger)),
                                  ],
                                ),
                                const SizedBox(height: 4),
                                Text('Date: ${ret.returnDate.split("T").first} | Credit Note: ${ret.creditNoteNumber ?? "N/A"}', style: const TextStyle(fontSize: 12, color: Colors.grey)),
                                if (ret.purchaseNumber != null) ...[
                                  const SizedBox(height: 4),
                                  Text('PO Ref: #${ret.purchaseNumber}', style: const TextStyle(fontSize: 11, color: AppColors.primary, fontWeight: FontWeight.bold)),
                                ],
                                const SizedBox(height: 6),
                                Text('${ret.items.length} Product Item(s) Returned', style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w600)),
                              ],
                            ),
                          ),
                        );
                      },
                    );
                  }

                  return SingleChildScrollView(
                    child: SingleChildScrollView(
                      scrollDirection: Axis.horizontal,
                      child: Card(
                        child: DataTable(
                          columns: const [
                            DataColumn(label: Text('Return #')),
                            DataColumn(label: Text('Return Date')),
                            DataColumn(label: Text('PO Ref')),
                            DataColumn(label: Text('Credit Note #')),
                            DataColumn(label: Text('Refund Amount')),
                            DataColumn(label: Text('Items Returned')),
                          ],
                          rows: _returns.map((ret) {
                            return DataRow(cells: [
                              DataCell(Text(ret.returnNumber, style: const TextStyle(fontWeight: FontWeight.bold))),
                              DataCell(Text(ret.returnDate.split("T").first)),
                              DataCell(Text(ret.purchaseNumber ?? '-')),
                              DataCell(Text(ret.creditNoteNumber ?? '-')),
                              DataCell(Text(Formatters.currency(ret.refundAmount, symbol: symbol), style: const TextStyle(fontWeight: FontWeight.bold, color: AppColors.danger))),
                              DataCell(Text('${ret.items.length} Product(s)')),
                            ]);
                          }).toList(),
                        ),
                      ),
                    ),
                  );
                }),
        ),
      ],
    );
  }

  Widget _buildLedgerTab(String symbol) {
    if (_ledgerEntries.isEmpty) {
      return const Center(child: Text('No ledger entries recorded.'));
    }

    return LayoutBuilder(builder: (ctx, constraints) {
      final isMobile = constraints.maxWidth < 750;

      if (isMobile) {
        return ListView.separated(
          itemCount: _ledgerEntries.length,
          separatorBuilder: (_, __) => const SizedBox(height: 10),
          itemBuilder: (ctx, idx) {
            final l = _ledgerEntries[idx];
            final isCredit = l.amount > 0;

            return Card(
              child: Padding(
                padding: const EdgeInsets.all(12.0),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            l.transactionType,
                            style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 13),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                        const SizedBox(width: 8),
                        Text(
                          '${isCredit ? "+" : ""}${Formatters.currency(l.amount, symbol: symbol)}',
                          style: TextStyle(fontWeight: FontWeight.bold, fontSize: 14, color: isCredit ? AppColors.danger : AppColors.success),
                        ),
                      ],
                    ),
                    const SizedBox(height: 4),
                    Text(l.description ?? '-', style: const TextStyle(fontSize: 11, color: Colors.grey)),
                    const SizedBox(height: 6),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Text('Date: ${l.transactionDate.split("T").first}', style: const TextStyle(fontSize: 10, color: Colors.grey)),
                        Text('Balance After: ${Formatters.currency(l.balanceAfter, symbol: symbol)}', style: const TextStyle(fontSize: 11, fontWeight: FontWeight.bold)),
                      ],
                    ),
                  ],
                ),
              ),
            );
          },
        );
      }

      return SingleChildScrollView(
        child: SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: Card(
            child: DataTable(
              columns: const [
                DataColumn(label: Text('# ID')),
                DataColumn(label: Text('Date')),
                DataColumn(label: Text('Transaction Type')),
                DataColumn(label: Text('Description')),
                DataColumn(label: Text('Amount')),
                DataColumn(label: Text('Balance After')),
              ],
              rows: _ledgerEntries.map((l) {
                final isCredit = l.amount > 0;
                return DataRow(cells: [
                  DataCell(Text('${l.id}')),
                  DataCell(Text(l.transactionDate.split("T").first)),
                  DataCell(Text(l.transactionType, style: const TextStyle(fontWeight: FontWeight.bold))),
                  DataCell(Text(l.description ?? '-')),
                  DataCell(Text(
                    '${isCredit ? "+" : ""}${Formatters.currency(l.amount, symbol: symbol)}',
                    style: TextStyle(fontWeight: FontWeight.bold, color: isCredit ? AppColors.danger : AppColors.success),
                  )),
                  DataCell(Text(Formatters.currency(l.balanceAfter, symbol: symbol), style: const TextStyle(fontWeight: FontWeight.bold))),
                ]);
              }).toList(),
            ),
          ),
        ),
      );
    });
  }

  Widget _buildProductsTab(String symbol) {
    if (_productLinks.isEmpty) {
      return const Center(child: Text('No products currently linked to this supplier.'));
    }

    return LayoutBuilder(builder: (ctx, constraints) {
      final isMobile = constraints.maxWidth < 750;

      if (isMobile) {
        return ListView.separated(
          itemCount: _productLinks.length,
          separatorBuilder: (_, __) => const SizedBox(height: 10),
          itemBuilder: (ctx, idx) {
            final p = _productLinks[idx];
            return Card(
              child: Padding(
                padding: const EdgeInsets.all(12.0),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            p.productName ?? 'Product',
                            style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 14),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                        const SizedBox(width: 8),
                        Text(Formatters.currency(p.lastPurchasePrice, symbol: symbol), style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 14, color: AppColors.primary)),
                      ],
                    ),
                    const SizedBox(height: 4),
                    Text('SKU: ${p.productSku ?? "-"} | Supp Code: ${p.supplierProductCode ?? "N/A"}', style: const TextStyle(fontSize: 11, color: Colors.grey)),
                    const SizedBox(height: 6),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Text('Min Order Qty: ${p.minOrderQuantity}', style: const TextStyle(fontSize: 11, color: Colors.grey)),
                        Text('Last Pur: ${p.lastPurchaseDate?.split("T").first ?? "N/A"}', style: const TextStyle(fontSize: 11, color: Colors.grey)),
                      ],
                    ),
                  ],
                ),
              ),
            );
          },
        );
      }

      return SingleChildScrollView(
        child: SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: Card(
            child: DataTable(
              columns: const [
                DataColumn(label: Text('Product Name')),
                DataColumn(label: Text('SKU')),
                DataColumn(label: Text('Supplier Code')),
                DataColumn(label: Text('Last Purchase Cost')),
                DataColumn(label: Text('Previous Cost')),
                DataColumn(label: Text('Min Order Qty')),
                DataColumn(label: Text('Last Purchased')),
              ],
              rows: _productLinks.map((p) {
                return DataRow(cells: [
                  DataCell(Text(p.productName ?? 'Product', style: const TextStyle(fontWeight: FontWeight.bold))),
                  DataCell(Text(p.productSku ?? '-')),
                  DataCell(Text(p.supplierProductCode ?? '-')),
                  DataCell(Text(Formatters.currency(p.lastPurchasePrice, symbol: symbol), style: const TextStyle(fontWeight: FontWeight.bold, color: AppColors.primary))),
                  DataCell(Text(Formatters.currency(p.previousPurchasePrice, symbol: symbol))),
                  DataCell(Text('${p.minOrderQuantity}')),
                  DataCell(Text(p.lastPurchaseDate?.split("T").first ?? 'N/A')),
                ]);
              }).toList(),
            ),
          ),
        ),
      );
    });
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

  Widget _infoTile(IconData icon, String label, String value) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4.0),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, size: 16, color: Colors.grey),
          const SizedBox(width: 8),
          SizedBox(width: 120, child: Text(label, style: const TextStyle(fontSize: 12, color: Colors.grey))),
          Expanded(child: Text(value, style: const TextStyle(fontSize: 12, fontWeight: FontWeight.bold))),
        ],
      ),
    );
  }
}
