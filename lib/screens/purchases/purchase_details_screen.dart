import 'dart:io';
import 'package:flutter/material.dart';
import 'package:pdf/pdf.dart';
import 'package:printing/printing.dart';
import 'package:provider/provider.dart';
import '../../core/constants/app_colors.dart';
import '../../core/utils/formatters.dart';
import '../../models/purchase_model.dart';
import '../../models/supplier_model.dart';
import '../../providers/auth_provider.dart';
import '../../providers/inventory_provider.dart';
import '../../providers/product_provider.dart';
import '../../providers/purchase_provider.dart';
import '../../providers/settings_provider.dart';
import '../../providers/supplier_provider.dart';
import '../../services/purchase_pdf_service.dart';
import '../suppliers/supplier_details_screen.dart';
import '../suppliers/supplier_payment_dialog.dart';
import 'purchase_return_dialog.dart';

class PurchaseDetailsScreen extends StatefulWidget {
  final int purchaseId;

  const PurchaseDetailsScreen({super.key, required this.purchaseId});

  @override
  State<PurchaseDetailsScreen> createState() => _PurchaseDetailsScreenState();
}

class _PurchaseDetailsScreenState extends State<PurchaseDetailsScreen> {
  PurchaseModel? _purchase;
  SupplierModel? _supplier;
  bool _isLoading = true;
  bool _isPrinting = false;

  @override
  void initState() {
    super.initState();
    _loadPurchase();
  }

  Future<void> _loadPurchase() async {
    setState(() => _isLoading = true);
    final purchaseProvider = Provider.of<PurchaseProvider>(context, listen: false);
    final supplierProvider = Provider.of<SupplierProvider>(context, listen: false);

    final pur = await purchaseProvider.getPurchaseById(widget.purchaseId);
    SupplierModel? supp;
    if (pur != null) {
      supp = await supplierProvider.getSupplierById(pur.supplierId);
    }

    if (mounted) {
      setState(() {
        _purchase = pur;
        _supplier = supp;
        _isLoading = false;
      });
    }
  }

