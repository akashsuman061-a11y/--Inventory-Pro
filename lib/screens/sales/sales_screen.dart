import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:pdf/pdf.dart';
import 'package:printing/printing.dart';
import 'package:provider/provider.dart';
import '../../components/app_layout.dart';
import '../../core/constants/app_colors.dart';
import '../../core/utils/formatters.dart';
import '../../core/utils/responsive.dart';
import '../../models/customer_model.dart';
import '../../models/discount_model.dart';
import '../../models/product_model.dart';
import '../../models/sale_model.dart';
import '../../providers/auth_provider.dart';
import '../../providers/category_provider.dart';
import '../../providers/customer_provider.dart';
import '../../providers/discount_provider.dart';
import '../../providers/inventory_provider.dart';
import '../../providers/product_provider.dart';
import '../../providers/sale_provider.dart';
import '../../providers/settings_provider.dart';
import '../../routes/app_routes.dart';
import '../../services/invoice_pdf_service.dart';
import '../../core/widgets/admin_pin_dialog.dart';
import '../../services/audit_service.dart';
import '../inventory/barcode_scanner_screen.dart';
import 'checkout_dialog.dart';
import 'sale_details_screen.dart';

class SalesScreen extends StatefulWidget {
  const SalesScreen({super.key});

  @override
  State<SalesScreen> createState() => _SalesScreenState();
}

