import 'dart:io';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'dart:math' as math;
import '../../core/constants/app_colors.dart';
import '../../core/utils/formatters.dart';
import '../../core/utils/ui_utils.dart';
import '../../models/product_model.dart';
import '../../models/purchase_model.dart';
import '../../models/supplier_model.dart';
import '../../providers/auth_provider.dart';
import '../../providers/inventory_provider.dart';
import '../../providers/product_provider.dart';
import '../../providers/purchase_provider.dart';
import '../../providers/settings_provider.dart';
import '../../providers/supplier_provider.dart';

class PurchaseFormDialog extends StatefulWidget {
  final PurchaseModel? purchase;
  final ProductModel? preselectedProduct;

  const PurchaseFormDialog({
    super.key,
    this.purchase,
    this.preselectedProduct,
  });

  @override
  State<PurchaseFormDialog> createState() => _PurchaseFormDialogState();
}

class _PurchaseFormDialogState extends State<PurchaseFormDialog> {
  final _formKey = GlobalKey<FormState>();

  SupplierModel? _selectedSupplier;
  late TextEditingController _supplierInvoiceController;
  late TextEditingController _purchaseDateController;
  late TextEditingController _expectedDateController;
  late TextEditingController _shippingController;
  late TextEditingController _additionalChargesController;
  late TextEditingController _discountController;
  late TextEditingController _paidAmountController;
  late TextEditingController _notesController;

  String _purchaseStatus = 'Received';
  String _paymentMethod = 'Cash';

  final List<String> _statusOptions = [
    'Draft',
    'Ordered',
    'Partially Received',
    'Received',
  ];

  final List<String> _paymentMethods = [
    'Cash',
    'UPI',
    'Bank Transfer',
    'Card',
    'Cheque',
    'Credit Account',
  ];

  final List<PurchaseItemModel> _items = [];