  Widget _productAvatar(String? path, double radius) {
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
      radius: radius,
      backgroundColor: AppColors.primary.withValues(alpha: 0.1),
      backgroundImage: img,
      onBackgroundImageError: isNet ? (_, __) {} : null,
      child: img == null ? Icon(Icons.inventory_2, size: radius, color: AppColors.primary) : null,
    );
  }

  Future<void> _printInvoice(String format) async {
    if (_purchase == null) return;
    final settings = Provider.of<SettingsProvider>(context, listen: false);
    setState(() => _isPrinting = true);
    try {
      final pdfBytes = await PurchasePdfService.generatePurchasePdf(
        purchase: _purchase!,
        supplier: _supplier,
        currencySymbol: settings.currencySymbol,
        businessName: settings.businessName,
        businessAddress: settings.businessAddress,
        businessPhone: settings.businessPhone,
        businessEmail: settings.businessEmail,
        businessGst: settings.businessGst,
        paperFormat: format,
      );

      PdfPageFormat pageFormat = PdfPageFormat.a4;
      if (format == 'thermal_80') {
        pageFormat = PdfPageFormat(80 * PdfPageFormat.mm, double.infinity);
      } else if (format == 'thermal_58') {
        pageFormat = PdfPageFormat(58 * PdfPageFormat.mm, double.infinity);
      }

      await Printing.layoutPdf(
        onLayout: (_) => pdfBytes,
        format: pageFormat,
        name: 'Purchase_Bill_${_purchase!.purchaseNumber}.pdf',
      );
    } finally {
      if (mounted) setState(() => _isPrinting = false);
    }
  }

  void _showBillPdfPreview({String initialFormat = 'a4'}) {
    if (_purchase == null) return;
    final settings = Provider.of<SettingsProvider>(context, listen: false);
    String selectedFormat = initialFormat;

    showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDlgState) {
          final size = MediaQuery.of(ctx).size;
          return Dialog(
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
            insetPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 20),
            clipBehavior: Clip.antiAlias,
            child: SizedBox(
              width: size.width > 820 ? 780 : size.width * 0.94,
              height: size.height * 0.86,
              child: Column(
                children: [
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
                    color: AppColors.primary,
                    child: Row(
                      children: [
                        const Icon(Icons.receipt_long, color: Colors.white, size: 20),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            'Purchase Bill #${_purchase!.purchaseNumber}',
                            style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 15),
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                        DropdownButton<String>(
                          value: selectedFormat,
                          dropdownColor: AppColors.primary,
                          underline: const SizedBox.shrink(),
                          iconEnabledColor: Colors.white,
                          style: const TextStyle(color: Colors.white, fontSize: 12.5, fontWeight: FontWeight.w600),
                          items: const [
                            DropdownMenuItem(value: 'a4', child: Text('A4 Bill')),
                            DropdownMenuItem(value: 'thermal_80', child: Text('80mm Thermal')),
                            DropdownMenuItem(value: 'thermal_58', child: Text('58mm Thermal')),
                          ],
                          onChanged: (val) {
                            if (val != null) setDlgState(() => selectedFormat = val);
                          },
                        ),
                        IconButton(
                          icon: const Icon(Icons.close, color: Colors.white),
                          onPressed: () => Navigator.pop(ctx),
                        ),
                      ],
                    ),
                  ),
                  Expanded(
                    child: PdfPreview(
                      key: ValueKey(selectedFormat),
                      build: (_) => PurchasePdfService.generatePurchasePdf(
                        purchase: _purchase!,
                        supplier: _supplier,
                        currencySymbol: settings.currencySymbol,
                        businessName: settings.businessName,
                        businessAddress: settings.businessAddress,
                        businessPhone: settings.businessPhone,
                        businessEmail: settings.businessEmail,
                        businessGst: settings.businessGst,
                        paperFormat: selectedFormat,
                      ),
                      pdfFileName: 'Purchase_Bill_${_purchase!.purchaseNumber}.pdf',
                      allowPrinting: true,
                      allowSharing: true,
                      canChangeOrientation: false,
                      canChangePageFormat: false,
                    ),
                  ),
                ],
              ),
            ),
          );
        },
      ),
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

  void _showReceiveDialog() {
    if (_purchase == null) return;
    final Map<int, TextEditingController> qtyControllers = {};

    for (var item in _purchase!.items) {
      qtyControllers[item.id!] = TextEditingController(text: item.quantityOrdered.toString());
    }

    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        title: const Text('Receive Purchase Items into Inventory'),
        content: SizedBox(
          width: 500,
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: _purchase!.items.map((item) {
                final c = qtyControllers[item.id!];
                return Padding(
                  padding: const EdgeInsets.symmetric(vertical: 6.0),
                  child: Row(
                    children: [
                      Expanded(
                        flex: 3,
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(item.productName ?? 'Product', style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 13)),
                            Text(
                              'Ordered: ${Formatters.number(item.quantityOrdered)} | Previously Recv: ${Formatters.number(item.quantityReceived)}',
                              style: const TextStyle(fontSize: 11, color: Colors.grey),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        flex: 2,
                        child: TextFormField(
                          controller: c,
                          keyboardType: const TextInputType.numberWithOptions(decimal: true),
                          decoration: const InputDecoration(labelText: 'Total Recv Qty', isDense: true),
                        ),
                      ),
                    ],
                  ),
                );
              }).toList(),
            ),
          ),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
          ElevatedButton(
            style: ElevatedButton.styleFrom(backgroundColor: AppColors.success, foregroundColor: Colors.white),
            onPressed: () async {
              final Map<int, double> receivedMap = {};
              for (var entry in qtyControllers.entries) {
                receivedMap[entry.key] = double.tryParse(entry.value.text.trim()) ?? 0.0;
              }

              final userId = Provider.of<AuthProvider>(context, listen: false).currentUser?.id ?? 1;
              final purchaseProvider = Provider.of<PurchaseProvider>(context, listen: false);
              final productProvider = Provider.of<ProductProvider>(context, listen: false);
              final inventoryProvider = Provider.of<InventoryProvider>(context, listen: false);
              Navigator.pop(ctx);

              final success = await purchaseProvider.receivePurchaseItems(
                purchaseId: _purchase!.id!,
                itemReceivedQtyMap: receivedMap,
                userId: userId,
              );

              if (success) {
                await productProvider.loadProducts();
                await inventoryProvider.loadTransactions();
                await inventoryProvider.loadReorderSuggestions();
                await _loadPurchase();
                if (mounted) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(content: Text('Items received & stock updated in inventory!'), backgroundColor: AppColors.success),
                  );
                }
              }
            },
            child: const Text('Confirm Receive'),
          ),
        ],
      ),
    );
  }

  void _showPaymentDialog() {
    if (_purchase == null) return;
    showDialog(
      context: context,
      builder: (ctx) => SupplierPaymentDialog(preselectedPurchase: _purchase),
    ).then((_) => _loadPurchase());
  }

  void _showReturnDialog() {
    if (_purchase == null) return;
    showDialog(
      context: context,
      builder: (ctx) => PurchaseReturnDialog(purchase: _purchase!),
    ).then((_) {
      if (mounted) {
        Provider.of<ProductProvider>(context, listen: false).loadProducts();
        _loadPurchase();
      }
    });
  }

  void _confirmCancelPurchase() {
    if (_purchase == null) return;
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        title: const Text('Cancel Purchase Order'),
        content: Text('Are you sure you want to cancel PO #${_purchase!.purchaseNumber}? If stock was received, it will be automatically reversed from inventory.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('No')),
          ElevatedButton(
            style: ElevatedButton.styleFrom(backgroundColor: AppColors.danger, foregroundColor: Colors.white),
            onPressed: () async {
              Navigator.pop(ctx);
              final userId = Provider.of<AuthProvider>(context, listen: false).currentUser?.id ?? 1;
              final purchaseProvider = Provider.of<PurchaseProvider>(context, listen: false);
              final productProvider = Provider.of<ProductProvider>(context, listen: false);
              final supplierProvider = Provider.of<SupplierProvider>(context, listen: false);
              final inventoryProvider = Provider.of<InventoryProvider>(context, listen: false);

              final success = await purchaseProvider.cancelPurchase(_purchase!.id!, userId);
              if (success) {
                await productProvider.loadProducts();
                await supplierProvider.loadSuppliers();
                await inventoryProvider.loadTransactions();
                await _loadPurchase();
                if (mounted) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(content: Text('Purchase cancelled and stock reversed.'), backgroundColor: AppColors.warning),
                  );
                }
              }
            },
            child: const Text('Yes, Cancel Purchase'),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final symbol = Provider.of<SettingsProvider>(context).currencySymbol;
    final theme = Theme.of(context);

    return Scaffold(
      appBar: AppBar(
        title: Text(_purchase != null ? 'Purchase Bill #${_purchase!.purchaseNumber}' : 'Purchase Details'),
        actions: [
          if (_purchase != null) ...[
            IconButton(
              icon: const Icon(Icons.picture_as_pdf_outlined),
              tooltip: 'View Bill PDF',
              onPressed: () => _showBillPdfPreview(),
            ),
            PopupMenuButton<String>(
              icon: const Icon(Icons.print),
              tooltip: 'Print Purchase Bill',
              onSelected: _printInvoice,
              itemBuilder: (_) => const [
                PopupMenuItem(value: 'a4', child: Text('A4 Purchase Bill PDF')),
                PopupMenuItem(value: 'thermal_80', child: Text('Thermal 80mm Receipt')),
                PopupMenuItem(value: 'thermal_58', child: Text('Thermal 58mm Receipt')),
              ],
            ),
            if (!_purchase!.isCancelled)
              IconButton(
                icon: const Icon(Icons.cancel_outlined, color: AppColors.danger),
                tooltip: 'Cancel Purchase',
                onPressed: _confirmCancelPurchase,
              ),
          ],
        ],
      ),
      body: _isLoading
          ? const Center(child: CircularProgressIndicator())
          : _purchase == null
              ? const Center(child: Text('Purchase record not found.'))
              : SingleChildScrollView(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      // Status & Actions Header Banner Card
                      Card(
                        elevation: 0,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(14),
                          side: BorderSide(color: theme.dividerColor.withValues(alpha: 0.35)),
                        ),
                        child: Padding(
                          padding: const EdgeInsets.all(16.0),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                children: [
                                  Container(
                                    padding: const EdgeInsets.all(12),
                                    decoration: BoxDecoration(
                                      color: AppColors.primary.withValues(alpha: 0.1),
                                      borderRadius: BorderRadius.circular(10),
                                    ),
                                    child: const Icon(Icons.receipt_long, color: AppColors.primary, size: 28),
                                  ),
                                  const SizedBox(width: 14),
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment: CrossAxisAlignment.start,
                                      children: [
                                        Wrap(
                                          spacing: 8,
                                          runSpacing: 4,
                                          crossAxisAlignment: WrapCrossAlignment.center,
                                          children: [
                                            Text('PO #${_purchase!.purchaseNumber}', style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
                                            Chip(
                                              label: Text(_purchase!.purchaseStatus, style: const TextStyle(color: Colors.white, fontSize: 10, fontWeight: FontWeight.bold)),
                                              backgroundColor: _statusColor(_purchase!.purchaseStatus),
                                              visualDensity: VisualDensity.compact,
                                            ),
                                            Chip(
                                              label: Text(_purchase!.paymentStatus, style: const TextStyle(color: Colors.white, fontSize: 10, fontWeight: FontWeight.bold)),
                                              backgroundColor: _statusColor(_purchase!.paymentStatus),
                                              visualDensity: VisualDensity.compact,
                                            ),
                                          ],
                                        ),
                                        const SizedBox(height: 4),
                                        Text(
                                          'Supplier: ${_supplier?.name ?? _purchase!.supplierName ?? "Supplier #${_purchase!.supplierId}"}  •  Date: ${_purchase!.purchaseDate.split("T").first}',
                                          style: const TextStyle(fontSize: 12, color: Colors.grey),
                                        ),
                                        if (_purchase!.supplierInvoiceNumber != null && _purchase!.supplierInvoiceNumber!.isNotEmpty)
                                          Text(
                                            'Supplier Bill Ref: ${_purchase!.supplierInvoiceNumber}',
                                            style: const TextStyle(fontSize: 12, color: AppColors.primary, fontWeight: FontWeight.w600),
                                          ),
                                      ],
                                    ),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 12),
                              const Divider(height: 1),
                              const SizedBox(height: 12),

                              // Quick Action Buttons
                              Wrap(
                                spacing: 8,
                                runSpacing: 8,
                                children: [
                                  ElevatedButton.icon(
                                    style: ElevatedButton.styleFrom(backgroundColor: AppColors.info, foregroundColor: Colors.white),
                                    icon: const Icon(Icons.picture_as_pdf, size: 16),
                                    label: const Text('View Bill PDF'),
                                    onPressed: () => _showBillPdfPreview(),
                                  ),
                                  if (!_purchase!.isReceived && !_purchase!.isCancelled)
                                    ElevatedButton.icon(
                                      style: ElevatedButton.styleFrom(backgroundColor: AppColors.success, foregroundColor: Colors.white),
                                      icon: const Icon(Icons.download, size: 16),
                                      label: const Text('Receive Items'),
                                      onPressed: _showReceiveDialog,
                                    ),
                                  if (_purchase!.dueAmount > 0 && !_purchase!.isCancelled)
                                    ElevatedButton.icon(
                                      style: ElevatedButton.styleFrom(backgroundColor: AppColors.primary, foregroundColor: Colors.white),
                                      icon: const Icon(Icons.payment, size: 16),
                                      label: const Text('Record Payment'),
                                      onPressed: _showPaymentDialog,
                                    ),
                                  if ((_purchase!.isReceived || _purchase!.isPartiallyReceived) && !_purchase!.isCancelled)
                                    OutlinedButton.icon(
                                      style: OutlinedButton.styleFrom(foregroundColor: AppColors.danger),
                                      icon: const Icon(Icons.assignment_return, size: 16),
                                      label: const Text('Purchase Return'),
                                      onPressed: _showReturnDialog,
                                    ),
                                ],
                              ),
                            ],
                          ),
                        ),
                      ),
                      const SizedBox(height: 16),

                      // Information Grid Responsive
                      LayoutBuilder(builder: (ctx, constraints) {
                        final isMobile = constraints.maxWidth < 780;

                        final itemsCard = Card(
                          elevation: 0,
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(14),
                            side: BorderSide(color: theme.dividerColor.withValues(alpha: 0.35)),
                          ),
                          child: Padding(
                            padding: const EdgeInsets.all(16.0),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Row(
                                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                  children: [
                                    const Text('Purchase Bill Line Items', style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
                                    Container(
                                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 3),
                                      decoration: BoxDecoration(
                                        color: AppColors.primary.withValues(alpha: 0.1),
                                        borderRadius: BorderRadius.circular(12),
                                      ),
                                      child: Text(
                                        '${_purchase!.items.length} item${_purchase!.items.length == 1 ? '' : 's'}',
                                        style: const TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: AppColors.primary),
                                      ),
                                    ),
                                  ],
                                ),
                                const SizedBox(height: 12),
                                if (_purchase!.items.isEmpty)
                                  const Padding(
                                    padding: EdgeInsets.all(24),
                                    child: Center(child: Text('No items in this purchase bill.', style: TextStyle(color: Colors.grey))),
                                  )
                                else if (isMobile)
                                  ListView.separated(
                                    shrinkWrap: true,
                                    physics: const NeverScrollableScrollPhysics(),
                                    itemCount: _purchase!.items.length,
                                    separatorBuilder: (_, __) => const Divider(height: 16),
                                    itemBuilder: (_, idx) {
                                      final item = _purchase!.items[idx];
                                      return Row(
                                        crossAxisAlignment: CrossAxisAlignment.start,
                                        children: [
                                          _productAvatar(item.imagePath, 18),
                                          const SizedBox(width: 10),
                                          Expanded(
                                            child: Column(
                                              crossAxisAlignment: CrossAxisAlignment.start,
                                              children: [
                                                Text(
                                                  '${idx + 1}. ${item.productName ?? 'Product #${item.productId}'}',
                                                  style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 13.5),
                                                ),
                                                if (item.productSku != null && item.productSku!.isNotEmpty)
                                                  Text('SKU: ${item.productSku}', style: const TextStyle(fontSize: 11, color: Colors.grey)),
                                                const SizedBox(height: 4),
                                                Wrap(
                                                  spacing: 10,
                                                  runSpacing: 2,
                                                  children: [
                                                    Text('Ord: ${Formatters.number(item.quantityOrdered)}', style: const TextStyle(fontSize: 11.5)),
                                                    Text(
                                                      'Recv: ${Formatters.number(item.quantityReceived)}',
                                                      style: TextStyle(
                                                        fontSize: 11.5,
                                                        fontWeight: FontWeight.w600,
                                                        color: item.quantityReceived >= item.quantityOrdered ? AppColors.success : AppColors.warning,
                                                      ),
                                                    ),
                                                    Text('Rate: ${Formatters.currency(item.purchasePrice, symbol: symbol)}', style: const TextStyle(fontSize: 11.5)),
                                                    if (item.discount > 0)
                                                      Text('Disc: -${Formatters.currency(item.discount, symbol: symbol)}', style: const TextStyle(fontSize: 11.5, color: AppColors.success)),
                                                    if (item.gstRate > 0)
                                                      Text('GST: ${item.gstRate.toStringAsFixed(0)}% (${Formatters.currency(item.taxAmount, symbol: symbol)})', style: const TextStyle(fontSize: 11.5, color: AppColors.info)),
                                                  ],
                                                ),
                                              ],
                                            ),
                                          ),
                                          const SizedBox(width: 8),
                                          Text(
                                            Formatters.currency(item.totalAmount, symbol: symbol),
                                            style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 14, color: AppColors.primary),
                                          ),
                                        ],
                                      );
                                    },
                                  )
                                else
                                  SingleChildScrollView(
                                    scrollDirection: Axis.horizontal,
                                    child: ConstrainedBox(
                                      constraints: BoxConstraints(minWidth: constraints.maxWidth * 0.6),
                                      child: DataTable(
                                        headingRowColor: WidgetStatePropertyAll(AppColors.primary.withValues(alpha: 0.05)),
                                        columns: const [
                                          DataColumn(label: Text('#')),
                                          DataColumn(label: Text('Product Name')),
                                          DataColumn(label: Text('Ordered')),
                                          DataColumn(label: Text('Received')),
                                          DataColumn(label: Text('Unit Price')),
                                          DataColumn(label: Text('Discount')),
                                          DataColumn(label: Text('GST')),
                                          DataColumn(label: Text('Total')),
                                        ],
                                        rows: List.generate(_purchase!.items.length, (idx) {
                                          final item = _purchase!.items[idx];
                                          return DataRow(cells: [
                                            DataCell(Text('${idx + 1}')),
                                            DataCell(Row(
                                              children: [
                                                _productAvatar(item.imagePath, 16),
                                                const SizedBox(width: 8),
                                                Column(
                                                  crossAxisAlignment: CrossAxisAlignment.start,
                                                  mainAxisAlignment: MainAxisAlignment.center,
                                                  children: [
                                                    Text(item.productName ?? 'Product #${item.productId}', style: const TextStyle(fontWeight: FontWeight.bold)),
                                                    if (item.productSku != null && item.productSku!.isNotEmpty)
                                                      Text(item.productSku!, style: const TextStyle(fontSize: 10.5, color: Colors.grey)),
                                                  ],
                                                ),
                                              ],
                                            )),
                                            DataCell(Text(Formatters.number(item.quantityOrdered))),
                                            DataCell(Text(
                                              Formatters.number(item.quantityReceived),
                                              style: TextStyle(fontWeight: FontWeight.bold, color: item.quantityReceived >= item.quantityOrdered ? AppColors.success : AppColors.warning),
                                            )),
                                            DataCell(Text(Formatters.currency(item.purchasePrice, symbol: symbol))),
                                            DataCell(Text(item.discount > 0 ? '-${Formatters.currency(item.discount, symbol: symbol)}' : '—')),
                                            DataCell(Text(item.gstRate > 0 ? '${item.gstRate.toStringAsFixed(0)}% (+${Formatters.currency(item.taxAmount, symbol: symbol)})' : '0%')),
                                            DataCell(Text(Formatters.currency(item.totalAmount, symbol: symbol), style: const TextStyle(fontWeight: FontWeight.bold))),
                                          ]);
                                        }),
                                      ),
                                    ),
                                  ),
                              ],
                            ),
                          ),
                        );

                        final taxable = _purchase!.taxableAmount > 0
                            ? _purchase!.taxableAmount
                            : (_purchase!.subtotal - _purchase!.discount).clamp(0.0, double.infinity);

                        final rightSideCards = Column(
                          children: [
                            // Financial Breakdown Card
                            Card(
                              elevation: 0,
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(14),
                                side: BorderSide(color: theme.dividerColor.withValues(alpha: 0.35)),
                              ),
                              child: Padding(
                                padding: const EdgeInsets.all(16.0),
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    const Text('Bill Summary', style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
                                    const Divider(height: 16),
                                    _summaryRow('Subtotal:', Formatters.currency(_purchase!.subtotal, symbol: symbol)),
                                    if (_purchase!.discount > 0)
                                      _summaryRow('Discount:', '-${Formatters.currency(_purchase!.discount, symbol: symbol)}', color: AppColors.success),
                                    _summaryRow('Taxable Amount:', Formatters.currency(taxable, symbol: symbol)),
                                    _summaryRow('GST Tax:', Formatters.currency(_purchase!.tax, symbol: symbol), color: AppColors.info),
                                    if (_purchase!.shippingCharges > 0)
                                      _summaryRow('Shipping Charges:', Formatters.currency(_purchase!.shippingCharges, symbol: symbol)),
                                    if (_purchase!.additionalCharges > 0)
                                      _summaryRow('Additional Charges:', Formatters.currency(_purchase!.additionalCharges, symbol: symbol)),
                                    const Divider(),
                                    _summaryRow('Grand Total:', Formatters.currency(_purchase!.grandTotal, symbol: symbol), isBold: true, fontSize: 16, color: AppColors.primary),
                                    _summaryRow('Paid Amount (${_purchase!.paymentMethod}):', Formatters.currency(_purchase!.paidAmount, symbol: symbol), color: AppColors.success),
                                    _summaryRow(
                                      'Outstanding Due:',
                                      Formatters.currency(_purchase!.dueAmount, symbol: symbol),
                                      isBold: true,
                                      color: _purchase!.dueAmount > 0.01 ? AppColors.danger : AppColors.success,
                                    ),
                                  ],
                                ),
                              ),
                            ),
                            const SizedBox(height: 12),

                            // Supplier & Vendor Information Card
                            Card(
                              elevation: 0,
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(14),
                                side: BorderSide(color: theme.dividerColor.withValues(alpha: 0.35)),
                              ),
                              child: Padding(
                                padding: const EdgeInsets.all(16.0),
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Row(
                                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                      children: [
                                        const Row(
                                          children: [
                                            Icon(Icons.business, color: AppColors.primary, size: 20),
                                            SizedBox(width: 8),
                                            Text('Supplier Details', style: TextStyle(fontSize: 15, fontWeight: FontWeight.bold)),
                                          ],
                                        ),
                                        if (_supplier != null)
                                          TextButton.icon(
                                            style: TextButton.styleFrom(visualDensity: VisualDensity.compact),
                                            icon: const Icon(Icons.open_in_new, size: 14),
                                            label: const Text('View Ledger', style: TextStyle(fontSize: 11)),
                                            onPressed: () => Navigator.push(
                                              context,
                                              MaterialPageRoute(builder: (_) => SupplierDetailsScreen(supplierId: _supplier!.id!)),
                                            ),
                                          ),
                                      ],
                                    ),
                                    const SizedBox(height: 8),
                                    const Divider(height: 1),
                                    const SizedBox(height: 8),
                                    _detailRow('Vendor Name:', _supplier?.name ?? _purchase!.supplierName ?? 'Supplier #${_purchase!.supplierId}'),
                                    _detailRow('Company:', _supplier?.companyName ?? 'Independent Vendor'),
                                    _detailRow('Contact Person:', _supplier?.contactPerson ?? 'N/A'),
                                    _detailRow('Phone / Mobile:', (_supplier?.effectivePhone.isNotEmpty == true) ? _supplier!.effectivePhone : 'N/A'),
                                    _detailRow('GSTIN (Tax ID):', _supplier?.gstin ?? 'Unregistered'),
                                    _detailRow('Payment Terms:', _supplier?.paymentTerms ?? 'Net 30'),
                                    if (_supplier != null)
                                      _detailRow(
                                        'Total Account Due:',
                                        Formatters.currency(_supplier!.outstandingBalance, symbol: symbol),
                                        isBold: true,
                                        valueColor: _supplier!.outstandingBalance > 0 ? AppColors.danger : AppColors.success,
                                      ),
                                  ],
                                ),
                              ),
                            ),
                            const SizedBox(height: 12),

                            // Purchase Details Card
                            Card(
                              elevation: 0,
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(14),
                                side: BorderSide(color: theme.dividerColor.withValues(alpha: 0.35)),
                              ),
                              child: Padding(
                                padding: const EdgeInsets.all(16.0),
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    const Text('Order Meta Details', style: TextStyle(fontSize: 15, fontWeight: FontWeight.bold)),
                                    const SizedBox(height: 8),
                                    _detailRow('Invoice #:', _purchase!.invoiceNumber),
                                    _detailRow('Supplier Bill Ref #:', _purchase!.supplierInvoiceNumber ?? 'N/A'),
                                    _detailRow('Payment Method:', _purchase!.paymentMethod),
                                    _detailRow('Expected Delivery:', _purchase!.expectedDeliveryDate ?? 'N/A'),
                                    _detailRow('Received Date:', _purchase!.receivedDate?.split("T").first ?? 'Pending'),
                                    _detailRow('Created By:', _purchase!.createdByName ?? 'Admin'),
                                    if (_purchase!.notes != null && _purchase!.notes!.isNotEmpty) ...[
                                      const SizedBox(height: 6),
                                      Text('Notes: ${_purchase!.notes}', style: const TextStyle(fontSize: 11.5, color: Colors.grey)),
                                    ],
                                  ],
                                ),
                              ),
                            ),
                          ],
                        );

                        if (isMobile) {
                          return Column(
                            children: [
                              itemsCard,
                              const SizedBox(height: 16),
                              rightSideCards,
                            ],
                          );
                        }

                        return Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Expanded(flex: 2, child: itemsCard),
                            const SizedBox(width: 16),
                            Expanded(flex: 1, child: rightSideCards),
                          ],
                        );
                      }),

                      const SizedBox(height: 20),

                      // Prominent Bill Print / Preview Buttons (matching SaleDetailsScreen)
                      Row(
                        children: [
                          Expanded(
                            child: OutlinedButton.icon(
                              style: OutlinedButton.styleFrom(
                                padding: const EdgeInsets.symmetric(vertical: 12),
                                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                              ),
                              icon: _isPrinting
                                  ? const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2))
                                  : const Icon(Icons.print),
                              label: const Text('Print A4 Bill', style: TextStyle(fontWeight: FontWeight.w600)),
                              onPressed: _isPrinting ? null : () => _printInvoice('a4'),
                            ),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: ElevatedButton.icon(
                              style: ElevatedButton.styleFrom(
                                backgroundColor: AppColors.primary,
                                foregroundColor: Colors.white,
                                padding: const EdgeInsets.symmetric(vertical: 12),
                                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                              ),
                              icon: const Icon(Icons.receipt),
                              label: const Text('Thermal Receipt', style: TextStyle(fontWeight: FontWeight.w600)),
                              onPressed: _isPrinting ? null : () => _printInvoice('thermal_80'),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 20),
                    ],
                  ),
                ),
    );
  }

  Widget _summaryRow(String label, String value, {bool isBold = false, double fontSize = 13, Color? color}) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(label, style: TextStyle(fontWeight: isBold ? FontWeight.bold : FontWeight.normal, fontSize: fontSize)),
          Text(value, style: TextStyle(fontWeight: FontWeight.bold, fontSize: fontSize, color: color)),
        ],
      ),
    );
  }

  Widget _detailRow(String label, String value, {bool isBold = false, Color? valueColor}) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 3),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(label, style: const TextStyle(fontSize: 11.5, color: Colors.grey)),
          const SizedBox(width: 8),
          Flexible(
            child: Text(
              value,
              style: TextStyle(fontSize: 11.5, fontWeight: isBold ? FontWeight.bold : FontWeight.w600, color: valueColor),
              textAlign: TextAlign.right,
              overflow: TextOverflow.ellipsis,
            ),
          ),
        ],
      ),
    );
  }
}