class _SalesScreenState extends State<SalesScreen>
    with SingleTickerProviderStateMixin {
  late TabController _tabController;
  final TextEditingController _searchProductController = TextEditingController();
  final TextEditingController _barcodeController = TextEditingController();
  final TextEditingController _searchHistoryController = TextEditingController();
  final TextEditingController _historyStartDateController =
      TextEditingController();
  final TextEditingController _historyEndDateController =
      TextEditingController();

  final FocusNode _barcodeFocusNode = FocusNode();
  final FocusNode _barcodeKeyListenerFocusNode = FocusNode();

  CustomerModel? _selectedCustomer;
  int? _selectedCategoryId;
  bool _inStockOnly = false;
  bool _isGridView = false;

  String _historyStatusFilter = 'All';
  String _historyPricingFilter = 'All';
  String _historyStartDate = '';
  String _historyEndDate = '';
  String _quickDateRange = 'all'; // 'all', 'today', '7d', '30d'

  DateTime? _lastBarcodeScan;
  String _lastBarcodeValue = '';

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 2, vsync: this);
    _tabController.addListener(() {
      if (_tabController.index == 1 && mounted) {
        Provider.of<SaleProvider>(context, listen: false).loadSales();
      }
    });
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      Provider.of<SaleProvider>(context, listen: false).loadSales();
      Provider.of<ProductProvider>(context, listen: false).loadProducts();
      Provider.of<DiscountProvider>(context, listen: false).loadDiscounts();
      Provider.of<CategoryProvider>(context, listen: false).loadCategories();
    });
  }

  @override
  void dispose() {
    _tabController.dispose();
    _searchProductController.dispose();
    _barcodeController.dispose();
    _searchHistoryController.dispose();
    _historyStartDateController.dispose();
    _historyEndDateController.dispose();
    _barcodeFocusNode.dispose();
    _barcodeKeyListenerFocusNode.dispose();
    super.dispose();
  }

  void _onBarcodeSubmitted(String value) {
    final trimmed = value.trim();
    if (trimmed.isEmpty) return;

    final now = DateTime.now();
    if (_lastBarcodeValue == trimmed &&
        _lastBarcodeScan != null &&
        now.difference(_lastBarcodeScan!).inMilliseconds < 500) {
      _barcodeController.clear();
      return;
    }
    _lastBarcodeValue = trimmed;
    _lastBarcodeScan = now;
    _barcodeController.clear();

    _lookupAndAddByBarcode(trimmed);
  }

  Future<void> _lookupAndAddByBarcode(String code) async {
    final saleProvider = Provider.of<SaleProvider>(context, listen: false);
    final productProvider =
        Provider.of<ProductProvider>(context, listen: false);
    final product = await productProvider.getProductByBarcode(code);

    if (!mounted) return;

    if (product == null) {
      _showBarcodeNotFoundDialog(code);
      return;
    }

    if (product.isOutOfStock) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('"${product.name}" is out of stock.'),
          backgroundColor: AppColors.warning,
        ),
      );
      return;
    }

    saleProvider.addToCart(product);
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text('Added "${product.name}" to cart'),
        backgroundColor: AppColors.success,
        duration: const Duration(seconds: 1),
      ),
    );
  }

  Future<void> _openCameraScanner() async {
    await Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => const BarcodeScannerScreen(mode: 'pos'),
      ),
    );
  }

  void _showBarcodeNotFoundDialog(String code) {
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        title: const Row(
          children: [
            Icon(Icons.qr_code_scanner, color: AppColors.warning),
            SizedBox(width: 8),
            Text('Product Not Found'),
          ],
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text('No product found for barcode / SKU:'),
            const SizedBox(height: 8),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
              decoration: BoxDecoration(
                color: AppColors.warningBg,
                borderRadius: BorderRadius.circular(8),
                border: Border.all(
                  color: AppColors.warning.withValues(alpha: 0.3),
                ),
              ),
              child: Text(
                code,
                style: const TextStyle(
                  fontWeight: FontWeight.bold,
                  fontFamily: 'monospace',
                ),
              ),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Close'),
          ),
          ElevatedButton.icon(
            icon: const Icon(Icons.add_circle_outline),
            label: const Text('Add New Product'),
            onPressed: () {
              Navigator.pop(ctx);
              Navigator.pushNamed(context, AppRoutes.products);
            },
          ),
        ],
      ),
    );
  }

  void _openCheckoutDialog() {
    final saleProvider = Provider.of<SaleProvider>(context, listen: false);
    if (saleProvider.cartItems.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Cart is empty! Add products first.'),
          backgroundColor: AppColors.danger,
        ),
      );
      return;
    }

    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => CheckoutDialog(preSelectedCustomer: _selectedCustomer),
    ).then((completed) {
      if (!mounted) return;
      Provider.of<CustomerProvider>(context, listen: false).loadCustomers();
      if (completed == true) {
        setState(() => _selectedCustomer = null);
      }
    });
  }

  void _openMobileCartSheet() {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (sheetCtx) => DraggableScrollableSheet(
        expand: false,
        initialChildSize: 0.85,
        minChildSize: 0.5,
        maxChildSize: 0.95,
        builder: (_, scrollController) => Padding(
          padding: const EdgeInsets.fromLTRB(12, 10, 12, 12),
          child: Column(
            children: [
              Container(
                width: 40,
                height: 4,
                margin: const EdgeInsets.only(bottom: 8),
                decoration: BoxDecoration(
                  color: Colors.grey.shade400,
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
              Expanded(
                child: _buildCartPanel(
                  sheetCtx,
                  onCheckoutPressed: () {
                    Navigator.pop(sheetCtx);
                    _openCheckoutDialog();
                  },
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  void _openSaleDetails(SaleModel sale) {
    Navigator.push(
      context,
      MaterialPageRoute(builder: (_) => SaleDetailsScreen(sale: sale)),
    ).then((_) {
      if (mounted) {
        Provider.of<SaleProvider>(context, listen: false).loadSales(
          query: _searchHistoryController.text,
          statusFilter: _historyStatusFilter,
          startDate: _historyStartDate,
          endDate: _historyEndDate,
        );
      }
    });
  }

  Future<void> _quickPrintSale(SaleModel sale, String format) async {
    final settings = Provider.of<SettingsProvider>(context, listen: false);
    final pdfBytes = await InvoicePdfService.generateInvoicePdf(
      sale: sale,
      business: BusinessProfileInfo(
        name: settings.businessName,
        email: settings.businessEmail,
        phone: settings.businessPhone,
        address: settings.businessAddress,
        gstin: settings.businessGst,
      ),
      currencySymbol: settings.currencySymbol,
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
      name: 'Invoice_${sale.invoiceNumber}.pdf',
    );
  }

  void _confirmCancelSale(SaleModel sale) {
    showDialog(
      context: context,
      builder: (dialogContext) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        title: const Text('Cancel Sale'),
        content: Text(
          'Cancel invoice #${sale.invoiceNumber}?\n\n'
          'Stock will be restored and ledger entries reversed.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext),
            child: const Text('No'),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(backgroundColor: AppColors.danger),
            onPressed: () async {
              Navigator.pop(dialogContext);
              if (!mounted) return;
              final auth = Provider.of<AuthProvider>(context, listen: false);
              final productProvider =
                  Provider.of<ProductProvider>(context, listen: false);
              final saleProvider =
                  Provider.of<SaleProvider>(context, listen: false);
              final inventoryProvider =
                  Provider.of<InventoryProvider>(context, listen: false);

              final success = await saleProvider.cancelSale(
                sale.id!,
                auth.currentUser?.id ?? 1,
              );
              if (!mounted) return;
              if (success) {
                productProvider.loadProducts();
                Provider.of<CustomerProvider>(context, listen: false)
                    .loadCustomers();
                inventoryProvider.loadTransactions();
                inventoryProvider.loadReorderSuggestions();
                ScaffoldMessenger.of(context).showSnackBar(
                  const SnackBar(
                    content: Text('Sale cancelled and stock restored'),
                    backgroundColor: AppColors.success,
                  ),
                );
              } else {
                ScaffoldMessenger.of(context).showSnackBar(
                  SnackBar(
                    content: Text(
                      saleProvider.errorMessage ?? 'Cancellation failed',
                    ),
                    backgroundColor: AppColors.danger,
                  ),
                );
              }
            },
            child: const Text(
              'Cancel Sale',
              style: TextStyle(color: Colors.white),
            ),
          ),
        ],
      ),
    );
  }

  void _showAddCustomerDialog() {
    final nameCtrl = TextEditingController();
    final phoneCtrl = TextEditingController();
    final emailCtrl = TextEditingController();
    final formKey = GlobalKey<FormState>();

    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        title: const Text('Add New Customer'),
        content: Form(
          key: formKey,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextFormField(
                controller: nameCtrl,
                decoration: InputDecoration(
                  labelText: 'Customer Name *',
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(10),
                  ),
                ),
                validator: (v) =>
                    v == null || v.trim().isEmpty ? 'Name required' : null,
              ),
              const SizedBox(height: 10),
              TextFormField(
                controller: phoneCtrl,
                decoration: InputDecoration(
                  labelText: 'Phone',
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(10),
                  ),
                ),
                keyboardType: TextInputType.phone,
              ),
              const SizedBox(height: 10),
              TextFormField(
                controller: emailCtrl,
                decoration: InputDecoration(
                  labelText: 'Email',
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(10),
                  ),
                ),
                keyboardType: TextInputType.emailAddress,
              ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Cancel'),
          ),
          ElevatedButton(
            onPressed: () async {
              if (!formKey.currentState!.validate()) return;
              final now = DateTime.now().toIso8601String();
              final customer = CustomerModel(
                name: nameCtrl.text.trim(),
                phone: phoneCtrl.text.trim().isEmpty
                    ? null
                    : phoneCtrl.text.trim(),
                email: emailCtrl.text.trim().isEmpty
                    ? null
                    : emailCtrl.text.trim(),
                createdAt: now,
                updatedAt: now,
              );
              final customerProvider =
                  Provider.of<CustomerProvider>(ctx, listen: false);
              final success = await customerProvider.addCustomer(customer);
              if (success && ctx.mounted) {
                Navigator.pop(ctx);
                final added = customerProvider.customers
                    .where((c) => c.name == customer.name)
                    .firstOrNull;
                if (added != null && mounted) {
                  setState(() => _selectedCustomer = added);
                }
                if (mounted) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(
                      content: Text('Customer added'),
                      backgroundColor: AppColors.success,
                    ),
                  );
                }
              }
            },
            child: const Text('Add Customer'),
          ),
        ],
      ),
    );
  }

  void _showDiscountAndPromoDialog() {
    final saleProvider = Provider.of<SaleProvider>(context, listen: false);
    final discountProvider =
        Provider.of<DiscountProvider>(context, listen: false);
    final symbol =
        Provider.of<SettingsProvider>(context, listen: false).currencySymbol;

    String selectedType = saleProvider.discountType;
    final valCtrl = TextEditingController(
      text: saleProvider.discount > 0 ? saleProvider.discount.toString() : '',
    );

    final validPromos = discountProvider.discounts
        .where((d) => d.isCurrentlyValid())
        .toList();

    showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDlgState) => AlertDialog(
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
          title: const Row(
            children: [
              Icon(Icons.local_offer_outlined, color: AppColors.primary),
              SizedBox(width: 8),
              Expanded(
                child: Text(
                  'Cart Discount & Promos',
                  overflow: TextOverflow.ellipsis,
                ),
              ),
            ],
          ),
          content: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 440),
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      ChoiceChip(
                        label: Text('Fixed ($symbol)'),
                        selected: selectedType == 'Fixed',
                        onSelected: (_) =>
                            setDlgState(() => selectedType = 'Fixed'),
                      ),
                      ChoiceChip(
                        label: const Text('Percentage (%)'),
                        selected: selectedType == 'Percentage',
                        onSelected: (_) =>
                            setDlgState(() => selectedType = 'Percentage'),
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  TextField(
                    controller: valCtrl,
                    keyboardType:
                        const TextInputType.numberWithOptions(decimal: true),
                    decoration: InputDecoration(
                      labelText: selectedType == 'Percentage'
                          ? 'Discount Percentage (%)'
                          : 'Discount Amount ($symbol)',
                      prefixIcon: Icon(
                        selectedType == 'Percentage'
                            ? Icons.percent
                            : Icons.discount_outlined,
                      ),
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(10),
                      ),
                    ),
                  ),
                  if (validPromos.isNotEmpty) ...[
                    const SizedBox(height: 16),
                    const Text(
                      'Active Promotions / Offers',
                      style:
                          TextStyle(fontWeight: FontWeight.bold, fontSize: 13),
                    ),
                    const SizedBox(height: 8),
                    ...validPromos.map((DiscountModel promo) {
                      final isApplied =
                          saleProvider.appliedPromotion?.id == promo.id;
                      final eligible =
                          saleProvider.subtotal >= promo.minPurchaseAmount;
                      return Card(
                        elevation: 0,
                        margin: const EdgeInsets.only(bottom: 6),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(10),
                          side: BorderSide(
                            color: isApplied
                                ? AppColors.success
                                : Colors.grey.withValues(alpha: 0.3),
                          ),
                        ),
                        child: ListTile(
                          dense: true,
                          title: Text(
                            promo.name,
                            style: const TextStyle(fontWeight: FontWeight.bold),
                          ),
                          subtitle: Text(
                            '${promo.discountType == "Percentage" ? "${promo.discountValue.toStringAsFixed(0)}% OFF" : "${Formatters.currency(promo.discountValue, symbol: symbol)} OFF"}'
                            ' • Min: ${Formatters.currency(promo.minPurchaseAmount, symbol: symbol)}',
                            style: const TextStyle(fontSize: 11.5),
                          ),
                          trailing: ElevatedButton(
                            style: ElevatedButton.styleFrom(
                              backgroundColor: isApplied
                                  ? AppColors.danger
                                  : (eligible ? AppColors.primary : Colors.grey),
                              foregroundColor: Colors.white,
                              visualDensity: VisualDensity.compact,
                            ),
                            onPressed: !eligible && !isApplied
                                ? null
                                : () {
                                    if (isApplied) {
                                      saleProvider.removePromotion();
                                    } else {
                                      saleProvider.applyPromotion(promo);
                                    }
                                    Navigator.pop(ctx);
                                  },
                            child: Text(isApplied ? 'Remove' : 'Apply'),
                          ),
                        ),
                      );
                    }),
                  ],
                ],
              ),
            ),
          ),
          actions: [
            if (saleProvider.discount > 0 ||
                saleProvider.appliedPromotion != null)
              TextButton(
                onPressed: () {
                  saleProvider.removePromotion();
                  Navigator.pop(ctx);
                },
                child: const Text(
                  'Clear Discount',
                  style: TextStyle(color: AppColors.danger),
                ),
              ),
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: const Text('Cancel'),
            ),
            ElevatedButton(
              style: ElevatedButton.styleFrom(
                backgroundColor: AppColors.primary,
                foregroundColor: Colors.white,
              ),
              onPressed: () async {
                final v = double.tryParse(valCtrl.text.trim()) ?? 0.0;
                final auth = Provider.of<AuthProvider>(context, listen: false);

                if (!auth.isAdmin && v > 0) {
                  final subtotal = saleProvider.subtotal;
                  final discountAmount = selectedType == 'Percentage'
                      ? (subtotal * (v / 100))
                      : v;
                  final discountPercent =
                      subtotal > 0 ? (discountAmount / subtotal) * 100 : 0.0;

                  if (discountPercent > 5.0 || (selectedType == 'Percentage' && v > 5.0)) {
                    final approved = await AdminPinDialog.requestApproval(
                      context,
                      title: 'Discount Cap Override',
                      reason:
                          'Staff discount cap is 5%. You are attempting to apply a ${discountPercent.toStringAsFixed(1)}% discount. Admin PIN approval is required.',
                    );

                    if (!approved) {
                      if (context.mounted) {
                        ScaffoldMessenger.of(context).showSnackBar(
                          const SnackBar(
                            content: Text(
                              'Discount > 5% rejected. Admin PIN approval required.',
                            ),
                            backgroundColor: AppColors.danger,
                          ),
                        );
                      }
                      return;
                    }

                    if (auth.currentUser != null) {
                      AuditService.logActivity(
                        staffId: auth.currentUser!.id!,
                        staffName: auth.currentUser!.name,
                        activityType: 'discount_applied',
                        details:
                            'Applied ${v}${selectedType == "Percentage" ? "%" : ""} cart discount (Approved by Admin PIN)',
                      );
                    }
                  } else {
                    if (auth.currentUser != null) {
                      AuditService.logActivity(
                        staffId: auth.currentUser!.id!,
                        staffName: auth.currentUser!.name,
                        activityType: 'discount_applied',
                        details:
                            'Applied ${v}${selectedType == "Percentage" ? "%" : ""} cart discount',
                      );
                    }
                  }
                }

                saleProvider.setDiscount(v, type: selectedType);
                if (ctx.mounted) Navigator.pop(ctx);
              },
              child: const Text('Apply'),
            ),
          ],
        ),
      ),
    );
  }

  void _showHoldCartDialog() {
    final saleProvider = Provider.of<SaleProvider>(context, listen: false);
    if (saleProvider.cartItems.isEmpty) return;

    final labelCtrl = TextEditingController(
      text: _selectedCustomer?.name ?? '',
    );

    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        title: const Row(
          children: [
            Icon(Icons.pause_circle_outline, color: AppColors.warning),
            SizedBox(width: 8),
            Text('Hold Current Bill'),
          ],
        ),
        content: TextField(
          controller: labelCtrl,
          decoration: InputDecoration(
            labelText: 'Reference / Customer Note (Optional)',
            hintText: 'e.g. Counter 2 / Ramesh',
            border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
          ),
          autofocus: true,
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Cancel'),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: AppColors.warning,
              foregroundColor: Colors.white,
            ),
            onPressed: () {
              saleProvider.holdCurrentCart(
                customerId: _selectedCustomer?.id,
                customerName: _selectedCustomer?.name,
                label: labelCtrl.text.trim(),
              );
              setState(() => _selectedCustomer = null);
              Navigator.pop(ctx);
              ScaffoldMessenger.of(context).showSnackBar(
                const SnackBar(
                  content: Text('Bill put on hold! Resume anytime from Held Bills.'),
                  backgroundColor: AppColors.info,
                ),
              );
            },
            child: const Text('Hold Bill'),
          ),
        ],
      ),
    );
  }

  void _showHeldCartsDialog() {
    final symbol =
        Provider.of<SettingsProvider>(context, listen: false).currencySymbol;
    final customerProvider =
        Provider.of<CustomerProvider>(context, listen: false);

    showDialog(
      context: context,
      builder: (ctx) => Consumer<SaleProvider>(
        builder: (ctx, sp, _) => AlertDialog(
          shape:
              RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
          title: Row(
            children: [
              const Icon(Icons.pause_presentation, color: AppColors.primary),
              const SizedBox(width: 8),
              Text('Held Bills (${sp.heldCarts.length})'),
            ],
          ),
          content: SizedBox(
            width: 460,
            child: sp.heldCarts.isEmpty
                ? const Padding(
                    padding: EdgeInsets.all(24),
                    child: Text(
                      'No bills on hold.',
                      textAlign: TextAlign.center,
                      style: TextStyle(color: Colors.grey),
                    ),
                  )
                : ListView.separated(
                    shrinkWrap: true,
                    itemCount: sp.heldCarts.length,
                    separatorBuilder: (_, __) => const Divider(height: 1),
                    itemBuilder: (_, idx) {
                      final h = sp.heldCarts[idx];
                      final timeStr =
                          '${h.heldAt.hour.toString().padLeft(2, '0')}:${h.heldAt.minute.toString().padLeft(2, '0')}';
                      return ListTile(
                        title: Text(
                          h.label,
                          style: const TextStyle(fontWeight: FontWeight.bold),
                        ),
                        subtitle: Text(
                          '${h.items.length} items • ${Formatters.currency(h.estimatedTotal, symbol: symbol)} • $timeStr',
                          style: const TextStyle(fontSize: 12),
                        ),
                        trailing: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            IconButton(
                              icon: const Icon(
                                Icons.delete_outline,
                                color: AppColors.danger,
                                size: 20,
                              ),
                              onPressed: () => sp.deleteHeldCart(h.id),
                            ),
                            ElevatedButton(
                              style: ElevatedButton.styleFrom(
                                backgroundColor: AppColors.primary,
                                foregroundColor: Colors.white,
                                visualDensity: VisualDensity.compact,
                              ),
                              onPressed: () {
                                final resumed = sp.resumeHeldCart(h.id);
                                if (resumed != null && mounted) {
                                  final matchedCust = resumed.customerId != null
                                      ? customerProvider.customers
                                          .where((c) =>
                                              c.id == resumed.customerId)
                                          .firstOrNull
                                      : null;
                                  setState(
                                      () => _selectedCustomer = matchedCust);
                                }
                                Navigator.pop(ctx);
                              },
                              child: const Text('Resume'),
                            ),
                          ],
                        ),
                      );
                    },
                  ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: const Text('Close'),
            ),
          ],
        ),
      ),
    );
  }

  void _applyQuickDateRange(String range) {
    final saleProvider = Provider.of<SaleProvider>(context, listen: false);
    final now = DateTime.now();
    String start = '';
    String end = '';

    if (range == 'today') {
      final today = Formatters.dateIso(now);
      start = today;
      end = today;
    } else if (range == '7d') {
      start = Formatters.dateIso(now.subtract(const Duration(days: 6)));
      end = Formatters.dateIso(now);
    } else if (range == '30d') {
      start = Formatters.dateIso(now.subtract(const Duration(days: 29)));
      end = Formatters.dateIso(now);
    }

    setState(() {
      _quickDateRange = range;
      _historyStartDate = start;
      _historyEndDate = end;
      _historyStartDateController.text = start;
      _historyEndDateController.text = end;
    });

    saleProvider.loadSales(
      query: _searchHistoryController.text,
      statusFilter: _historyStatusFilter,
      startDate: _historyStartDate,
      endDate: _historyEndDate,
      pricingTypeFilter: _historyPricingFilter,
    );
  }

  @override
  Widget build(BuildContext context) {
    final isMobile = Responsive.isMobile(context);
    final theme = Theme.of(context);

    return AppLayout(
      currentRoute: AppRoutes.sales,
      title: 'Sales & Point of Sale (POS)',
      body: RefreshIndicator(
        onRefresh: () async {
          await Provider.of<SaleProvider>(context, listen: false).loadSales();
          await Provider.of<ProductProvider>(context, listen: false).loadProducts();
          await Provider.of<CustomerProvider>(context, listen: false).loadCustomers();
        },
        child: Column(
          children: [
            Container(
            decoration: BoxDecoration(
              color: theme.cardColor,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(
                color: theme.dividerColor.withValues(alpha: 0.35),
              ),
            ),
            child: TabBar(
              controller: _tabController,
              labelColor: AppColors.primary,
              unselectedLabelColor: AppColors.textSecondary,
              indicatorColor: AppColors.primary,
              indicatorWeight: 2.5,
              dividerColor: Colors.transparent,
              tabs: const [
                Tab(
                  icon: Icon(Icons.point_of_sale, size: 19),
                  text: 'POS Terminal',
                ),
                Tab(
                  icon: Icon(Icons.history, size: 19),
                  text: 'Sales History',
                ),
              ],
            ),
          ),
          const SizedBox(height: 12),
          Expanded(
            child: TabBarView(
              controller: _tabController,
              children: [
                isMobile ? _buildMobilePOS(context) : _buildDesktopPOS(context),
                _buildSalesHistory(context),
              ],
            ),
          ),
        ],
      ),
      ),
    );
  }

  Widget _buildDesktopPOS(BuildContext context) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Expanded(flex: 3, child: _buildProductPanel(context)),
        const SizedBox(width: 14),
        Expanded(flex: 2, child: _buildCartPanel(context)),
      ],
    );
  }

  Widget _buildMobilePOS(BuildContext context) {
    final settings = Provider.of<SettingsProvider>(context);
    final symbol = settings.currencySymbol;
    return Stack(
      children: [
        _buildProductPanel(context),
        Positioned(
          bottom: 12,
          left: 12,
          right: 12,
          child: Consumer<SaleProvider>(
            builder: (_, sp, __) {
              if (sp.cartItems.isEmpty && sp.heldCarts.isEmpty) {
                return const SizedBox.shrink();
              }
              return Material(
                elevation: 6,
                borderRadius: BorderRadius.circular(14),
                color: sp.cartItems.isEmpty
                    ? AppColors.primary
                    : AppColors.success,
                child: InkWell(
                  borderRadius: BorderRadius.circular(14),
                  onTap: sp.cartItems.isEmpty
                      ? _showHeldCartsDialog
                      : _openMobileCartSheet,
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 14,
                      vertical: 12,
                    ),
                    child: Row(
                      children: [
                        const Icon(Icons.shopping_cart, color: Colors.white),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Text(
                                sp.cartItems.isEmpty
                                    ? '${sp.heldCarts.length} Held Bill(s)'
                                    : '${sp.cartItems.length} Items (${Formatters.number(sp.totalCartQuantity)} qty)',
                                style: const TextStyle(
                                  color: Colors.white,
                                  fontWeight: FontWeight.bold,
                                  fontSize: 13.5,
                                ),
                              ),
                              if (sp.cartItems.isNotEmpty)
                                Text(
                                  'Tap to review cart & checkout',
                                  style: TextStyle(
                                    color: Colors.white.withValues(alpha: 0.85),
                                    fontSize: 11,
                                  ),
                                ),
                            ],
                          ),
                        ),
                        if (sp.cartItems.isNotEmpty)
                          Text(
                            Formatters.currency(sp.grandTotal, symbol: symbol),
                            style: const TextStyle(
                              color: Colors.white,
                              fontWeight: FontWeight.bold,
                              fontSize: 16,
                            ),
                          ),
                        const SizedBox(width: 6),
                        const Icon(
                          Icons.chevron_right,
                          color: Colors.white,
                        ),
                      ],
                    ),
                  ),
                ),
              );
            },
          ),
        ),
      ],
    );
  }

  Widget _buildProductPanel(BuildContext context) {
    final productProvider = Provider.of<ProductProvider>(context);
    final categoryProvider = Provider.of<CategoryProvider>(context);
    final settings = Provider.of<SettingsProvider>(context);
    final symbol = settings.currencySymbol;
    final theme = Theme.of(context);

    final filteredProducts = productProvider.products.where((p) {
      if (_selectedCategoryId != null && p.categoryId != _selectedCategoryId) {
        return false;
      }
      if (_inStockOnly && p.isOutOfStock) {
        return false;
      }
      return true;
    }).toList();

    return Card(
      elevation: 0,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(14),
        side: BorderSide(color: theme.dividerColor.withValues(alpha: 0.35)),
      ),
      child: Padding(
        padding: const EdgeInsets.all(14.0),
        child: Column(
          children: [
            // Search + Barcode Row
            Row(
              children: [
                Expanded(
                  flex: 2,
                  child: TextField(
                    controller: _searchProductController,
                    decoration: InputDecoration(
                      hintText: 'Search name, SKU, brand…',
                      prefixIcon: const Icon(Icons.search),
                      suffixIcon: _searchProductController.text.isNotEmpty
                          ? IconButton(
                              icon: const Icon(Icons.clear, size: 18),
                              onPressed: () {
                                _searchProductController.clear();
                                productProvider.setSearchQuery('');
                              },
                            )
                          : null,
                      isDense: true,
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(10),
                      ),
                      contentPadding: const EdgeInsets.symmetric(
                        vertical: 11,
                        horizontal: 12,
                      ),
                    ),
                    onChanged: (val) => productProvider.setSearchQuery(val),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  flex: 2,
                  child: KeyboardListener(
                    focusNode: _barcodeKeyListenerFocusNode,
                    onKeyEvent: (event) {
                      if (event is KeyDownEvent &&
                          event.logicalKey == LogicalKeyboardKey.enter) {
                        _onBarcodeSubmitted(_barcodeController.text);
                      }
                    },
                    child: TextField(
                      controller: _barcodeController,
                      focusNode: _barcodeFocusNode,
                      decoration: InputDecoration(
                        hintText: 'Scan barcode / SKU + Enter',
                        prefixIcon: const Icon(
                          Icons.qr_code_scanner,
                          color: AppColors.primary,
                        ),
                        isDense: true,
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(10),
                        ),
                        contentPadding: const EdgeInsets.symmetric(
                          vertical: 11,
                          horizontal: 12,
                        ),
                      ),
                      onSubmitted: _onBarcodeSubmitted,
                      textInputAction: TextInputAction.search,
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                Tooltip(
                  message: 'Camera Scanner (POS Mode)',
                  child: IconButton.filled(
                    style: IconButton.styleFrom(
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(10),
                      ),
                    ),
                    icon: const Icon(Icons.camera_alt),
                    onPressed: _openCameraScanner,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),

            // Category Filter Chips + In Stock + Grid/List Toggle
            Row(
              children: [
                Expanded(
                  child: SizedBox(
                    height: 34,
                    child: ListView(
                      scrollDirection: Axis.horizontal,
                      children: [
                        Padding(
                          padding: const EdgeInsets.only(right: 6),
                          child: FilterChip(
                            label: const Text('All', style: TextStyle(fontSize: 12)),
                            selected: _selectedCategoryId == null,
                            visualDensity: VisualDensity.compact,
                            onSelected: (_) =>
                                setState(() => _selectedCategoryId = null),
                          ),
                        ),
                        ...categoryProvider.categories.map(
                          (cat) => Padding(
                            padding: const EdgeInsets.only(right: 6),
                            child: FilterChip(
                              label: Text(
                                cat.name,
                                style: const TextStyle(fontSize: 12),
                              ),
                              selected: _selectedCategoryId == cat.id,
                              visualDensity: VisualDensity.compact,
                              onSelected: (_) => setState(() {
                                _selectedCategoryId =
                                    _selectedCategoryId == cat.id ? null : cat.id;
                              }),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(width: 6),
                FilterChip(
                  label: const Text('In Stock', style: TextStyle(fontSize: 11.5)),
                  selected: _inStockOnly,
                  visualDensity: VisualDensity.compact,
                  onSelected: (v) => setState(() => _inStockOnly = v),
                ),
                const SizedBox(width: 4),
                IconButton(
                  tooltip: _isGridView ? 'List View' : 'Grid View',
                  visualDensity: VisualDensity.compact,
                  icon: Icon(
                    _isGridView ? Icons.view_list_rounded : Icons.grid_view_rounded,
                    color: AppColors.primary,
                  ),
                  onPressed: () => setState(() => _isGridView = !_isGridView),
                ),
              ],
            ),
            const SizedBox(height: 10),

            Expanded(
              child: productProvider.isLoading
                  ? const Center(child: CircularProgressIndicator())
                  : filteredProducts.isEmpty
                      ? _buildEmptyProducts()
                      : (_isGridView
                          ? _buildProductGrid(filteredProducts, symbol)
                          : _buildProductList(filteredProducts, symbol)),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildEmptyProducts() {
    return const Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(
            Icons.inventory_2_outlined,
            size: 56,
            color: AppColors.textMuted,
          ),
          SizedBox(height: 10),
          Text(
            'No products found',
            style: TextStyle(
              color: AppColors.textSecondary,
              fontWeight: FontWeight.w600,
              fontSize: 15,
            ),
          ),
          SizedBox(height: 4),
          Text(
            'Try a different search term or category filter.',
            style: TextStyle(fontSize: 12.5, color: AppColors.textMuted),
          ),
        ],
      ),
    );
  }

  Widget _productThumb(String? imagePath, {double size = 52}) {
    final effectiveImage =
        (imagePath != null && imagePath.trim().isNotEmpty)
            ? imagePath.trim()
            : null;
    return ClipRRect(
      borderRadius: BorderRadius.circular(10),
      child: SizedBox(
        width: size,
        height: size,
        child: effectiveImage != null
            ? (effectiveImage.startsWith('http')
                ? Image.network(
                    effectiveImage,
                    fit: BoxFit.cover,
                    errorBuilder: (_, __, ___) => Container(
                      color: AppColors.primary.withValues(alpha: 0.08),
                      child: const Icon(
                        Icons.inventory_2,
                        size: 24,
                        color: AppColors.primary,
                      ),
                    ),
                  )
                : (File(effectiveImage).existsSync()
                    ? Image.file(File(effectiveImage), fit: BoxFit.cover)
                    : Container(
                        color: AppColors.primary.withValues(alpha: 0.08),
                        child: const Icon(
                          Icons.inventory_2,
                          size: 24,
                          color: AppColors.primary,
                        ),
                      )))
            : Container(
                color: AppColors.primary.withValues(alpha: 0.08),
                child: const Icon(
                  Icons.inventory_2,
                  size: 24,
                  color: AppColors.primary,
                ),
              ),
      ),
    );
  }

  Widget _buildProductGrid(List<ProductModel> products, String symbol) {
    final saleProvider = Provider.of<SaleProvider>(context);
    final theme = Theme.of(context);

    return LayoutBuilder(
      builder: (context, constraints) {
        final cols = constraints.maxWidth > 720
            ? 4
            : constraints.maxWidth > 480
                ? 3
                : 2;
        return GridView.builder(
          padding: const EdgeInsets.only(bottom: 84),
          gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
            crossAxisCount: cols,
            crossAxisSpacing: 10,
            mainAxisSpacing: 10,
            childAspectRatio: 0.88,
          ),
          itemCount: products.length,
          itemBuilder: (context, index) {
            final p = products[index];
            final isOos = p.isOutOfStock;
            final isLow = p.isLowStock;
            final cartItem = saleProvider.cartItems
                .where((item) => item.product.id == p.id)
                .firstOrNull;
            final inCart = cartItem != null && cartItem.quantity > 0;
            final cartQty = cartItem?.quantity ?? 0.0;
            final activePrice = saleProvider.isWholesale && p.wholesalePrice > 0
                ? p.wholesalePrice
                : p.sellingPrice;
            final stockCol = isOos
                ? AppColors.danger
                : (isLow ? AppColors.warning : AppColors.success);

            return Material(
              borderRadius: BorderRadius.circular(12),
              color: isOos
                  ? theme.disabledColor.withValues(alpha: 0.08)
                  : theme.cardColor,
              child: InkWell(
                borderRadius: BorderRadius.circular(12),
                onTap: isOos ? null : () => saleProvider.addToCart(p),
                child: Container(
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(
                      color: inCart
                          ? AppColors.primary
                          : theme.dividerColor.withValues(alpha: 0.35),
                      width: inCart ? 1.8 : 1,
                    ),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          _productThumb(p.imagePath, size: 46),
                          const Spacer(),
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 6,
                              vertical: 2,
                            ),
                            decoration: BoxDecoration(
                              color: stockCol.withValues(alpha: 0.14),
                              borderRadius: BorderRadius.circular(8),
                            ),
                            child: Text(
                              isOos
                                  ? 'OOS'
                                  : '${Formatters.number(p.currentStock)} ${p.unit}',
                              style: TextStyle(
                                fontSize: 10.5,
                                fontWeight: FontWeight.bold,
                                color: stockCol,
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 8),
                      Text(
                        p.name,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontWeight: FontWeight.bold,
                          fontSize: 13,
                          color: isOos ? AppColors.textMuted : null,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        p.sku,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: 10.5,
                          color: AppColors.textMuted,
                        ),
                      ),
                      const Spacer(),
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Text(
                            Formatters.currency(activePrice, symbol: symbol),
                            style: const TextStyle(
                              fontWeight: FontWeight.bold,
                              color: AppColors.primary,
                              fontSize: 13.5,
                            ),
                          ),
                          if (inCart)
                            InkWell(
                              onTap: () => _showEditQtyDialog(context, cartItem),
                              borderRadius: BorderRadius.circular(10),
                              child: Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 7,
                                  vertical: 3,
                                ),
                                decoration: BoxDecoration(
                                  color: AppColors.primary,
                                  borderRadius: BorderRadius.circular(10),
                                ),
                                child: Text(
                                  'x${Formatters.number(cartQty)}',
                                  style: const TextStyle(
                                    color: Colors.white,
                                    fontWeight: FontWeight.bold,
                                    fontSize: 11,
                                  ),
                                ),
                              ),
                            )
                          else
                            Icon(
                              Icons.add_circle,
                              color: isOos ? Colors.grey : AppColors.primary,
                              size: 22,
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
      },
    );
  }

  Widget _buildProductList(List<ProductModel> products, String symbol) {
    final saleProvider = Provider.of<SaleProvider>(context);
    final theme = Theme.of(context);

    return ListView.separated(
      padding: const EdgeInsets.only(bottom: 84),
      itemCount: products.length,
      separatorBuilder: (_, __) => const SizedBox(height: 8),
      itemBuilder: (context, index) {
        final p = products[index];
        final isOos = p.isOutOfStock;
        final isLow = p.isLowStock;

        final cartItem = saleProvider.cartItems
            .where((item) => item.product.id == p.id)
            .firstOrNull;
        final inCart = cartItem != null && cartItem.quantity > 0;
        final cartQty = cartItem?.quantity ?? 0.0;
        final activePrice = saleProvider.isWholesale && p.wholesalePrice > 0
            ? p.wholesalePrice
            : p.sellingPrice;

        return Material(
          borderRadius: BorderRadius.circular(12),
          color: isOos
              ? theme.disabledColor.withValues(alpha: 0.08)
              : theme.cardColor,
          child: InkWell(
            borderRadius: BorderRadius.circular(12),
            onTap: isOos ? null : () => saleProvider.addToCart(p),
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(12),
                border: Border.all(
                  color: inCart
                      ? AppColors.primary
                      : theme.dividerColor.withValues(alpha: 0.35),
                  width: inCart ? 1.6 : 1,
                ),
              ),
              child: Row(
                children: [
                  _productThumb(p.imagePath),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          p.name,
                          style: TextStyle(
                            fontWeight: FontWeight.bold,
                            fontSize: 14,
                            color: isOos ? AppColors.textMuted : null,
                          ),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                        const SizedBox(height: 4),
                        Wrap(
                          spacing: 8,
                          runSpacing: 4,
                          crossAxisAlignment: WrapCrossAlignment.center,
                          children: [
                            Text(
                              Formatters.currency(activePrice, symbol: symbol),
                              style: const TextStyle(
                                fontWeight: FontWeight.bold,
                                color: AppColors.primary,
                                fontSize: 13.5,
                              ),
                            ),
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 7,
                                vertical: 2,
                              ),
                              decoration: BoxDecoration(
                                color: (isOos
                                        ? AppColors.danger
                                        : (isLow
                                            ? AppColors.warning
                                            : AppColors.success))
                                    .withValues(alpha: 0.12),
                                borderRadius: BorderRadius.circular(12),
                              ),
                              child: Text(
                                isOos
                                    ? 'Out of Stock'
                                    : 'Stock: ${Formatters.number(p.currentStock)} ${p.unit}',
                                style: TextStyle(
                                  fontSize: 11,
                                  fontWeight: FontWeight.w600,
                                  color: isOos
                                      ? AppColors.danger
                                      : (isLow
                                          ? AppColors.warning
                                          : AppColors.success),
                                ),
                              ),
                            ),
                            if (p.gstRate > 0)
                              Text(
                                'GST ${p.gstRate.toStringAsFixed(0)}%',
                                style: const TextStyle(
                                  fontSize: 11,
                                  color: AppColors.info,
                                ),
                              ),
                            if (p.brand != null && p.brand!.isNotEmpty)
                              Text(
                                p.brand!,
                                style: const TextStyle(
                                  fontSize: 11,
                                  color: Colors.grey,
                                ),
                              ),
                          ],
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 10),
                  if (inCart)
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 6,
                        vertical: 4,
                      ),
                      decoration: BoxDecoration(
                        color: AppColors.primary.withValues(alpha: 0.08),
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(
                          color: AppColors.primary.withValues(alpha: 0.25),
                        ),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          InkWell(
                            onTap: () => saleProvider.updateCartQuantity(
                              p.id!,
                              cartQty - 1,
                            ),
                            child: Container(
                              padding: const EdgeInsets.all(5),
                              decoration: BoxDecoration(
                                color: theme.cardColor,
                                borderRadius: BorderRadius.circular(6),
                              ),
                              child: const Icon(
                                Icons.remove,
                                size: 15,
                                color: AppColors.primary,
                              ),
                            ),
                          ),
                          InkWell(
                            onTap: () => _showEditQtyDialog(context, cartItem),
                            borderRadius: BorderRadius.circular(6),
                            child: Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 10,
                                vertical: 3,
                              ),
                              decoration: BoxDecoration(
                                border: Border.all(
                                  color: AppColors.primary.withValues(alpha: 0.35),
                                ),
                                borderRadius: BorderRadius.circular(6),
                              ),
                              child: Text(
                                Formatters.number(cartQty),
                                style: const TextStyle(
                                  fontWeight: FontWeight.bold,
                                  fontSize: 13.5,
                                  color: AppColors.primary,
                                ),
                              ),
                            ),
                          ),
                          InkWell(
                            onTap: () => saleProvider.addToCart(p),
                            child: Container(
                              padding: const EdgeInsets.all(5),
                              decoration: BoxDecoration(
                                color: AppColors.primary,
                                borderRadius: BorderRadius.circular(6),
                              ),
                              child: const Icon(
                                Icons.add,
                                size: 15,
                                color: Colors.white,
                              ),
                            ),
                          ),
                          const SizedBox(width: 6),
                          InkWell(
                            onTap: () => saleProvider.removeFromCart(p.id!),
                            child: Container(
                              padding: const EdgeInsets.all(5),
                              decoration: BoxDecoration(
                                color: AppColors.danger.withValues(alpha: 0.14),
                                borderRadius: BorderRadius.circular(6),
                              ),
                              child: const Icon(
                                Icons.delete_outline,
                                size: 15,
                                color: AppColors.danger,
                              ),
                            ),
                          ),
                        ],
                      ),
                    )
                  else
                    ElevatedButton.icon(
                      style: ElevatedButton.styleFrom(
                        backgroundColor: isOos ? Colors.grey : AppColors.primary,
                        foregroundColor: Colors.white,
                        padding: const EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 9,
                        ),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(8),
                        ),
                      ),
                      icon: const Icon(Icons.add_shopping_cart, size: 15),
                      label: Text(
                        isOos ? 'OOS' : 'Add',
                        style: const TextStyle(
                          fontSize: 12.5,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      onPressed: isOos ? null : () => saleProvider.addToCart(p),
                    ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }

  Widget _buildCartPanel(
    BuildContext context, {
    VoidCallback? onCheckoutPressed,
  }) {
    final saleProvider = Provider.of<SaleProvider>(context);
    final customerProvider = Provider.of<CustomerProvider>(context);
    final settings = Provider.of<SettingsProvider>(context);
    final symbol = settings.currencySymbol;
    final theme = Theme.of(context);

    return Card(
      elevation: 0,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(14),
        side: BorderSide(color: theme.dividerColor.withValues(alpha: 0.35)),
      ),
      child: Padding(
        padding: const EdgeInsets.all(14.0),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Header Row: Order Cart + Hold/Resume + Retail/Wholesale + Clear
            Row(
              children: [
                const Text(
                  'Order Cart',
                  style: TextStyle(fontSize: 16.5, fontWeight: FontWeight.bold),
                ),
                const SizedBox(width: 6),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                  decoration: BoxDecoration(
                    color: AppColors.primary.withValues(alpha: 0.1),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Text(
                    '${saleProvider.cartItems.length}',
                    style: const TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.bold,
                      color: AppColors.primary,
                    ),
                  ),
                ),
                const Spacer(),
                if (saleProvider.heldCarts.isNotEmpty)
                  TextButton.icon(
                    style: TextButton.styleFrom(
                      visualDensity: VisualDensity.compact,
                    ),
                    icon: const Icon(Icons.play_circle_outline, size: 17),
                    label: Text('Held (${saleProvider.heldCarts.length})'),
                    onPressed: _showHeldCartsDialog,
                  ),
                if (saleProvider.cartItems.isNotEmpty) ...[
                  IconButton(
                    tooltip: 'Hold Bill',
                    visualDensity: VisualDensity.compact,
                    icon: const Icon(
                      Icons.pause_circle_outline,
                      color: AppColors.warning,
                      size: 20,
                    ),
                    onPressed: _showHoldCartDialog,
                  ),
                  IconButton(
                    tooltip: 'Clear Cart',
                    visualDensity: VisualDensity.compact,
                    icon: const Icon(
                      Icons.delete_sweep,
                      color: AppColors.danger,
                      size: 20,
                    ),
                    onPressed: () {
                      showDialog(
                        context: context,
                        builder: (ctx) => AlertDialog(
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(16),
                          ),
                          title: const Text('Clear Cart'),
                          content: const Text('Remove all items from the cart?'),
                          actions: [
                            TextButton(
                              onPressed: () => Navigator.pop(ctx),
                              child: const Text('No'),
                            ),
                            ElevatedButton(
                              style: ElevatedButton.styleFrom(
                                backgroundColor: AppColors.danger,
                              ),
                              onPressed: () {
                                Navigator.pop(ctx);
                                saleProvider.clearCart();
                              },
                              child: const Text(
                                'Clear',
                                style: TextStyle(color: Colors.white),
                              ),
                            ),
                          ],
                        ),
                      );
                    },
                  ),
                ],
              ],
            ),
            const SizedBox(height: 8),

            // Retail / Wholesale Quick Switch + Discount Button
            Row(
              children: [
                ToggleButtons(
                  borderRadius: BorderRadius.circular(8),
                  selectedColor: Colors.white,
                  fillColor: AppColors.primary,
                  constraints: const BoxConstraints(minHeight: 30, minWidth: 74),
                  isSelected: [
                    !saleProvider.isWholesale,
                    saleProvider.isWholesale,
                  ],
                  onPressed: (idx) => saleProvider.setWholesaleMode(idx == 1),
                  children: const [
                    Padding(
                      padding: EdgeInsets.symmetric(horizontal: 8),
                      child: Text(
                        'Retail',
                        style: TextStyle(
                          fontSize: 11.5,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ),
                    Padding(
                      padding: EdgeInsets.symmetric(horizontal: 8),
                      child: Text(
                        'Wholesale',
                        style: TextStyle(
                          fontSize: 11.5,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ),
                  ],
                ),
                const Spacer(),
                OutlinedButton.icon(
                  style: OutlinedButton.styleFrom(
                    visualDensity: VisualDensity.compact,
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 6,
                    ),
                    foregroundColor: saleProvider.calculatedDiscount > 0
                        ? AppColors.success
                        : AppColors.primary,
                  ),
                  icon: const Icon(Icons.local_offer_outlined, size: 15),
                  label: Text(
                    saleProvider.calculatedDiscount > 0
                        ? 'Disc: -${Formatters.currency(saleProvider.calculatedDiscount, symbol: symbol)}'
                        : 'Discount / Promo',
                    style: const TextStyle(
                      fontSize: 11.5,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  onPressed: _showDiscountAndPromoDialog,
                ),
              ],
            ),
            const SizedBox(height: 10),

            // Customer Selector
            Row(
              children: [
                Expanded(
                  child: DropdownButtonFormField<CustomerModel?>(
                    initialValue: _selectedCustomer,
                    decoration: InputDecoration(
                      labelText: 'Customer (Optional)',
                      isDense: true,
                      prefixIcon: const Icon(Icons.person_outline, size: 18),
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(10),
                      ),
                    ),
                    isExpanded: true,
                    items: [
                      const DropdownMenuItem(
                        value: null,
                        child: Text('Walk-In Customer'),
                      ),
                      ...customerProvider.customers.map(
                        (c) => DropdownMenuItem(
                          value: c,
                          child: Text(
                            '${c.name}${c.phone != null ? " (${c.phone})" : ""}',
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                      ),
                    ],
                    onChanged: (val) => setState(() => _selectedCustomer = val),
                  ),
                ),
                const SizedBox(width: 6),
                Tooltip(
                  message: 'Add New Customer',
                  child: IconButton(
                    style: IconButton.styleFrom(
                      backgroundColor: AppColors.primary.withValues(alpha: 0.08),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(10),
                      ),
                    ),
                    icon: const Icon(
                      Icons.person_add_alt,
                      color: AppColors.primary,
                    ),
                    onPressed: _showAddCustomerDialog,
                  ),
                ),
              ],
            ),
            if (_selectedCustomer != null && _selectedCustomer!.balance > 0)
              Padding(
                padding: const EdgeInsets.only(top: 8.0),
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 7,
                  ),
                  decoration: BoxDecoration(
                    color: AppColors.warningBg,
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(
                      color: AppColors.warning.withValues(alpha: 0.4),
                    ),
                  ),
                  child: Row(
                    children: [
                      const Icon(
                        Icons.warning_amber,
                        color: AppColors.warning,
                        size: 16,
                      ),
                      const SizedBox(width: 6),
                      Text(
                        'Credit Due: ${Formatters.currency(_selectedCustomer!.balance, symbol: symbol)}',
                        style: const TextStyle(
                          fontSize: 12,
                          color: AppColors.warning,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            const Divider(height: 16),

            // Cart Items List
            Expanded(
              child: saleProvider.cartItems.isEmpty
                  ? _buildEmptyCart()
                  : ListView.separated(
                      itemCount: saleProvider.cartItems.length,
                      separatorBuilder: (_, __) => const SizedBox(height: 8),
                      itemBuilder: (context, index) =>
                          _buildCartItem(context, index, symbol),
                    ),
            ),
            const Divider(height: 16),
            _buildTotalsSection(saleProvider, symbol),
            const SizedBox(height: 12),
            SizedBox(
              width: double.infinity,
              height: 48,
              child: ElevatedButton.icon(
                style: ElevatedButton.styleFrom(
                  backgroundColor: saleProvider.cartItems.isEmpty
                      ? Colors.grey
                      : AppColors.success,
                  foregroundColor: Colors.white,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(10),
                  ),
                ),
                icon: const Icon(Icons.check_circle_outline),
                label: Text(
                  saleProvider.cartItems.isEmpty
                      ? 'Cart is Empty'
                      : 'Checkout • ${Formatters.currency(saleProvider.grandTotal, symbol: symbol)}',
                  style: const TextStyle(
                    fontWeight: FontWeight.bold,
                    fontSize: 15,
                  ),
                ),
                onPressed: saleProvider.cartItems.isEmpty
                    ? null
                    : (onCheckoutPressed ?? _openCheckoutDialog),
              ),
            ),
            if (saleProvider.errorMessage != null)
              Padding(
                padding: const EdgeInsets.only(top: 8.0),
                child: Container(
                  padding: const EdgeInsets.all(8),
                  decoration: BoxDecoration(
                    color: AppColors.dangerBg,
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Row(
                    children: [
                      const Icon(
                        Icons.error_outline,
                        color: AppColors.danger,
                        size: 16,
                      ),
                      const SizedBox(width: 6),
                      Expanded(
                        child: Text(
                          saleProvider.errorMessage!,
                          style: const TextStyle(
                            color: AppColors.danger,
                            fontSize: 12,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }

  Widget _buildEmptyCart() {
    return const Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(
            Icons.shopping_cart_outlined,
            size: 52,
            color: AppColors.textMuted,
          ),
          SizedBox(height: 10),
          Text(
            'Cart is empty',
            style: TextStyle(
              color: AppColors.textSecondary,
              fontWeight: FontWeight.w600,
            ),
          ),
          SizedBox(height: 2),
          Text(
            'Tap a product or scan a barcode to add items.',
            style: TextStyle(fontSize: 11.5, color: AppColors.textMuted),
            textAlign: TextAlign.center,
          ),
        ],
      ),
    );
  }

  Widget _buildCartItem(BuildContext context, int index, String symbol) {
    final saleProvider = Provider.of<SaleProvider>(context, listen: false);
    final item = saleProvider.cartItems[index];

    return Container(
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: Colors.grey.withValues(alpha: 0.22)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  item.product.name,
                  style: const TextStyle(
                    fontWeight: FontWeight.bold,
                    fontSize: 13.5,
                  ),
                  overflow: TextOverflow.ellipsis,
                ),
                const SizedBox(height: 2),
                Text(
                  'SKU: ${item.product.sku} • ${item.product.unit}',
                  style: const TextStyle(
                    fontSize: 11,
                    color: AppColors.textSecondary,
                  ),
                ),
                Text(
                  'Stock: ${Formatters.number(item.product.currentStock)} ${item.product.unit}',
                  style: TextStyle(
                    fontSize: 10.5,
                    color: item.product.isLowStock
                        ? AppColors.warning
                        : AppColors.textMuted,
                  ),
                ),
                if (item.product.gstRate > 0)
                  Text(
                    'GST ${item.product.gstRate.toStringAsFixed(0)}%: +${Formatters.currency(item.gstAmount, symbol: symbol)}',
                    style: const TextStyle(fontSize: 10.5, color: AppColors.info),
                  ),
                if (item.itemDiscount > 0)
                  Text(
                    'Item Disc: -${Formatters.currency(item.itemDiscount, symbol: symbol)}/unit',
                    style: const TextStyle(
                      fontSize: 10.5,
                      color: AppColors.success,
                    ),
                  ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          Column(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              GestureDetector(
                onTap: () => _showEditPriceDialog(context, item, symbol),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      Formatters.currency(item.netUnitPrice, symbol: symbol),
                      style: const TextStyle(
                        fontSize: 12,
                        color: AppColors.textSecondary,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                    const SizedBox(width: 3),
                    const Icon(
                      Icons.edit_outlined,
                      size: 12,
                      color: AppColors.textMuted,
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 6),
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  SizedBox(
                    width: 26,
                    height: 26,
                    child: IconButton(
                      padding: EdgeInsets.zero,
                      icon: const Icon(Icons.remove_circle_outline, size: 20),
                      onPressed: () => saleProvider.updateCartQuantity(
                        item.product.id!,
                        item.quantity - 1,
                      ),
                    ),
                  ),
                  InkWell(
                    onTap: () => _showEditQtyDialog(context, item),
                    borderRadius: BorderRadius.circular(6),
                    child: Container(
                      constraints: const BoxConstraints(minWidth: 40),
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 4,
                      ),
                      decoration: BoxDecoration(
                        border: Border.all(
                          color: Colors.grey.withValues(alpha: 0.4),
                        ),
                        borderRadius: BorderRadius.circular(6),
                      ),
                      child: Text(
                        Formatters.number(item.quantity),
                        textAlign: TextAlign.center,
                        style: const TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ),
                  ),
                  SizedBox(
                    width: 26,
                    height: 26,
                    child: IconButton(
                      padding: EdgeInsets.zero,
                      icon: const Icon(Icons.add_circle_outline, size: 20),
                      onPressed: () => saleProvider.updateCartQuantity(
                        item.product.id!,
                        item.quantity + 1,
                      ),
                    ),
                  ),
                  SizedBox(
                    width: 26,
                    height: 26,
                    child: IconButton(
                      padding: EdgeInsets.zero,
                      icon: const Icon(
                        Icons.close,
                        color: AppColors.danger,
                        size: 18,
                      ),
                      onPressed: () =>
                          saleProvider.removeFromCart(item.product.id!),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 4),
              Text(
                Formatters.currency(item.totalPrice, symbol: symbol),
                style: const TextStyle(
                  fontWeight: FontWeight.bold,
                  color: AppColors.primary,
                  fontSize: 13.5,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }



  void _showEditQtyDialog(BuildContext context, CartItem item) {
    final ctrl = TextEditingController(text: Formatters.number(item.quantity));
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        title: Text('Quantity: ${item.product.name}'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Available Stock: ${Formatters.number(item.product.currentStock)} ${item.product.unit}',
              style: const TextStyle(fontSize: 12.5, color: AppColors.info),
            ),
            const SizedBox(height: 10),
            TextField(
              controller: ctrl,
              keyboardType:
                  const TextInputType.numberWithOptions(decimal: true),
              decoration: InputDecoration(
                labelText: 'Quantity (${item.product.unit})',
                border:
                    OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
              ),
              autofocus: true,
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Cancel'),
          ),
          ElevatedButton(
            onPressed: () {
              final q = double.tryParse(ctrl.text.trim()) ?? item.quantity;
              Provider.of<SaleProvider>(context, listen: false)
                  .updateCartQuantity(item.product.id!, q);
              Navigator.pop(ctx);
            },
            child: const Text('Update'),
          ),
        ],
      ),
    );
  }

  void _showEditPriceDialog(BuildContext context, CartItem item, String symbol) {
    final priceCtrl =
        TextEditingController(text: item.unitPrice.toStringAsFixed(2));
    final discCtrl =
        TextEditingController(text: item.itemDiscount.toStringAsFixed(2));
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        title: Text('Edit Price / Discount: ${item.product.name}'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              controller: priceCtrl,
              keyboardType:
                  const TextInputType.numberWithOptions(decimal: true),
              decoration: InputDecoration(
                labelText: 'Unit Price ($symbol)',
                prefixIcon: const Icon(Icons.payments_outlined),
                border:
                    OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
              ),
              autofocus: true,
            ),
            const SizedBox(height: 12),
            TextField(
              controller: discCtrl,
              keyboardType:
                  const TextInputType.numberWithOptions(decimal: true),
              decoration: InputDecoration(
                labelText: 'Per-Unit Discount ($symbol)',
                prefixIcon: const Icon(Icons.discount_outlined),
                border:
                    OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
              ),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Cancel'),
          ),
          ElevatedButton(
            onPressed: () async {
              final newPrice = double.tryParse(priceCtrl.text) ?? item.unitPrice;
              final newDisc =
                  double.tryParse(discCtrl.text) ?? item.itemDiscount;
              if (newPrice <= 0) {
                ScaffoldMessenger.of(context).showSnackBar(
                  const SnackBar(
                    content: Text('Price must be greater than 0'),
                    backgroundColor: AppColors.danger,
                  ),
                );
                return;
              }

              final auth = Provider.of<AuthProvider>(context, listen: false);
              if (!auth.isAdmin && newDisc > 0) {
                final itemTotal = newPrice * item.quantity;
                final discPercent = itemTotal > 0 ? ((newDisc * item.quantity) / itemTotal) * 100 : 0.0;
                if (discPercent > 5.0) {
                  final approved = await AdminPinDialog.requestApproval(
                    context,
                    title: 'Item Discount Cap Override',
                    reason:
                        'Staff per-item discount cap is 5%. Admin PIN approval is required.',
                  );
                  if (!approved) return;
                }
              }

              final sp = Provider.of<SaleProvider>(context, listen: false);
              sp.updateCartPrice(item.product.id!, newPrice);
              sp.updateItemDiscount(item.product.id!, newDisc);
              if (ctx.mounted) Navigator.pop(ctx);
            },
            child: const Text('Update'),
          ),
        ],
      ),
    );
  }

  Widget _buildTotalsSection(SaleProvider sp, String symbol) {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: AppColors.primary.withValues(alpha: 0.04),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: AppColors.primary.withValues(alpha: 0.12)),
      ),
      child: Column(
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                'Subtotal (${sp.cartItems.length} items)',
                style: const TextStyle(
                  color: AppColors.textSecondary,
                  fontSize: 13,
                ),
              ),
              Text(
                Formatters.currency(sp.subtotal, symbol: symbol),
                style: const TextStyle(fontSize: 13),
              ),
            ],
          ),
          if (sp.totalGst > 0) ...[
            const SizedBox(height: 4),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                const Text(
                  'GST',
                  style: TextStyle(color: AppColors.textSecondary, fontSize: 13),
                ),
                Text(
                  Formatters.currency(sp.totalGst, symbol: symbol),
                  style: const TextStyle(color: AppColors.info, fontSize: 13),
                ),
              ],
            ),
          ],
          if (sp.calculatedDiscount > 0) ...[
            const SizedBox(height: 4),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(
                  sp.appliedPromotion != null
                      ? 'Promo (${sp.appliedPromotion!.name})'
                      : 'Discount',
                  style: const TextStyle(
                    color: AppColors.textSecondary,
                    fontSize: 13,
                  ),
                ),
                Text(
                  '-${Formatters.currency(sp.calculatedDiscount, symbol: symbol)}',
                  style: const TextStyle(color: AppColors.success, fontSize: 13),
                ),
              ],
            ),
          ],
          const Divider(height: 12),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              const Text(
                'Grand Total',
                style: TextStyle(fontSize: 15.5, fontWeight: FontWeight.bold),
              ),
              Text(
                Formatters.currency(sp.grandTotal, symbol: symbol),
                style: const TextStyle(
                  fontSize: 18.5,
                  fontWeight: FontWeight.bold,
                  color: AppColors.primary,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildSalesHistory(BuildContext context) {
    final saleProvider = Provider.of<SaleProvider>(context);
    final settings = Provider.of<SettingsProvider>(context);
    final symbol = settings.currencySymbol;
    final theme = Theme.of(context);

    final activeSales = saleProvider.sales
        .where((s) => s.paymentStatus != 'Cancelled')
        .toList();
    final totalRevenue =
        activeSales.fold<double>(0.0, (sum, s) => sum + s.grandTotal);
    final totalCollected =
        activeSales.fold<double>(0.0, (sum, s) => sum + s.paidAmount);
    final totalDue = activeSales.fold<double>(
      0.0,
      (sum, s) => sum + (s.dueAmount > 0 ? s.dueAmount : 0.0),
    );

    return SingleChildScrollView(
      physics: const AlwaysScrollableScrollPhysics(),
      padding: const EdgeInsets.only(bottom: 96),
      child: Column(
        children: [
          // History KPI Summary Strip
          LayoutBuilder(
            builder: (ctx, c) {
              final isNarrow = c.maxWidth < 680;
              return GridView.count(
                crossAxisCount: isNarrow ? 2 : 4,
                shrinkWrap: true,
                physics: const NeverScrollableScrollPhysics(),
                childAspectRatio: isNarrow ? 2.4 : 3.2,
                crossAxisSpacing: 10,
                mainAxisSpacing: 10,
                children: [
                  _historyKpi(
                    'Total Bills',
                    '${activeSales.length}',
                    Icons.receipt_long,
                    AppColors.primary,
                  ),
                  _historyKpi(
                    'Sales Value',
                    Formatters.currency(totalRevenue, symbol: symbol),
                    Icons.trending_up,
                    AppColors.info,
                  ),
                  _historyKpi(
                    'Collected',
                    Formatters.currency(totalCollected, symbol: symbol),
                    Icons.payments_outlined,
                    AppColors.success,
                  ),
                  _historyKpi(
                    'Due / Udhaar',
                    Formatters.currency(totalDue, symbol: symbol),
                    Icons.account_balance_wallet_outlined,
                    AppColors.danger,
                  ),
                ],
              );
            },
          ),
          const SizedBox(height: 10),

          Card(
            elevation: 0,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(14),
              side: BorderSide(color: theme.dividerColor.withValues(alpha: 0.35)),
            ),
            child: Padding(
              padding: const EdgeInsets.all(12.0),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  LayoutBuilder(builder: (ctx, constraints) {
                    final isMobile = constraints.maxWidth < 650;

                    final searchField = TextField(
                      controller: _searchHistoryController,
                      decoration: InputDecoration(
                        hintText: 'Search invoice #, customer…',
                        prefixIcon: const Icon(Icons.search),
                        isDense: true,
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(10),
                        ),
                      ),
                      onChanged: (val) => saleProvider.loadSales(
                        query: val,
                        statusFilter: _historyStatusFilter,
                        startDate: _historyStartDate,
                        endDate: _historyEndDate,
                        pricingTypeFilter: _historyPricingFilter,
                      ),
                    );

                    final statusDropdown = DropdownButtonFormField<String>(
                      initialValue: _historyStatusFilter,
                      isExpanded: true,
                      decoration: InputDecoration(
                        labelText: 'Status',
                        isDense: true,
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(10),
                        ),
                      ),
                      items: const [
                        DropdownMenuItem(value: 'All', child: Text('All Status', overflow: TextOverflow.ellipsis)),
                        DropdownMenuItem(value: 'Paid', child: Text('Paid', overflow: TextOverflow.ellipsis)),
                        DropdownMenuItem(value: 'Partially Paid', child: Text('Partial', overflow: TextOverflow.ellipsis)),
                        DropdownMenuItem(value: 'Unpaid', child: Text('Unpaid', overflow: TextOverflow.ellipsis)),
                        DropdownMenuItem(value: 'Cancelled', child: Text('Cancelled', overflow: TextOverflow.ellipsis)),
                      ],
                      onChanged: (val) {
                        if (val == null) return;
                        setState(() => _historyStatusFilter = val);
                        saleProvider.loadSales(
                          query: _searchHistoryController.text,
                          statusFilter: val,
                          startDate: _historyStartDate,
                          endDate: _historyEndDate,
                          pricingTypeFilter: _historyPricingFilter,
                        );
                      },
                    );

                    final pricingDropdown = DropdownButtonFormField<String>(
                      initialValue: _historyPricingFilter,
                      isExpanded: true,
                      decoration: InputDecoration(
                        labelText: 'Type',
                        isDense: true,
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(10),
                        ),
                      ),
                      items: const [
                        DropdownMenuItem(value: 'All', child: Text('All Types', overflow: TextOverflow.ellipsis)),
                        DropdownMenuItem(value: 'Retail', child: Text('Retail', overflow: TextOverflow.ellipsis)),
                        DropdownMenuItem(value: 'Wholesale', child: Text('Wholesale', overflow: TextOverflow.ellipsis)),
                      ],
                      onChanged: (val) {
                        if (val == null) return;
                        setState(() => _historyPricingFilter = val);
                        saleProvider.loadSales(
                          query: _searchHistoryController.text,
                          statusFilter: _historyStatusFilter,
                          startDate: _historyStartDate,
                          endDate: _historyEndDate,
                          pricingTypeFilter: val,
                        );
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
                              Expanded(child: pricingDropdown),
                            ],
                          ),
                        ],
                      );
                    }

                    return Row(
                      children: [
                        Expanded(flex: 3, child: searchField),
                        const SizedBox(width: 10),
                        Expanded(flex: 2, child: statusDropdown),
                        const SizedBox(width: 10),
                        Expanded(flex: 2, child: pricingDropdown),
                      ],
                    );
                  }),
                  const SizedBox(height: 10),
                  Wrap(
                    spacing: 8,
                    runSpacing: 6,
                    children: [
                      ChoiceChip(
                        label: const Text('All Time', style: TextStyle(fontSize: 11.5)),
                        selected: _quickDateRange == 'all',
                        visualDensity: VisualDensity.compact,
                        onSelected: (_) => _applyQuickDateRange('all'),
                      ),
                      ChoiceChip(
                        label: const Text('Today', style: TextStyle(fontSize: 11.5)),
                        selected: _quickDateRange == 'today',
                        visualDensity: VisualDensity.compact,
                        onSelected: (_) => _applyQuickDateRange('today'),
                      ),
                      ChoiceChip(
                        label: const Text('Last 7 Days', style: TextStyle(fontSize: 11.5)),
                        selected: _quickDateRange == '7d',
                        visualDensity: VisualDensity.compact,
                        onSelected: (_) => _applyQuickDateRange('7d'),
                      ),
                      ChoiceChip(
                        label: const Text('Last 30 Days', style: TextStyle(fontSize: 11.5)),
                        selected: _quickDateRange == '30d',
                        visualDensity: VisualDensity.compact,
                        onSelected: (_) => _applyQuickDateRange('30d'),
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  Row(
                    children: [
                      Expanded(
                        child: TextField(
                          readOnly: true,
                          decoration: InputDecoration(
                            labelText: 'From Date',
                            isDense: true,
                            prefixIcon: const Icon(Icons.date_range, size: 18),
                            hintText: 'All dates',
                            border: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(10),
                            ),
                            suffixIcon: _historyStartDate.isNotEmpty
                                ? IconButton(
                                    icon: const Icon(Icons.clear, size: 16),
                                    onPressed: () {
                                      setState(() {
                                        _quickDateRange = 'custom';
                                        _historyStartDate = '';
                                        _historyStartDateController.clear();
                                      });
                                      saleProvider.loadSales(
                                        query: _searchHistoryController.text,
                                        statusFilter: _historyStatusFilter,
                                        endDate: _historyEndDate,
                                        pricingTypeFilter: _historyPricingFilter,
                                      );
                                    },
                                  )
                                : null,
                          ),
                          controller: _historyStartDateController,
                          onTap: () async {
                            final picked = await showDatePicker(
                              context: context,
                              initialDate: DateTime.now(),
                              firstDate: DateTime(2020),
                              lastDate: DateTime.now(),
                            );
                            if (picked != null && mounted) {
                              final iso = Formatters.dateIso(picked);
                              setState(() {
                                _quickDateRange = 'custom';
                                _historyStartDate = iso;
                                _historyStartDateController.text = iso;
                              });
                              saleProvider.loadSales(
                                query: _searchHistoryController.text,
                                statusFilter: _historyStatusFilter,
                                startDate: _historyStartDate,
                                endDate: _historyEndDate,
                                pricingTypeFilter: _historyPricingFilter,
                              );
                            }
                          },
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: TextField(
                          readOnly: true,
                          decoration: InputDecoration(
                            labelText: 'To Date',
                            isDense: true,
                            prefixIcon: const Icon(Icons.date_range, size: 18),
                            hintText: 'All dates',
                            border: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(10),
                            ),
                            suffixIcon: _historyEndDate.isNotEmpty
                                ? IconButton(
                                    icon: const Icon(Icons.clear, size: 16),
                                    onPressed: () {
                                      setState(() {
                                        _quickDateRange = 'custom';
                                        _historyEndDate = '';
                                        _historyEndDateController.clear();
                                      });
                                      saleProvider.loadSales(
                                        query: _searchHistoryController.text,
                                        statusFilter: _historyStatusFilter,
                                        startDate: _historyStartDate,
                                        pricingTypeFilter: _historyPricingFilter,
                                      );
                                    },
                                  )
                                : null,
                          ),
                          controller: _historyEndDateController,
                          onTap: () async {
                            final picked = await showDatePicker(
                              context: context,
                              initialDate: DateTime.now(),
                              firstDate: DateTime(2020),
                              lastDate: DateTime.now(),
                            );
                            if (picked != null && mounted) {
                              final iso = Formatters.dateIso(picked);
                              setState(() {
                                _quickDateRange = 'custom';
                                _historyEndDate = iso;
                                _historyEndDateController.text = iso;
                              });
                              saleProvider.loadSales(
                                query: _searchHistoryController.text,
                                statusFilter: _historyStatusFilter,
                                startDate: _historyStartDate,
                                endDate: _historyEndDate,
                                pricingTypeFilter: _historyPricingFilter,
                              );
                            }
                          },
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 10),
          Card(
            elevation: 0,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(14),
              side: BorderSide(
                color: theme.dividerColor.withValues(alpha: 0.35),
              ),
            ),
            child: saleProvider.isLoading
                ? const SizedBox(
                    height: 180,
                    child: Center(child: CircularProgressIndicator()),
                  )
                : saleProvider.sales.isEmpty
                    ? const SizedBox(
                        height: 180,
                        child: Center(
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(
                                Icons.receipt_long,
                                size: 56,
                                color: AppColors.textMuted,
                              ),
                              SizedBox(height: 10),
                              Text(
                                'No sales found',
                                style: TextStyle(color: AppColors.textSecondary),
                              ),
                            ],
                          ),
                        ),
                      )
                    : ListView.separated(
                        shrinkWrap: true,
                        physics: const NeverScrollableScrollPhysics(),
                        padding: const EdgeInsets.symmetric(vertical: 6),
                        itemCount: saleProvider.sales.length,
                        separatorBuilder: (_, __) => const Divider(
                          height: 1,
                          indent: 16,
                          endIndent: 16,
                        ),
                        itemBuilder: (context, index) {
                          final s = saleProvider.sales[index];
                          return _buildSaleHistoryTile(context, s, symbol);
                        },
                      ),
          ),
        ],
      ),
    );
  }

  Widget _historyKpi(String title, String value, IconData icon, Color color) {
    return Card(
      elevation: 0,
      margin: EdgeInsets.zero,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(12),
        side: BorderSide(color: color.withValues(alpha: 0.25)),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
        child: Row(
          children: [
            Container(
              padding: const EdgeInsets.all(7),
              decoration: BoxDecoration(
                color: color.withValues(alpha: 0.12),
                borderRadius: BorderRadius.circular(8),
              ),
              child: Icon(icon, color: color, size: 18),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Text(
                    title,
                    style: const TextStyle(fontSize: 11, color: Colors.grey),
                    overflow: TextOverflow.ellipsis,
                  ),
                  Text(
                    value,
                    style: TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.bold,
                      color: color,
                    ),
                    overflow: TextOverflow.ellipsis,
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _pricingTypeBadge(String pricingType) {
    final isWholesale = pricingType.toLowerCase() == 'wholesale';
    final bg = isWholesale
        ? Colors.purple.withValues(alpha: 0.12)
        : AppColors.success.withValues(alpha: 0.12);
    final fg = isWholesale ? Colors.purple.shade800 : AppColors.success;

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 2),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(5),
        border: Border.all(color: fg.withValues(alpha: 0.3)),
      ),
      child: Text(
        isWholesale ? 'Wholesale' : 'Retail',
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: TextStyle(
          color: fg,
          fontWeight: FontWeight.bold,
          fontSize: 9.5,
        ),
      ),
    );
  }

  Widget _buildSaleHistoryTile(
    BuildContext context,
    SaleModel s,
    String symbol,
  ) {
    final isCancelled = s.paymentStatus == 'Cancelled';
    final isPaid = s.paymentStatus == 'Paid';
    final isPartial = s.paymentStatus == 'Partially Paid';

    final Color statusColor = isPaid
        ? AppColors.success
        : isCancelled
            ? AppColors.danger
            : isPartial
                ? AppColors.warning
                : AppColors.info;

    return ListTile(
      contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
      leading: CircleAvatar(
        backgroundColor: statusColor.withValues(alpha: 0.14),
        child: Icon(
          isCancelled
              ? Icons.cancel
              : isPaid
                  ? Icons.check_circle
                  : Icons.access_time,
          color: statusColor,
          size: 20,
        ),
      ),
      title: Row(
        children: [
          Expanded(
            child: Text(
              '${s.invoiceNumber} • ${s.customerName ?? "Walk-in"}',
              style: TextStyle(
                fontWeight: FontWeight.bold,
                decoration: isCancelled ? TextDecoration.lineThrough : null,
                fontSize: 13.5,
              ),
              overflow: TextOverflow.ellipsis,
            ),
          ),
          const SizedBox(width: 6),
          _pricingTypeBadge(s.pricingType),
        ],
      ),
      subtitle: Padding(
        padding: const EdgeInsets.only(top: 3),
        child: Text(
          '${s.saleDate.length >= 10 ? s.saleDate.substring(0, 10) : s.saleDate}  |  ${s.paymentMethod}  |  ${s.paymentStatus}',
          style: const TextStyle(fontSize: 12),
        ),
      ),
      trailing: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Column(
            mainAxisAlignment: MainAxisAlignment.center,
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Text(
                Formatters.currency(s.grandTotal, symbol: symbol),
                style: const TextStyle(
                  fontWeight: FontWeight.bold,
                  fontSize: 14,
                ),
              ),
              if (s.dueAmount > 0.001)
                Text(
                  'Due: ${Formatters.currency(s.dueAmount, symbol: symbol)}',
                  style: const TextStyle(
                    color: AppColors.danger,
                    fontSize: 11,
                    fontWeight: FontWeight.w600,
                  ),
                ),
            ],
          ),
          const SizedBox(width: 4),
          IconButton(
            tooltip: 'Print Thermal Receipt',
            icon: const Icon(
              Icons.print_outlined,
              size: 19,
              color: AppColors.primary,
            ),
            onPressed: () => _quickPrintSale(s, 'thermal_80'),
          ),
          PopupMenuButton<String>(
            onSelected: (val) {
              if (val == 'details') _openSaleDetails(s);
              if (val == 'print_a4') _quickPrintSale(s, 'a4');
              if (val == 'print_80') _quickPrintSale(s, 'thermal_80');
              if (val == 'cancel') _confirmCancelSale(s);
            },
            itemBuilder: (_) => [
              const PopupMenuItem(
                value: 'details',
                child: Text('View Details & Preview'),
              ),
              const PopupMenuItem(
                value: 'print_a4',
                child: Text('Print A4 Invoice'),
              ),
              const PopupMenuItem(
                value: 'print_80',
                child: Text('Print 80mm Receipt'),
              ),
              if (!isCancelled)
                const PopupMenuItem(
                  value: 'cancel',
                  child: Text(
                    'Cancel Sale',
                    style: TextStyle(color: AppColors.danger),
                  ),
                ),
            ],
          ),
        ],
      ),
      onTap: () => _openSaleDetails(s),
    );
  }
}