  @override
  void initState() {
    super.initState();
    final p = widget.purchase;
    final nowStr = DateTime.now().toIso8601String().split('T').first;

    _supplierInvoiceController = TextEditingController(text: p?.supplierInvoiceNumber ?? '');
    _purchaseDateController = TextEditingController(text: p?.purchaseDate.split('T').first ?? nowStr);
    _expectedDateController = TextEditingController(text: p?.expectedDeliveryDate?.split('T').first ?? '');
    _shippingController = TextEditingController(text: p != null && p.shippingCharges > 0 ? p.shippingCharges.toString() : '');
    _additionalChargesController = TextEditingController(text: p != null && p.additionalCharges > 0 ? p.additionalCharges.toString() : '');
    _discountController = TextEditingController(text: p != null && p.discount > 0 ? p.discount.toString() : '');
    _paidAmountController = TextEditingController(text: p != null && p.paidAmount > 0 ? p.paidAmount.toString() : '');
    _notesController = TextEditingController(text: p?.notes ?? '');

    if (p != null) {
      _purchaseStatus = p.purchaseStatus;
      _paymentMethod = p.paymentMethod;
      _items.addAll(p.items);
    } else if (widget.preselectedProduct != null) {
      final prod = widget.preselectedProduct!;
      _items.add(PurchaseItemModel(
        productId: prod.id!,
        productName: prod.name,
        productSku: prod.sku,
        barcode: prod.barcode,
        quantityOrdered: 10.0,
        quantityReceived: 10.0,
        purchasePrice: prod.purchasePrice,
        gstRate: prod.gstRate,
        taxAmount: (prod.purchasePrice * 10.0) * (prod.gstRate / 100),
        totalAmount: (prod.purchasePrice * 10.0) * (1 + prod.gstRate / 100),
      ));
    }

    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) {
        Provider.of<ProductProvider>(context, listen: false).loadProducts();
      }
    });
  }

  @override
  void dispose() {
    _supplierInvoiceController.dispose();
    _purchaseDateController.dispose();
    _expectedDateController.dispose();
    _shippingController.dispose();
    _additionalChargesController.dispose();
    _discountController.dispose();
    _paidAmountController.dispose();
    _notesController.dispose();
    super.dispose();
  }

  double get _rawSubtotal => _items.fold(0.0, (sum, i) => sum + (i.quantityOrdered * i.purchasePrice));
  double get _itemDiscounts => _items.fold(0.0, (sum, i) => sum + i.discount);
  double get _cartDiscount => double.tryParse(_discountController.text.trim()) ?? 0.0;
  double get _totalDiscount => _itemDiscounts + _cartDiscount;

  double get _taxableAmount {
    final sub = _rawSubtotal - _totalDiscount;
    return sub > 0 ? sub : 0.0;
  }

  double get _totalGst => _items.fold(0.0, (sum, i) {
        final itemSub = (i.quantityOrdered * i.purchasePrice) - i.discount;
        final itemTaxable = itemSub > 0 ? itemSub : 0.0;
        return sum + (itemTaxable * (i.gstRate / 100));
      });

  double get _shipping => double.tryParse(_shippingController.text.trim()) ?? 0.0;
  double get _additional => double.tryParse(_additionalChargesController.text.trim()) ?? 0.0;
  double get _grandTotal => _taxableAmount + _totalGst + _shipping + _additional;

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

  Color _stockColor(ProductModel p) {
    if (p.isOutOfStock) return AppColors.danger;
    if (p.isLowStock) return AppColors.warning;
    return AppColors.success;
  }

  String _stockStatusLabel(ProductModel p) {
    if (p.isOutOfStock) return 'Out of Stock';
    if (p.isLowStock) return 'Low Stock';
    return 'In Stock';
  }

  void _addItemDialog() {
    final allProducts = Provider.of<ProductProvider>(context, listen: false).products;
    final existingProductIds = _items.map((i) => i.productId).toSet();
    final products = allProducts.where((p) => p.id != null && !existingProductIds.contains(p.id)).toList();

    final symbol = Provider.of<SettingsProvider>(context, listen: false).currencySymbol;
    if (products.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('All available products have already been added to this purchase order.'), backgroundColor: AppColors.warning),
      );
      return;
    }

    ProductModel? selProd = products.firstOrNull;
    final searchController = TextEditingController();
    final qtyController = TextEditingController(text: '10');
    final priceController = TextEditingController(text: (selProd?.purchasePrice ?? 0.0).toString());
    final discController = TextEditingController(text: '0.0');
    final gstController = TextEditingController(text: (selProd?.gstRate ?? 0.0).toString());
    final batchController = TextEditingController(text: 'BATCH-${DateTime.now().millisecondsSinceEpoch.toString().substring(7)}');

    showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDlgState) {
          final q = searchController.text.trim().toLowerCase();
          final filteredProducts = q.isEmpty
              ? products
              : products.where((p) {
                  return p.name.toLowerCase().contains(q) ||
                      p.sku.toLowerCase().contains(q) ||
                      (p.barcode ?? '').toLowerCase().contains(q);
                }).toList();

          if (filteredProducts.isNotEmpty && (selProd == null || !filteredProducts.any((p) => p.id == selProd!.id))) {
            selProd = filteredProducts.first;
            priceController.text = selProd!.purchasePrice.toString();
            gstController.text = selProd!.gstRate.toString();
          } else if (filteredProducts.isEmpty) {
            selProd = null;
          }

          final enteredQty = double.tryParse(qtyController.text.trim()) ?? 0.0;
          final enteredPrice = double.tryParse(priceController.text.trim()) ?? (selProd?.purchasePrice ?? 0.0);
          final enteredDisc = double.tryParse(discController.text.trim()) ?? 0.0;
          final enteredGst = double.tryParse(gstController.text.trim()) ?? (selProd?.gstRate ?? 0.0);
          final previewBase = (enteredQty * enteredPrice) - enteredDisc;
          final previewTaxable = previewBase > 0 ? previewBase : 0.0;
          final previewTax = previewTaxable * (enteredGst / 100);
          final previewTotal = previewTaxable + previewTax;

          return AlertDialog(
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
            title: const Row(
              children: [
                Icon(Icons.add_shopping_cart, color: AppColors.primary, size: 22),
                SizedBox(width: 8),
                Expanded(child: Text('Add Product Item to Purchase', style: TextStyle(fontSize: 17, fontWeight: FontWeight.bold))),
              ],
            ),
            content: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 480),
              child: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    TextField(
                      controller: searchController,
                      decoration: _deco(
                        labelText: 'Search Product (Name / SKU / Barcode)',
                        prefixIcon: const Icon(Icons.search, size: 18),
                      ),
                      onChanged: (_) => setDlgState(() {}),
                    ),
                    const SizedBox(height: 10),
                    DropdownButtonFormField<int>(
                      key: ValueKey('prod_drop_${selProd?.id}_${filteredProducts.length}'),
                      initialValue: selProd?.id,
                      isExpanded: true,
                      decoration: _deco(labelText: 'Select Product *', prefixIcon: const Icon(Icons.inventory_2, size: 18)),
                      items: filteredProducts.map((p) {
                        final stColor = _stockColor(p);
                        return DropdownMenuItem<int>(
                          value: p.id,
                          child: Row(
                            children: [
                              _productAvatar(p.imagePath, 13),
                              const SizedBox(width: 8),
                              Expanded(
                                child: Text(
                                  '${p.name} (${p.sku})',
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(fontSize: 13),
                                ),
                              ),
                              const SizedBox(width: 6),
                              Container(
                                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                                decoration: BoxDecoration(
                                  color: stColor.withValues(alpha: 0.12),
                                  borderRadius: BorderRadius.circular(8),
                                  border: Border.all(color: stColor.withValues(alpha: 0.4)),
                                ),
                                child: Text(
                                  'Stock: ${Formatters.number(p.currentStock)} ${p.unit}',
                                  style: TextStyle(fontSize: 10.5, fontWeight: FontWeight.bold, color: stColor),
                                ),
                              ),
                            ],
                          ),
                        );
                      }).toList(),
                      onChanged: (val) {
                        if (val != null) {
                          final match = filteredProducts.firstWhere((p) => p.id == val);
                          setDlgState(() {
                            selProd = match;
                            priceController.text = match.purchasePrice.toString();
                            gstController.text = match.gstRate.toString();
                          });
                        }
                      },
                    ),
                    if (selProd != null) ...[
                      const SizedBox(height: 10),
                      Container(
                        width: double.infinity,
                        padding: const EdgeInsets.all(10),
                        decoration: BoxDecoration(
                          color: _stockColor(selProd!).withValues(alpha: 0.08),
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(color: _stockColor(selProd!).withValues(alpha: 0.3)),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              mainAxisAlignment: MainAxisAlignment.spaceBetween,
                              children: [
                                Row(
                                  children: [
                                    Icon(Icons.warehouse_outlined, size: 16, color: _stockColor(selProd!)),
                                    const SizedBox(width: 6),
                                    Text(
                                      'Current Stock: ${Formatters.number(selProd!.currentStock)} ${selProd!.unit}',
                                      style: TextStyle(
                                        fontWeight: FontWeight.bold,
                                        fontSize: 13,
                                        color: _stockColor(selProd!),
                                      ),
                                    ),
                                  ],
                                ),
                                Container(
                                  padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                                  decoration: BoxDecoration(
                                    color: _stockColor(selProd!),
                                    borderRadius: BorderRadius.circular(8),
                                  ),
                                  child: Text(
                                    _stockStatusLabel(selProd!),
                                    style: const TextStyle(color: Colors.white, fontSize: 10, fontWeight: FontWeight.bold),
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 5),
                            Wrap(
                              spacing: 12,
                              runSpacing: 4,
                              children: [
                                Text(
                                  'Min Stock: ${Formatters.number(selProd!.minStock)} ${selProd!.unit}',
                                  style: const TextStyle(fontSize: 11.5, color: Colors.grey),
                                ),
                                Text(
                                  'Sale Price: ${Formatters.currency(selProd!.sellingPrice, symbol: symbol)}',
                                  style: const TextStyle(fontSize: 11.5, color: Colors.grey),
                                ),
                                if (enteredQty > 0)
                                  Text(
                                    _purchaseStatus == 'Received' || _purchaseStatus == 'Partially Received'
                                        ? 'After Add: ${Formatters.number(selProd!.currentStock + enteredQty)} ${selProd!.unit}'
                                        : 'On Receive: ${Formatters.number(selProd!.currentStock + enteredQty)} ${selProd!.unit}',
                                    style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.bold, color: AppColors.primary),
                                  ),
                              ],
                            ),
                          ],
                        ),
                      ),
                    ] else ...[
                      const SizedBox(height: 10),
                      const Text('No matching product found.', style: TextStyle(color: AppColors.danger, fontSize: 12)),
                    ],
                    const SizedBox(height: 12),
                    Row(
                      children: [
                        Expanded(
                          child: TextFormField(
                            controller: qtyController,
                            keyboardType: const TextInputType.numberWithOptions(decimal: true),
                            decoration: _deco(labelText: 'Quantity Ordered *'),
                            onChanged: (_) => setDlgState(() {}),
                          ),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: TextFormField(
                            controller: priceController,
                            keyboardType: const TextInputType.numberWithOptions(decimal: true),
                            decoration: _deco(labelText: 'Unit Cost Price *'),
                            onChanged: (_) => setDlgState(() {}),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 12),
                    Row(
                      children: [
                        Expanded(
                          child: TextFormField(
                            controller: discController,
                            keyboardType: const TextInputType.numberWithOptions(decimal: true),
                            decoration: _deco(labelText: 'Item Discount'),
                            onChanged: (_) => setDlgState(() {}),
                          ),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: TextFormField(
                            controller: gstController,
                            keyboardType: const TextInputType.numberWithOptions(decimal: true),
                            decoration: _deco(labelText: 'GST %'),
                            onChanged: (_) => setDlgState(() {}),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 12),
                    TextFormField(
                      controller: batchController,
                      decoration: _deco(labelText: 'Batch Number', prefixIcon: const Icon(Icons.batch_prediction, size: 18)),
                    ),
                    const SizedBox(height: 10),
                    Container(
                      width: double.infinity,
                      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                      decoration: BoxDecoration(
                        color: AppColors.primary.withValues(alpha: 0.06),
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Text(
                            'Tax: ${Formatters.currency(previewTax, symbol: symbol)}',
                            style: const TextStyle(fontSize: 12, color: Colors.grey),
                          ),
                          Text(
                            'Item Total: ${Formatters.currency(previewTotal, symbol: symbol)}',
                            style: const TextStyle(fontSize: 13.5, fontWeight: FontWeight.bold, color: AppColors.primary),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
            actions: [
              TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
              ElevatedButton(
                style: ElevatedButton.styleFrom(backgroundColor: AppColors.primary, foregroundColor: Colors.white),
                onPressed: selProd == null
                    ? null
                    : () {
                        final qty = double.tryParse(qtyController.text.trim()) ?? 1.0;
                        if (qty <= 0) return;
                        final price = double.tryParse(priceController.text.trim()) ?? selProd!.purchasePrice;
                        final disc = double.tryParse(discController.text.trim()) ?? 0.0;
                        final gst = double.tryParse(gstController.text.trim()) ?? selProd!.gstRate;

                        final itemSub = (qty * price) - disc;
                        final tax = (itemSub > 0 ? itemSub : 0.0) * (gst / 100);
                        final total = (itemSub > 0 ? itemSub : 0.0) + tax;

                        setState(() {
                          _items.add(PurchaseItemModel(
                            productId: selProd!.id!,
                            productName: selProd!.name,
                            productSku: selProd!.sku,
                            barcode: selProd!.barcode,
                            imagePath: selProd!.imagePath,
                            quantityOrdered: qty,
                            quantityReceived: _purchaseStatus == 'Received' ? qty : 0.0,
                            purchasePrice: price,
                            discount: disc,
                            gstRate: gst,
                            taxAmount: tax,
                            totalAmount: total,
                            batchNumber: batchController.text.trim(),
                          ));
                        });
                        Navigator.pop(ctx);
                      },
                child: const Text('Add Item'),
              ),
            ],
          );
        },
      ),
    );
  }

  void _savePurchase() async {
    if (!_formKey.currentState!.validate()) return;
    if (_selectedSupplier == null && widget.purchase == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Select a supplier.'), backgroundColor: AppColors.danger),
      );
      return;
    }
    if (_items.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Add at least one product item to purchase.'), backgroundColor: AppColors.danger),
      );
      return;
    }

    final purchaseProvider = Provider.of<PurchaseProvider>(context, listen: false);
    final productProvider = Provider.of<ProductProvider>(context, listen: false);
    final supplierProvider = Provider.of<SupplierProvider>(context, listen: false);
    final inventoryProvider = Provider.of<InventoryProvider>(context, listen: false);
    final userId = Provider.of<AuthProvider>(context, listen: false).currentUser?.id ?? 1;

    final purNum = widget.purchase?.purchaseNumber ?? await purchaseProvider.generateNextPurchaseNumber();
    final invNum = widget.purchase?.invoiceNumber ?? await purchaseProvider.generateNextInvoiceNumber();

    final paidAmt = double.tryParse(_paidAmountController.text.trim()) ?? 0.0;
    final grandTot = _grandTotal;

    String paymentStatus = 'Unpaid';
    if (paidAmt >= grandTot - 0.01) {
      paymentStatus = 'Paid';
    } else if (paidAmt > 0) {
      paymentStatus = 'Partially Paid';
    }

    final now = DateTime.now().toIso8601String();

    final purchase = PurchaseModel(
      id: widget.purchase?.id,
      purchaseNumber: purNum,
      invoiceNumber: invNum,
      supplierId: _selectedSupplier?.id ?? widget.purchase!.supplierId,
      supplierName: _selectedSupplier?.name ?? widget.purchase?.supplierName,
      supplierInvoiceNumber: _supplierInvoiceController.text.trim().isEmpty ? null : _supplierInvoiceController.text.trim(),
      purchaseDate: _purchaseDateController.text.trim(),
      expectedDeliveryDate: _expectedDateController.text.trim().isEmpty ? null : _expectedDateController.text.trim(),
      receivedDate: _purchaseStatus == 'Received' ? now : widget.purchase?.receivedDate,
      purchaseStatus: _purchaseStatus,
      subtotal: _rawSubtotal,
      discount: _totalDiscount,
      taxableAmount: _taxableAmount,
      tax: _totalGst,
      shippingCharges: _shipping,
      additionalCharges: _additional,
      grandTotal: grandTot,
      paidAmount: paidAmt,
      paymentStatus: paymentStatus,
      paymentMethod: _paymentMethod,
      notes: _notesController.text.trim().isEmpty ? null : _notesController.text.trim(),
      createdBy: widget.purchase?.createdBy ?? userId,
      createdAt: widget.purchase?.createdAt ?? now,
      updatedAt: now,
      items: _items,
    );

    final success = await purchaseProvider.createPurchase(purchase, _items);

    if (success) {
      await productProvider.loadProducts();
      await supplierProvider.loadSuppliers();
      await inventoryProvider.loadTransactions();
      await inventoryProvider.loadReorderSuggestions();
    }

    if (success && mounted) {
      Navigator.pop(context, true);
      UiUtils.showTopMessage(context, 'Purchase order created successfully!', isError: false);
    } else if (purchaseProvider.errorMessage != null && mounted) {
      UiUtils.showTopMessage(context, purchaseProvider.errorMessage!, isError: true);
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

  Widget _fields(List<Widget> children, {required int cols}) {
    final rows = <Widget>[];
    for (var i = 0; i < children.length; i += cols) {
      final chunk = children.sublist(i, math.min(i + cols, children.length));
      rows.add(Padding(
        padding: const EdgeInsets.only(bottom: 12),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            for (var j = 0; j < chunk.length; j++) ...[
              if (j > 0) const SizedBox(width: 12),
              Expanded(child: chunk[j]),
            ],
          ],
        ),
      ));
    }
    return Column(children: rows);
  }

  Widget _section(IconData icon, String title, Widget child) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    return Container(
      width: double.infinity,
      margin: const EdgeInsets.only(bottom: 14),
      padding: const EdgeInsets.fromLTRB(14, 12, 14, 2),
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
              Icon(icon, size: 16, color: AppColors.primary),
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
    final suppliers = Provider.of<SupplierProvider>(context).suppliers;
    final symbol = Provider.of<SettingsProvider>(context).currencySymbol;
    final mediaQuery = MediaQuery.of(context);
    final isMobile = mediaQuery.size.width < 540;

    if (_selectedSupplier == null && suppliers.isNotEmpty) {
      if (widget.purchase != null) {
        _selectedSupplier = suppliers.where((s) => s.id == widget.purchase!.supplierId).firstOrNull;
      } else {
        _selectedSupplier = suppliers.first;
      }
    }

    return Dialog(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
      insetPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 24),
      clipBehavior: Clip.antiAlias,
      child: Container(
        width: 820,
        constraints: BoxConstraints(maxHeight: mediaQuery.size.height * 0.9),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            // ── Header Banner ──
            Container(
              padding: const EdgeInsets.fromLTRB(20, 14, 8, 14),
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  colors: [AppColors.primary, Color.lerp(AppColors.primary, const Color(0xFF0F172A), 0.5)!],
                ),
              ),
              child: Row(
                children: [
                  Container(
                    padding: const EdgeInsets.all(9),
                    decoration: BoxDecoration(color: Colors.white.withValues(alpha: 0.18), borderRadius: BorderRadius.circular(12)),
                    child: const Icon(Icons.shopping_bag_rounded, color: Colors.white, size: 22),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          widget.purchase == null ? 'Create Purchase Order / Bill' : 'Edit Purchase Order',
                          style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800, color: Colors.white),
                        ),
                        Text(
                          'Record stock purchase, vendor billing, and tax details',
                          style: TextStyle(fontSize: 11.5, color: Colors.white.withValues(alpha: 0.8)),
                        ),
                      ],
                    ),
                  ),
                  IconButton(icon: const Icon(Icons.close, color: Colors.white), onPressed: () => Navigator.pop(context)),
                ],
              ),
            ),

            // ── Scrollable Body ──
            Expanded(
              child: SingleChildScrollView(
                padding: EdgeInsets.only(left: 18, right: 18, top: 16, bottom: mediaQuery.viewInsets.bottom + 20),
                child: Form(
                  key: _formKey,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      _section(
                        Icons.business_outlined,
                        'VENDOR & ORDER STATUS',
                        _fields([
                          Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              DropdownButtonFormField<int>(
                                initialValue: _selectedSupplier?.id,
                                isExpanded: true,
                                decoration: _deco(labelText: 'Select Supplier / Vendor *', prefixIcon: const Icon(Icons.business, size: 18)),
                                items: suppliers
                                    .map((s) => DropdownMenuItem(value: s.id, child: Text('${s.name} (${s.companyName ?? "Indv"})')))
                                    .toList(),
                                validator: (v) => v == null ? 'Select a supplier' : null,
                                onChanged: (val) {
                                  if (val != null) {
                                    setState(() => _selectedSupplier = suppliers.firstWhere((s) => s.id == val));
                                  }
                                },
                              ),
                              if (_selectedSupplier != null)
                                Padding(
                                  padding: const EdgeInsets.only(top: 4),
                                  child: Text(
                                    _selectedSupplier!.outstandingBalance > 0
                                        ? 'Supplier Due Balance: ${Formatters.currency(_selectedSupplier!.outstandingBalance, symbol: symbol)}'
                                        : (_selectedSupplier!.outstandingBalance < 0
                                            ? 'Supplier Return Credit Available: ${Formatters.currency(_selectedSupplier!.outstandingBalance.abs(), symbol: symbol)} (Auto-adjusts)'
                                            : 'Supplier Balance: 0.00'),
                                    style: TextStyle(
                                      fontSize: 11,
                                      fontWeight: FontWeight.bold,
                                      color: _selectedSupplier!.outstandingBalance < 0
                                          ? AppColors.success
                                          : AppColors.info,
                                    ),
                                  ),
                                ),
                            ],
                          ),
                          DropdownButtonFormField<String>(
                            initialValue: _purchaseStatus,
                            decoration: _deco(labelText: 'Purchase Status *', prefixIcon: const Icon(Icons.flag, size: 18)),
                            items: _statusOptions.map((st) => DropdownMenuItem(value: st, child: Text(st))).toList(),
                            onChanged: (val) {
                              if (val != null) {
                                setState(() {
                                  _purchaseStatus = val;
                                  if (_purchaseStatus == 'Received') {
                                    for (int i = 0; i < _items.length; i++) {
                                      _items[i] = _items[i].copyWith(quantityReceived: _items[i].quantityOrdered);
                                    }
                                  }
                                });
                              }
                            },
                          ),
                        ], cols: isMobile ? 1 : 2),
                      ),

                      _section(
                        Icons.receipt_long_outlined,
                        'INVOICE & DATES',
                        _fields([
                          TextFormField(
                            controller: _supplierInvoiceController,
                            decoration: _deco(labelText: 'Supplier Invoice / Bill #', hintText: 'e.g. INV-2025-998', prefixIcon: const Icon(Icons.receipt, size: 18)),
                          ),
                          TextFormField(
                            controller: _purchaseDateController,
                            decoration: _deco(labelText: 'Purchase Date', hintText: 'YYYY-MM-DD', prefixIcon: const Icon(Icons.calendar_today, size: 18)),
                          ),
                          TextFormField(
                            controller: _expectedDateController,
                            decoration: _deco(labelText: 'Expected Delivery Date', hintText: 'YYYY-MM-DD', prefixIcon: const Icon(Icons.event, size: 18)),
                          ),
                        ], cols: isMobile ? 1 : 3),
                      ),

                      _section(
                        Icons.inventory_2_outlined,
                        'PURCHASE LINE ITEMS',
                        Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              mainAxisAlignment: MainAxisAlignment.spaceBetween,
                              children: [
                                const Text('Products Added', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 13)),
                                ElevatedButton.icon(
                                  style: ElevatedButton.styleFrom(backgroundColor: AppColors.primary, visualDensity: VisualDensity.compact),
                                  icon: const Icon(Icons.add, size: 16),
                                  label: const Text('Add Product Item'),
                                  onPressed: _addItemDialog,
                                ),
                              ],
                            ),
                            const SizedBox(height: 8),
                            Container(
                              decoration: BoxDecoration(
                                border: Border.all(color: Colors.grey.shade300),
                                borderRadius: BorderRadius.circular(12),
                              ),
                              child: _items.isEmpty
                                  ? const Padding(
                                      padding: EdgeInsets.all(24.0),
                                      child: Center(child: Text('No product items added yet. Click "Add Product Item" above.', style: TextStyle(color: Colors.grey))),
                                    )
                                  : ListView.separated(
                                      shrinkWrap: true,
                                      physics: const NeverScrollableScrollPhysics(),
                                      itemCount: _items.length,
                                      separatorBuilder: (_, __) => const Divider(height: 1),
                                      itemBuilder: (ctx, idx) {
                                        final item = _items[idx];
                                        final allProducts = Provider.of<ProductProvider>(context).products;
                                        final prod = allProducts.where((p) => p.id == item.productId).firstOrNull;
                                        final stockText = prod != null
                                            ? 'Current Stock: ${Formatters.number(prod.currentStock)} ${prod.unit}'
                                                '${_purchaseStatus == 'Received' || _purchaseStatus == 'Partially Received' ? ' -> New: ${Formatters.number(prod.currentStock + item.quantityOrdered)} ${prod.unit}' : ''}'
                                            : null;
                                        return ListTile(
                                          dense: true,
                                          leading: _productAvatar(item.imagePath ?? prod?.imagePath, 18),
                                          title: Text('${item.productName} (${item.productSku})', style: const TextStyle(fontWeight: FontWeight.bold)),
                                          subtitle: Column(
                                            crossAxisAlignment: CrossAxisAlignment.start,
                                            children: [
                                              Text(
                                                'Qty: ${Formatters.number(item.quantityOrdered)} @ ${Formatters.currency(item.purchasePrice, symbol: symbol)} | GST: ${item.gstRate}% | Tax: ${Formatters.currency(item.taxAmount, symbol: symbol)}',
                                                style: const TextStyle(fontSize: 11),
                                              ),
                                              if (stockText != null)
                                                Text(
                                                  stockText,
                                                  style: TextStyle(
                                                    fontSize: 11,
                                                    fontWeight: FontWeight.w600,
                                                    color: _stockColor(prod!),
                                                  ),
                                                ),
                                            ],
                                          ),
                                          trailing: Row(
                                            mainAxisSize: MainAxisSize.min,
                                            children: [
                                              Text(Formatters.currency(item.totalAmount, symbol: symbol), style: const TextStyle(fontWeight: FontWeight.bold, color: AppColors.primary)),
                                              IconButton(
                                                icon: const Icon(Icons.delete, color: AppColors.danger, size: 18),
                                                onPressed: () => setState(() => _items.removeAt(idx)),
                                              ),
                                            ],
                                          ),
                                        );
                                      },
                                    ),
                            ),
                          ],
                        ),
                      ),

                      _section(
                        Icons.payments_outlined,
                        'CHARGES & PAYMENT DETAILS',
                        Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            _fields([
                              TextFormField(
                                controller: _discountController,
                                keyboardType: const TextInputType.numberWithOptions(decimal: true),
                                decoration: _deco(labelText: 'Order Discount ($symbol)', prefixIcon: const Icon(Icons.discount, size: 18)),
                                onChanged: (_) => setState(() {}),
                              ),
                              TextFormField(
                                controller: _shippingController,
                                keyboardType: const TextInputType.numberWithOptions(decimal: true),
                                decoration: _deco(labelText: 'Shipping Charges ($symbol)', prefixIcon: const Icon(Icons.local_shipping, size: 18)),
                                onChanged: (_) => setState(() {}),
                              ),
                              TextFormField(
                                controller: _additionalChargesController,
                                keyboardType: const TextInputType.numberWithOptions(decimal: true),
                                decoration: _deco(labelText: 'Additional Charges ($symbol)', prefixIcon: const Icon(Icons.add_card, size: 18)),
                                onChanged: (_) => setState(() {}),
                              ),
                            ], cols: isMobile ? 1 : 3),
                            const SizedBox(height: 4),
                            _fields([
                              TextFormField(
                                controller: _paidAmountController,
                                keyboardType: const TextInputType.numberWithOptions(decimal: true),
                                decoration: _deco(labelText: 'Paid Amount ($symbol)', prefixIcon: const Icon(Icons.payment, size: 18)).copyWith(
                                  suffixIcon: TextButton(
                                    onPressed: () {
                                      setState(() {
                                        _paidAmountController.text = _grandTotal.toStringAsFixed(2);
                                      });
                                    },
                                    child: const Text('Full', style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold)),
                                  ),
                                ),
                                onChanged: (_) => setState(() {}),
                              ),
                              DropdownButtonFormField<String>(
                                initialValue: _paymentMethod,
                                decoration: _deco(labelText: 'Payment Method', prefixIcon: const Icon(Icons.account_balance_wallet, size: 18)),
                                items: _paymentMethods.map((m) => DropdownMenuItem(value: m, child: Text(m))).toList(),
                                onChanged: (val) {
                                  if (val != null) setState(() => _paymentMethod = val);
                                },
                              ),
                            ], cols: isMobile ? 1 : 2),
                          ],
                        ),
                      ),

                      // Calculations Box
                      Builder(builder: (context) {
                        final paidNow = double.tryParse(_paidAmountController.text.trim()) ?? 0.0;
                        final dueNow = (_grandTotal - paidNow) > 0 ? (_grandTotal - paidNow) : 0.0;
                        return Container(
                          width: double.infinity,
                          padding: const EdgeInsets.all(14),
                          decoration: BoxDecoration(
                            color: AppColors.primary.withValues(alpha: 0.05),
                            borderRadius: BorderRadius.circular(16),
                            border: Border.all(color: AppColors.primary.withValues(alpha: 0.2)),
                          ),
                          child: Column(
                            children: [
                              Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [const Text('Raw Subtotal:'), Text(Formatters.currency(_rawSubtotal, symbol: symbol))]),
                              const SizedBox(height: 4),
                              Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [const Text('Total Discount:'), Text('-${Formatters.currency(_totalDiscount, symbol: symbol)}')]),
                              const SizedBox(height: 4),
                              Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [const Text('Total GST Tax:'), Text(Formatters.currency(_totalGst, symbol: symbol))]),
                              if (_shipping > 0) ...[const SizedBox(height: 4), Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [const Text('Shipping:'), Text(Formatters.currency(_shipping, symbol: symbol))])],
                              if (_additional > 0) ...[const SizedBox(height: 4), Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [const Text('Additional Charges:'), Text(Formatters.currency(_additional, symbol: symbol))])],
                              const Divider(height: 16),
                              Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
                                const Text('GRAND TOTAL:', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 15)),
                                Text(Formatters.currency(_grandTotal, symbol: symbol), style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 18, color: AppColors.primary)),
                              ]),
                              const SizedBox(height: 6),
                              Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
                                const Text('Paid Amount:', style: TextStyle(fontSize: 13)),
                                Text(Formatters.currency(paidNow, symbol: symbol), style: const TextStyle(fontWeight: FontWeight.w600, color: AppColors.success)),
                              ]),
                              const SizedBox(height: 2),
                              Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
                                const Text('Balance Due:', style: TextStyle(fontSize: 13)),
                                Text(
                                  Formatters.currency(dueNow, symbol: symbol),
                                  style: TextStyle(fontWeight: FontWeight.bold, color: dueNow > 0.01 ? AppColors.danger : AppColors.success),
                                ),
                              ]),
                            ],
                          ),
                        );
                      }),
                      const SizedBox(height: 14),

                      _section(
                        Icons.notes_rounded,
                        'NOTES',
                        TextFormField(
                          controller: _notesController,
                          maxLines: 2,
                          decoration: _deco(labelText: 'Notes / Special Instructions', prefixIcon: const Icon(Icons.description, size: 18)),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),

            // ── Footer ──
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
                    onPressed: () => Navigator.pop(context),
                    child: const Text('Cancel'),
                  ),
                  const SizedBox(width: 12),
                  ElevatedButton.icon(
                    style: ElevatedButton.styleFrom(
                      backgroundColor: AppColors.primary,
                      foregroundColor: Colors.white,
                      padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 12),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                    ),
                    icon: Icon(widget.purchase == null ? Icons.add : Icons.save),
                    label: Text(widget.purchase == null ? 'Create Purchase Order' : 'Save Changes', style: const TextStyle(fontWeight: FontWeight.bold)),
                    onPressed: _savePurchase,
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
