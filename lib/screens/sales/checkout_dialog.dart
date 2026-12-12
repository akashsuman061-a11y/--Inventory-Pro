import 'package:flutter/material.dart';
import 'package:pdf/pdf.dart';
import 'package:printing/printing.dart';
import 'package:provider/provider.dart';
import '../../core/constants/app_colors.dart';
import '../../core/utils/formatters.dart';
import '../../models/customer_model.dart';
import '../../models/payment_transaction_model.dart';
import '../../models/sale_model.dart';
import '../../providers/auth_provider.dart';
import '../../providers/customer_provider.dart';
import '../../providers/inventory_provider.dart';
import '../../providers/product_provider.dart';
import '../../providers/sale_provider.dart';
import '../../providers/settings_provider.dart';
import '../../services/invoice_pdf_service.dart';
import '../../services/audit_service.dart';

class CheckoutDialog extends StatefulWidget {
  final CustomerModel? preSelectedCustomer;

  const CheckoutDialog({super.key, this.preSelectedCustomer});

  @override
  State<CheckoutDialog> createState() => _CheckoutDialogState();
}

class _CheckoutDialogState extends State<CheckoutDialog> {
  late CustomerModel? _selectedCustomer;
  String _selectedPaymentMode = 'Cash';

  final _quickCustomerNameController = TextEditingController();
  final _quickCustomerPhoneController = TextEditingController();
  final _cashTenderedController = TextEditingController();
  final _cashAmountController = TextEditingController();
  final _upiAmountController = TextEditingController();
  final _cardAmountController = TextEditingController();
  final _bankAmountController = TextEditingController();
  final _creditAmountController = TextEditingController();
  final _referenceController = TextEditingController();
  final _notesController = TextEditingController();

  bool _isProcessing = false;
  bool _checkoutCompleted = false;
  String? _validationError;

  static const List<String> _paymentModes = [
    'Cash',
    'UPI',
    'Card',
    'Bank Transfer',
    'Udhaar (Credit)',
    'Split Payment',
  ];

  void _onAmountChanged() {
    if (mounted) setState(() {});
  }

  @override
  void initState() {
    super.initState();
    _selectedCustomer = widget.preSelectedCustomer;
    if (_selectedCustomer != null) {
      _quickCustomerNameController.text = _selectedCustomer!.name;
      _quickCustomerPhoneController.text = _selectedCustomer!.phone ?? '';
    }
    _cashTenderedController.addListener(_onAmountChanged);
    _cashAmountController.addListener(_onAmountChanged);
    _upiAmountController.addListener(_onAmountChanged);
    _cardAmountController.addListener(_onAmountChanged);
    _bankAmountController.addListener(_onAmountChanged);
    _creditAmountController.addListener(_onAmountChanged);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _resetAmounts();
    });
  }

  @override
  void dispose() {
    _cashTenderedController.removeListener(_onAmountChanged);
    _cashAmountController.removeListener(_onAmountChanged);
    _upiAmountController.removeListener(_onAmountChanged);
    _cardAmountController.removeListener(_onAmountChanged);
    _bankAmountController.removeListener(_onAmountChanged);
    _creditAmountController.removeListener(_onAmountChanged);
    _quickCustomerNameController.dispose();
    _quickCustomerPhoneController.dispose();
    _cashTenderedController.dispose();
    _cashAmountController.dispose();
    _upiAmountController.dispose();
    _cardAmountController.dispose();
    _bankAmountController.dispose();
    _creditAmountController.dispose();
    _referenceController.dispose();
    _notesController.dispose();
    super.dispose();
  }

  double get _grandTotal =>
      Provider.of<SaleProvider>(context, listen: false).grandTotal;

  bool get _isCreditOrPartialMode {
    if (_selectedPaymentMode == 'Udhaar (Credit)') return true;
    if (_selectedPaymentMode == 'Split Payment') {
      final credit = double.tryParse(_creditAmountController.text.trim()) ?? 0.0;
      return credit > 0.001;
    }
    return false;
  }

  void _resetAmounts() {
    final gt = _grandTotal;
    final gtStr = gt.toStringAsFixed(2);
    switch (_selectedPaymentMode) {
      case 'Cash':
        _cashTenderedController.text = gtStr;
        _cashAmountController.text = gtStr;
        _upiAmountController.text = '0.00';
        _cardAmountController.text = '0.00';
        _bankAmountController.text = '0.00';
        _creditAmountController.text = '0.00';
        break;
      case 'UPI':
        _cashAmountController.text = '0.00';
        _upiAmountController.text = gtStr;
        _cardAmountController.text = '0.00';
        _bankAmountController.text = '0.00';
        _creditAmountController.text = '0.00';
        break;
      case 'Card':
        _cashAmountController.text = '0.00';
        _upiAmountController.text = '0.00';
        _cardAmountController.text = gtStr;
        _bankAmountController.text = '0.00';
        _creditAmountController.text = '0.00';
        break;
      case 'Bank Transfer':
        _cashAmountController.text = '0.00';
        _upiAmountController.text = '0.00';
        _cardAmountController.text = '0.00';
        _bankAmountController.text = gtStr;
        _creditAmountController.text = '0.00';
        break;
      case 'Udhaar (Credit)':
        _cashAmountController.text = '0.00';
        _upiAmountController.text = '0.00';
        _cardAmountController.text = '0.00';
        _bankAmountController.text = '0.00';
        _creditAmountController.text = gtStr;
        break;
      case 'Split Payment':
      default:
        _cashAmountController.text = gtStr;
        _upiAmountController.text = '0.00';
        _cardAmountController.text = '0.00';
        _bankAmountController.text = '0.00';
        _creditAmountController.text = '0.00';
    }
    if (mounted) setState(() => _validationError = null);
  }

  double _previewPaidAmount(double gt) {
    switch (_selectedPaymentMode) {
      case 'Cash':
      case 'UPI':
      case 'Card':
      case 'Bank Transfer':
        return gt;
      case 'Udhaar (Credit)':
        return 0.0;
      case 'Split Payment':
      default:
        final cash = double.tryParse(_cashAmountController.text.trim()) ?? 0.0;
        final upi = double.tryParse(_upiAmountController.text.trim()) ?? 0.0;
        final card = double.tryParse(_cardAmountController.text.trim()) ?? 0.0;
        final bank = double.tryParse(_bankAmountController.text.trim()) ?? 0.0;
        return cash + upi + card + bank;
    }
  }

  double _previewCreditDueAmount(double gt) {
    if (_selectedPaymentMode == 'Udhaar (Credit)') return gt;
    if (_selectedPaymentMode == 'Split Payment') {
      final credit =
          double.tryParse(_creditAmountController.text.trim()) ?? 0.0;
      return credit > 0 ? credit : 0.0;
    }
    return 0.0;
  }

  String? _validate() {
    final gt = _grandTotal;
    final typedName = _quickCustomerNameController.text.trim();

    if (_isCreditOrPartialMode &&
        _selectedCustomer == null &&
        typedName.isEmpty) {
      return 'Please select an existing customer or enter Customer Name for Credit (Udhaar) sale.';
    }

    if (_selectedPaymentMode == 'Cash') {
      final tendered =
          double.tryParse(_cashTenderedController.text.trim()) ?? gt;
      if (tendered < gt - 0.01) {
        return 'Cash received (${tendered.toStringAsFixed(2)}) is less than Grand Total (${gt.toStringAsFixed(2)}). Use Split Payment for partial cash + credit.';
      }
    }

    if (_selectedPaymentMode == 'Split Payment') {
      final cash = double.tryParse(_cashAmountController.text.trim()) ?? 0.0;
      final upi = double.tryParse(_upiAmountController.text.trim()) ?? 0.0;
      final card = double.tryParse(_cardAmountController.text.trim()) ?? 0.0;
      final bank = double.tryParse(_bankAmountController.text.trim()) ?? 0.0;
      final credit =
          double.tryParse(_creditAmountController.text.trim()) ?? 0.0;
      final total = cash + upi + card + bank + credit;

      if ((total - gt).abs() > 0.02) {
        return 'Split amounts (${total.toStringAsFixed(2)}) must equal Grand Total (${gt.toStringAsFixed(2)}).';
      }
      if (credit > 0.001 && _selectedCustomer == null && typedName.isEmpty) {
        return 'Please select or enter a customer for the credit portion.';
      }
    }
    return null;
  }

  Future<CustomerModel?> _resolveOrCreateCustomer(
    CustomerProvider customerProvider,
  ) async {
    final typedName = _quickCustomerNameController.text.trim();
    final typedPhone = _quickCustomerPhoneController.text.trim();

    if (_selectedCustomer != null) {
      final existing = _selectedCustomer!;
      final updatedPhone =
          typedPhone.isNotEmpty ? typedPhone : existing.phone;
      if (updatedPhone != existing.phone && existing.id != null) {
        final updated = CustomerModel(
          id: existing.id,
          name: existing.name,
          phone: updatedPhone,
          alternateMobile: existing.alternateMobile,
          email: existing.email,
          address: existing.address,
          city: existing.city,
          state: existing.state,
          pincode: existing.pincode,
          gstin: existing.gstin,
          customerType: existing.customerType,
          creditLimit: existing.creditLimit,
          openingBalance: existing.openingBalance,
          balance: existing.balance,
          notes: existing.notes,
          createdAt: existing.createdAt,
          updatedAt: DateTime.now().toIso8601String(),
        );
        await customerProvider.updateCustomer(updated);
        return updated;
      }
      return existing;
    }

    if (typedName.isEmpty) return null;

    if (typedPhone.isNotEmpty) {
      for (final c in customerProvider.customers) {
        if ((c.phone ?? '').trim() == typedPhone) {
          return c;
        }
      }
    }

    final now = DateTime.now().toIso8601String();
    final newCustomer = CustomerModel(
      name: typedName,
      phone: typedPhone.isEmpty ? null : typedPhone,
      createdAt: now,
      updatedAt: now,
    );

    final added = await customerProvider.addCustomer(newCustomer);
    if (added) {
      await customerProvider.loadCustomers();
      for (final c in customerProvider.customers) {
        if (c.name.trim().toLowerCase() == typedName.toLowerCase()) {
          return c;
        }
      }
    }
    return null;
  }

  Future<void> _completeCheckout() async {
    if (_checkoutCompleted) return;

    final error = _validate();
    if (error != null) {
      setState(() => _validationError = error);
      return;
    }

    setState(() {
      _isProcessing = true;
      _validationError = null;
    });

    final saleProvider = Provider.of<SaleProvider>(context, listen: false);
    final productProvider = Provider.of<ProductProvider>(context, listen: false);
    final customerProvider =
        Provider.of<CustomerProvider>(context, listen: false);
    final inventoryProvider =
        Provider.of<InventoryProvider>(context, listen: false);
    final auth = Provider.of<AuthProvider>(context, listen: false);
    final settings = Provider.of<SettingsProvider>(context, listen: false);

    // Snapshot totals & items BEFORE checkoutSale clears the cart!
    final snapSubtotal = saleProvider.subtotal;
    final snapDiscount = saleProvider.calculatedDiscount;
    final snapTax = saleProvider.taxAmount;
    final snapPricingType = saleProvider.isWholesale ? 'Wholesale' : 'Retail';
    final gt = saleProvider.grandTotal;
    final ratio = snapSubtotal > 0 ? (snapSubtotal - snapDiscount) / snapSubtotal : 1.0;

    final cartSnapshot = saleProvider.cartItems.map((ci) {
      final lineSub = ci.subtotal;
      final lineDisc = lineSub * (1.0 - ratio);
      final lineTaxable = lineSub - lineDisc;
      final lineGst = lineTaxable * (ci.product.gstRate / 100);
      final lineTotal = lineTaxable + lineGst;

      return SaleItemModel(
        productId: ci.product.id!,
        productName: ci.product.name,
        productSku: ci.product.sku,
        hsnSac: ci.product.hsnSac,
        quantity: ci.quantity,
        unitPrice: ci.unitPrice,
        gstRate: ci.product.gstRate,
        gstAmount: lineGst,
        discountAmount: (ci.itemDiscount * ci.quantity) + lineDisc,
        totalPrice: lineTotal,
      );
    }).toList();

    final resolvedCustomer = await _resolveOrCreateCustomer(customerProvider);
    final now = DateTime.now().toIso8601String();

    final List<PaymentTransactionModel> paymentsList = [];
    double totalPaid = 0.0;

    void addPayment(String method, double amount) {
      if (amount > 0.001) {
        paymentsList.add(
          PaymentTransactionModel(
            referenceType: 'sale',
            referenceId: 0,
            paymentMethod: method,
            amount: amount,
            transactionReference: _referenceController.text.trim().isEmpty
                ? null
                : _referenceController.text.trim(),
            paymentDate: now,
            createdBy: auth.currentUser?.id ?? 1,
            createdAt: now,
          ),
        );
      }
    }

    switch (_selectedPaymentMode) {
      case 'Cash':
        addPayment('Cash', gt);
        totalPaid = gt;
        break;
      case 'UPI':
        addPayment('UPI', gt);
        totalPaid = gt;
        break;
      case 'Card':
        addPayment('Card', gt);
        totalPaid = gt;
        break;
      case 'Bank Transfer':
        addPayment('Bank Transfer', gt);
        totalPaid = gt;
        break;
      case 'Udhaar (Credit)':
        totalPaid = 0.0;
        break;
      case 'Split Payment':
        final cash = double.tryParse(_cashAmountController.text.trim()) ?? 0.0;
        final upi = double.tryParse(_upiAmountController.text.trim()) ?? 0.0;
        final card = double.tryParse(_cardAmountController.text.trim()) ?? 0.0;
        final bank = double.tryParse(_bankAmountController.text.trim()) ?? 0.0;
        final credit =
            double.tryParse(_creditAmountController.text.trim()) ?? 0.0;

        addPayment('Cash', cash);
        addPayment('UPI', upi);
        addPayment('Card', card);
        addPayment('Bank Transfer', bank);

        totalPaid = paymentsList.fold(0.0, (s, p) => s + p.amount);
        if ((totalPaid + credit - gt).abs() > 0.02) {
          if (mounted) {
            setState(() {
              _isProcessing = false;
              _validationError = 'Split amounts do not add up to Grand Total.';
            });
          }
          return;
        }
        break;
    }

    final String paymentStatus = totalPaid >= gt - 0.001
        ? 'Paid'
        : totalPaid > 0.001
            ? 'Partially Paid'
            : 'Unpaid';

    final String primaryPaymentMethod = paymentsList.isNotEmpty
        ? (paymentsList.length > 1
            ? '${paymentsList.first.paymentMethod} + Split'
            : paymentsList.first.paymentMethod)
        : 'Udhaar (Credit)';

    final invNumber = await saleProvider.generateNextInvoiceNumber();

    final success = await saleProvider.checkoutSale(
      invoiceNumber: invNumber,
      customerId: resolvedCustomer?.id,
      paidAmount: totalPaid,
      paymentStatus: paymentStatus,
      paymentMethod: primaryPaymentMethod,
      saleDate: now,
      notes: _notesController.text.trim().isEmpty
          ? null
          : _notesController.text.trim(),
      createdBy: auth.currentUser?.id ?? 1,
      paymentsList: paymentsList,
    );

    if (!mounted) return;

    setState(() {
      _isProcessing = false;
      if (success) _checkoutCompleted = true;
    });

    if (success) {
      await productProvider.loadProducts();
      await customerProvider.loadCustomers();
      await inventoryProvider.loadTransactions();
      await inventoryProvider.loadReorderSuggestions();

      final dueAdded = (gt - totalPaid) > 0.001 ? (gt - totalPaid) : 0.0;
      final cashTendered =
          double.tryParse(_cashTenderedController.text.trim()) ?? gt;
      final changeReturn = _selectedPaymentMode == 'Cash' && cashTendered > gt
          ? cashTendered - gt
          : 0.0;

      if (!mounted) return;

      final saleSummary = SaleModel(
        invoiceNumber: invNumber,
        customerId: resolvedCustomer?.id,
        customerName: resolvedCustomer?.name ??
            (_quickCustomerNameController.text.trim().isEmpty
                ? null
                : _quickCustomerNameController.text.trim()),
        totalAmount: snapSubtotal,
        discount: snapDiscount,
        tax: snapTax,
        grandTotal: gt,
        paidAmount: totalPaid,
        paymentStatus: paymentStatus,
        paymentMethod: primaryPaymentMethod,
        saleDate: now,
        pricingType: snapPricingType,
        createdBy: auth.currentUser?.id ?? 1,
        createdByName: auth.currentUser?.name,
        createdAt: now,
        updatedAt: now,
        items: cartSnapshot,
        payments: paymentsList,
      );

      if (auth.currentUser != null) {
        AuditService.logActivity(
          staffId: auth.currentUser!.id!,
          staffName: auth.currentUser!.name,
          activityType: 'pos_sale',
          details: 'Completed Invoice #${invNumber} — Total: ${settings.currencySymbol}${gt.toStringAsFixed(2)} (${primaryPaymentMethod})',
        );
      }

      final nav = Navigator.of(context);
      nav.pop(true);

      _showCheckoutCompleteDialog(
        nav.context,
        saleSummary: saleSummary,
        settings: settings,
        dueAdded: dueAdded,
        changeReturn: changeReturn,
      );
    } else if (saleProvider.errorMessage != null) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(saleProvider.errorMessage!),
          backgroundColor: AppColors.danger,
          duration: const Duration(seconds: 5),
        ),
      );
    }
  }

  void _showCheckoutCompleteDialog(
    BuildContext context, {
    required SaleModel saleSummary,
    required SettingsProvider settings,
    required double dueAdded,
    required double changeReturn,
  }) {
    final symbol = settings.currencySymbol;
    final business = BusinessProfileInfo(
      name: settings.businessName,
      email: settings.businessEmail,
      phone: settings.businessPhone,
      address: settings.businessAddress,
      gstin: settings.businessGst,
    );

    showDialog(
      context: context,
      builder: (dialogCtx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
        title: const Row(
          children: [
            Icon(Icons.check_circle, color: AppColors.success, size: 26),
            SizedBox(width: 8),
            Expanded(child: Text('Bill Saved Successfully!')),
          ],
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
              decoration: BoxDecoration(
                color: AppColors.primary.withValues(alpha: 0.08),
                borderRadius: BorderRadius.circular(8),
              ),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text(
                    'Invoice #${saleSummary.invoiceNumber}',
                    style: const TextStyle(
                      fontWeight: FontWeight.bold,
                      color: AppColors.primary,
                    ),
                  ),
                  Text(
                    saleSummary.pricingType,
                    style: const TextStyle(
                      fontSize: 11.5,
                      fontWeight: FontWeight.w600,
                      color: AppColors.info,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 12),
            _summaryRow(
              'Grand Total:',
              Formatters.currency(saleSummary.grandTotal, symbol: symbol),
            ),
            _summaryRow(
              'Paid Now:',
              Formatters.currency(saleSummary.paidAmount, symbol: symbol),
              valueColor: AppColors.success,
            ),
            if (changeReturn > 0.01)
              _summaryRow(
                'Change Return:',
                Formatters.currency(changeReturn, symbol: symbol),
                valueColor: AppColors.info,
              ),
            if (dueAdded > 0.001)
              _summaryRow(
                'Credit Added to Ledger:',
                Formatters.currency(dueAdded, symbol: symbol),
                valueColor: AppColors.danger,
              ),
            _summaryRow('Status:', saleSummary.paymentStatus),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogCtx),
            child: const Text('Done'),
          ),
          OutlinedButton.icon(
            icon: const Icon(Icons.picture_as_pdf_outlined, size: 18),
            label: const Text('Preview PDF'),
            onPressed: () {
              String fmt = 'a4';
              showDialog(
                context: dialogCtx,
                builder: (pCtx) => StatefulBuilder(
                  builder: (pCtx, setPreviewState) {
                    final size = MediaQuery.of(pCtx).size;
                    return Dialog(
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
                      clipBehavior: Clip.antiAlias,
                      child: SizedBox(
                        width: size.width > 800 ? 760 : size.width * 0.94,
                        height: size.height * 0.84,
                        child: Column(
                          children: [
                            Container(
                              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                              color: AppColors.primary,
                              child: Row(
                                children: [
                                  const Icon(Icons.receipt_long, color: Colors.white, size: 18),
                                  const SizedBox(width: 8),
                                  Expanded(
                                    child: Text(
                                      'Invoice #${saleSummary.invoiceNumber}',
                                      style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold),
                                    ),
                                  ),
                                  DropdownButton<String>(
                                    value: fmt,
                                    dropdownColor: AppColors.primary,
                                    underline: const SizedBox.shrink(),
                                    iconEnabledColor: Colors.white,
                                    style: const TextStyle(color: Colors.white, fontSize: 12.5, fontWeight: FontWeight.w600),
                                    items: const [
                                      DropdownMenuItem(value: 'a4', child: Text('A4 Invoice')),
                                      DropdownMenuItem(value: 'thermal_80', child: Text('80mm Thermal')),
                                      DropdownMenuItem(value: 'thermal_58', child: Text('58mm Thermal')),
                                    ],
                                    onChanged: (v) {
                                      if (v != null) setPreviewState(() => fmt = v);
                                    },
                                  ),
                                  IconButton(
                                    icon: const Icon(Icons.close, color: Colors.white),
                                    onPressed: () => Navigator.pop(pCtx),
                                  ),
                                ],
                              ),
                            ),
                            Expanded(
                              child: PdfPreview(
                                key: ValueKey(fmt),
                                build: (_) => InvoicePdfService.generateInvoicePdf(
                                  sale: saleSummary,
                                  business: business,
                                  currencySymbol: symbol,
                                  paperFormat: fmt,
                                ),
                                pdfFileName: 'Invoice_${saleSummary.invoiceNumber}.pdf',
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
            },
          ),
          OutlinedButton.icon(
            icon: const Icon(Icons.receipt, size: 18),
            label: const Text('Thermal 80mm'),
            onPressed: () async {
              final pdfBytes = await InvoicePdfService.generateInvoicePdf(
                sale: saleSummary,
                business: business,
                currencySymbol: symbol,
                paperFormat: 'thermal_80',
              );
              await Printing.layoutPdf(
                onLayout: (_) => pdfBytes,
                format: PdfPageFormat(80 * PdfPageFormat.mm, double.infinity),
              );
            },
          ),
          ElevatedButton.icon(
            style: ElevatedButton.styleFrom(
              backgroundColor: AppColors.primary,
              foregroundColor: Colors.white,
            ),
            icon: const Icon(Icons.print, size: 18),
            label: const Text('Print A4'),
            onPressed: () async {
              final pdfBytes = await InvoicePdfService.generateInvoicePdf(
                sale: saleSummary,
                business: business,
                currencySymbol: symbol,
                paperFormat: 'a4',
              );
              await Printing.layoutPdf(
                onLayout: (_) => pdfBytes,
                format: PdfPageFormat.a4,
              );
            },
          ),
        ],
      ),
    );
  }

  Widget _summaryRow(String label, String value, {Color? valueColor}) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 3),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(
            label,
            style: const TextStyle(color: AppColors.textSecondary, fontSize: 13),
          ),
          Text(
            value,
            style: TextStyle(
              fontWeight: FontWeight.bold,
              color: valueColor,
              fontSize: 13.5,
            ),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final saleProvider = Provider.of<SaleProvider>(context);
    final customers = Provider.of<CustomerProvider>(context).customers;
    final settings = Provider.of<SettingsProvider>(context);
    final symbol = settings.currencySymbol;
    final gt = saleProvider.grandTotal;
    final paidPreview = _previewPaidAmount(gt);
    final creditDuePreview = _previewCreditDueAmount(gt);
    final cashTendered =
        double.tryParse(_cashTenderedController.text.trim()) ?? gt;
    final cashChange = cashTendered - gt;

    return Dialog(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
      insetPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 20),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 620),
        child: Padding(
          padding: const EdgeInsets.all(20.0),
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    const Row(
                      children: [
                        Icon(Icons.point_of_sale, color: AppColors.primary, size: 22),
                        SizedBox(width: 8),
                        Text(
                          'POS Checkout & Payment',
                          style: TextStyle(
                            fontSize: 18.5,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      ],
                    ),
                    IconButton(
                      icon: const Icon(Icons.close),
                      onPressed:
                          _isProcessing ? null : () => Navigator.pop(context),
                    ),
                  ],
                ),
                const Divider(height: 16),

                // Bill Summary Card
                Container(
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(
                    color: AppColors.primary.withValues(alpha: 0.07),
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(
                      color: AppColors.primary.withValues(alpha: 0.25),
                    ),
                  ),
                  child: Column(
                    children: [
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          const Text(
                            'Bill Grand Total',
                            style: TextStyle(
                              fontSize: 14,
                              fontWeight: FontWeight.bold,
                              color: AppColors.primary,
                            ),
                          ),
                          Text(
                            Formatters.currency(gt, symbol: symbol),
                            style: const TextStyle(
                              fontSize: 22,
                              fontWeight: FontWeight.bold,
                              color: AppColors.primary,
                            ),
                          ),
                        ],
                      ),
                      const Divider(height: 14),
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          const Text('Subtotal:', style: TextStyle(fontSize: 12.5, color: AppColors.textSecondary)),
                          Text(Formatters.currency(saleProvider.subtotal, symbol: symbol), style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600)),
                        ],
                      ),
                      if (saleProvider.calculatedDiscount > 0) ...[
                        const SizedBox(height: 4),
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Text(
                              saleProvider.appliedPromotion != null
                                  ? 'Discount (${saleProvider.appliedPromotion!.name}):'
                                  : 'Discount:',
                              style: const TextStyle(fontSize: 12.5, color: AppColors.textSecondary),
                            ),
                            Text(
                              '-${Formatters.currency(saleProvider.calculatedDiscount, symbol: symbol)}',
                              style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600, color: AppColors.success),
                            ),
                          ],
                        ),
                      ],
                      const SizedBox(height: 4),
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Text(
                            saleProvider.placeOfSupply == 'Intra-State'
                                ? 'GST (CGST + SGST):'
                                : 'GST (IGST):',
                            style: const TextStyle(fontSize: 12.5, color: AppColors.textSecondary),
                          ),
                          Text(
                            Formatters.currency(saleProvider.taxAmount, symbol: symbol),
                            style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600, color: AppColors.info),
                          ),
                        ],
                      ),
                      const SizedBox(height: 8),
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Text(
                            'Paid Now: ${Formatters.currency(paidPreview, symbol: symbol)}',
                            style: const TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.bold,
                              color: AppColors.success,
                            ),
                          ),
                          Text(
                            'Credit Due: ${Formatters.currency(creditDuePreview, symbol: symbol)}',
                            style: TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.bold,
                              color: creditDuePreview > 0
                                  ? AppColors.danger
                                  : AppColors.textSecondary,
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 12),

                // Pricing Mode
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    const Text('Pricing Mode:', style: TextStyle(fontSize: 13, fontWeight: FontWeight.bold)),
                    ToggleButtons(
                      borderRadius: BorderRadius.circular(8),
                      selectedColor: Colors.white,
                      fillColor: AppColors.primary,
                      color: AppColors.textSecondary,
                      constraints: const BoxConstraints(minHeight: 32, minWidth: 82),
                      isSelected: [!saleProvider.isWholesale, saleProvider.isWholesale],
                      onPressed: (index) {
                        saleProvider.setWholesaleMode(index == 1);
                        _resetAmounts();
                      },
                      children: const [
                        Padding(
                          padding: EdgeInsets.symmetric(horizontal: 10),
                          child: Text('Retail', style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold)),
                        ),
                        Padding(
                          padding: EdgeInsets.symmetric(horizontal: 10),
                          child: Text('Wholesale', style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold)),
                        ),
                      ],
                    ),
                  ],
                ),
                const SizedBox(height: 12),

                // Bill Items Preview
                Container(
                  decoration: BoxDecoration(
                    color: Colors.grey.withValues(alpha: 0.05),
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: Colors.grey.withValues(alpha: 0.2)),
                  ),
                  child: ExpansionTile(
                    initiallyExpanded: false,
                    title: Text(
                      'Bill Items (${saleProvider.cartItems.length} items • ${Formatters.number(saleProvider.totalCartQuantity)} qty)',
                      style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 13.5),
                    ),
                    children: [
                      Container(
                        constraints: const BoxConstraints(maxHeight: 180),
                        child: ListView.separated(
                          shrinkWrap: true,
                          padding: const EdgeInsets.all(10),
                          itemCount: saleProvider.cartItems.length,
                          separatorBuilder: (_, __) => const Divider(height: 8),
                          itemBuilder: (context, index) {
                            final item = saleProvider.cartItems[index];
                            return Row(
                              mainAxisAlignment: MainAxisAlignment.spaceBetween,
                              children: [
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        item.product.name,
                                        style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 12.5),
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                      ),
                                      Text(
                                        '${Formatters.number(item.quantity)} x ${Formatters.currency(item.netUnitPrice, symbol: symbol)}'
                                        '${item.product.gstRate > 0 ? ' + GST ${item.product.gstRate.toStringAsFixed(0)}%' : ''}',
                                        style: const TextStyle(fontSize: 11, color: AppColors.textMuted),
                                      ),
                                    ],
                                  ),
                                ),
                                Text(
                                  Formatters.currency(item.totalPrice, symbol: symbol),
                                  style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 12.5),
                                ),
                              ],
                            );
                          },
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 14),

                // Quick Payment Mode Chips
                const Text('Payment Mode', style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.bold)),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: _paymentModes.map((mode) {
                    final selected = _selectedPaymentMode == mode;
                    final IconData icon = switch (mode) {
                      'Cash' => Icons.payments_outlined,
                      'UPI' => Icons.qr_code_2,
                      'Card' => Icons.credit_card,
                      'Bank Transfer' => Icons.account_balance,
                      'Udhaar (Credit)' => Icons.person_pin_outlined,
                      _ => Icons.call_split,
                    };
                    return ChoiceChip(
                      avatar: Icon(
                        icon,
                        size: 16,
                        color: selected ? Colors.white : AppColors.primary,
                      ),
                      label: Text(
                        mode,
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                          color: selected ? Colors.white : null,
                        ),
                      ),
                      selected: selected,
                      selectedColor: mode == 'Udhaar (Credit)'
                          ? AppColors.warning
                          : AppColors.primary,
                      onSelected: (_) {
                        setState(() => _selectedPaymentMode = mode);
                        _resetAmounts();
                      },
                    );
                  }).toList(),
                ),
                const SizedBox(height: 14),

                // Cash Tendered & Change Calculator
                if (_selectedPaymentMode == 'Cash') ...[
                  Container(
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: AppColors.success.withValues(alpha: 0.06),
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(color: AppColors.success.withValues(alpha: 0.25)),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Expanded(
                              child: TextFormField(
                                controller: _cashTenderedController,
                                keyboardType: const TextInputType.numberWithOptions(decimal: true),
                                decoration: InputDecoration(
                                  labelText: 'Cash Received ($symbol)',
                                  prefixIcon: const Icon(Icons.payments_outlined, size: 18),
                                  border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
                                  isDense: true,
                                ),
                              ),
                            ),
                            const SizedBox(width: 12),
                            Container(
                              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                              decoration: BoxDecoration(
                                color: cashChange >= 0
                                    ? AppColors.info.withValues(alpha: 0.12)
                                    : AppColors.danger.withValues(alpha: 0.12),
                                borderRadius: BorderRadius.circular(10),
                              ),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.end,
                                children: [
                                  Text(
                                    cashChange >= 0 ? 'Change Return' : 'Short',
                                    style: const TextStyle(fontSize: 10.5, color: AppColors.textSecondary),
                                  ),
                                  Text(
                                    Formatters.currency(cashChange.abs(), symbol: symbol),
                                    style: TextStyle(
                                      fontWeight: FontWeight.bold,
                                      fontSize: 14,
                                      color: cashChange >= 0 ? AppColors.info : AppColors.danger,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 8),
                        Wrap(
                          spacing: 6,
                          runSpacing: 6,
                          children: [
                            ActionChip(
                              label: Text('Exact (${Formatters.currency(gt, symbol: symbol)})', style: const TextStyle(fontSize: 11)),
                              onPressed: () => _cashTenderedController.text = gt.toStringAsFixed(2),
                            ),
                            for (final note in [100, 200, 500, 1000, 2000])
                              if (note >= gt)
                                ActionChip(
                                  label: Text('$symbol$note', style: const TextStyle(fontSize: 11)),
                                  onPressed: () => _cashTenderedController.text = note.toStringAsFixed(2),
                                ),
                          ],
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 14),
                ],

                // Customer Details
                Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: _isCreditOrPartialMode
                        ? AppColors.warning.withValues(alpha: 0.06)
                        : Colors.grey.withValues(alpha: 0.05),
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(
                      color: _isCreditOrPartialMode
                          ? AppColors.warning.withValues(alpha: 0.35)
                          : Colors.grey.withValues(alpha: 0.3),
                    ),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        _isCreditOrPartialMode
                            ? 'Credit Customer Details (Saved to Customer Ledger)'
                            : 'Customer Details (Optional for Walk-In)',
                        style: TextStyle(
                          fontSize: 12.5,
                          fontWeight: FontWeight.bold,
                          color: _isCreditOrPartialMode
                              ? AppColors.warning
                              : AppColors.primary,
                        ),
                      ),
                      const SizedBox(height: 10),
                      DropdownButtonFormField<CustomerModel?>(
                        initialValue: _selectedCustomer,
                        isExpanded: true,
                        decoration: InputDecoration(
                          labelText: 'Select Existing Customer',
                          prefixIcon: const Icon(Icons.person_search_outlined),
                          border: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(10),
                          ),
                          isDense: true,
                        ),
                        items: [
                          const DropdownMenuItem(
                            value: null,
                            child: Text(
                              'Walk-In / New Customer',
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                          ...customers.map(
                            (c) => DropdownMenuItem(
                              value: c,
                              child: Text(
                                '${c.name}${c.phone != null ? " (${c.phone})" : ""}',
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                          ),
                        ],
                        onChanged: (val) {
                          setState(() {
                            _selectedCustomer = val;
                            if (val != null) {
                              _quickCustomerNameController.text = val.name;
                              _quickCustomerPhoneController.text =
                                  val.phone ?? '';
                            }
                          });
                        },
                      ),
                      const SizedBox(height: 10),
                      LayoutBuilder(
                        builder: (context, constraints) {
                          final isWide = constraints.maxWidth >= 420;
                          final nameField = TextFormField(
                            controller: _quickCustomerNameController,
                            decoration: InputDecoration(
                              labelText: _isCreditOrPartialMode
                                  ? 'Customer Name *'
                                  : 'Customer Name',
                              prefixIcon: const Icon(Icons.person_outline),
                              border: OutlineInputBorder(
                                borderRadius: BorderRadius.circular(10),
                              ),
                              isDense: true,
                            ),
                          );
                          final phoneField = TextFormField(
                            controller: _quickCustomerPhoneController,
                            keyboardType: TextInputType.phone,
                            decoration: InputDecoration(
                              labelText: 'Customer Phone No.',
                              prefixIcon: const Icon(Icons.phone_outlined),
                              border: OutlineInputBorder(
                                borderRadius: BorderRadius.circular(10),
                              ),
                              isDense: true,
                            ),
                          );
                          if (isWide) {
                            return Row(
                              children: [
                                Expanded(child: nameField),
                                const SizedBox(width: 10),
                                Expanded(child: phoneField),
                              ],
                            );
                          }
                          return Column(
                            children: [
                              nameField,
                              const SizedBox(height: 10),
                              phoneField,
                            ],
                          );
                        },
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 14),

                if (_selectedPaymentMode == 'Split Payment') ...[
                  Container(
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: AppColors.infoBg,
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(
                        color: AppColors.info.withValues(alpha: 0.3),
                      ),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Split Paid & Credit amounts (must total ${Formatters.currency(gt, symbol: symbol)})',
                          style: const TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w500,
                            color: AppColors.info,
                          ),
                        ),
                        const SizedBox(height: 10),
                        _splitField(
                          'Cash Paid Now',
                          _cashAmountController,
                          Icons.payments_outlined,
                        ),
                        _splitField(
                          'UPI Paid Now',
                          _upiAmountController,
                          Icons.phone_android,
                        ),
                        _splitField(
                          'Card Paid Now',
                          _cardAmountController,
                          Icons.credit_card,
                        ),
                        _splitField(
                          'Bank Transfer Now',
                          _bankAmountController,
                          Icons.account_balance,
                        ),
                        _splitField(
                          'Credit Balance Due',
                          _creditAmountController,
                          Icons.person_pin,
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 14),
                ],

                DropdownButtonFormField<String>(
                  initialValue: saleProvider.placeOfSupply,
                  isExpanded: true,
                  decoration: InputDecoration(
                    labelText: 'Place of Supply (GST)',
                    prefixIcon: const Icon(Icons.place),
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(10),
                    ),
                    isDense: true,
                    contentPadding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 11,
                    ),
                  ),
                  items: const [
                    DropdownMenuItem(
                      value: 'Intra-State',
                      child: Text(
                        'Intra-State (CGST + SGST)',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                    DropdownMenuItem(
                      value: 'Inter-State',
                      child: Text(
                        'Inter-State (IGST)',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                  ],
                  onChanged: (val) {
                    if (val != null) saleProvider.setPlaceOfSupply(val);
                  },
                ),
                const SizedBox(height: 12),
                TextFormField(
                  controller: _referenceController,
                  decoration: InputDecoration(
                    labelText: 'Transaction Reference / UPI ID (Optional)',
                    prefixIcon: const Icon(Icons.tag),
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(10),
                    ),
                    isDense: true,
                  ),
                ),
                const SizedBox(height: 10),
                TextFormField(
                  controller: _notesController,
                  decoration: InputDecoration(
                    labelText: 'Notes / Credit Remark (Optional)',
                    prefixIcon: const Icon(Icons.note_outlined),
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(10),
                    ),
                    isDense: true,
                  ),
                ),
                if (_validationError != null) ...[
                  const SizedBox(height: 10),
                  Container(
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(
                      color: AppColors.dangerBg,
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: Row(
                      children: [
                        const Icon(
                          Icons.error_outline,
                          color: AppColors.danger,
                          size: 18,
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            _validationError!,
                            style: const TextStyle(
                              color: AppColors.danger,
                              fontSize: 13,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
                const SizedBox(height: 18),
                SizedBox(
                  width: double.infinity,
                  height: 48,
                  child: ElevatedButton.icon(
                    style: ElevatedButton.styleFrom(
                      backgroundColor: _checkoutCompleted
                          ? AppColors.success
                          : AppColors.primary,
                      foregroundColor: Colors.white,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12),
                      ),
                    ),
                    icon: _isProcessing
                        ? const SizedBox(
                            width: 22,
                            height: 22,
                            child: CircularProgressIndicator(
                              color: Colors.white,
                              strokeWidth: 2.5,
                            ),
                          )
                        : Icon(
                            _checkoutCompleted
                                ? Icons.check_circle
                                : Icons.check_circle_outline,
                          ),
                    label: Text(
                      _isProcessing
                          ? 'Processing…'
                          : _checkoutCompleted
                              ? 'Checkout Complete'
                              : 'Confirm & Save Bill • ${Formatters.currency(gt, symbol: symbol)}',
                      style: const TextStyle(
                        fontWeight: FontWeight.bold,
                        fontSize: 15.5,
                      ),
                    ),
                    onPressed: (_isProcessing || _checkoutCompleted)
                        ? null
                        : _completeCheckout,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _splitField(
    String label,
    TextEditingController ctrl,
    IconData icon,
  ) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: TextFormField(
        controller: ctrl,
        keyboardType: const TextInputType.numberWithOptions(decimal: true),
        decoration: InputDecoration(
          labelText: label,
          prefixIcon: Icon(icon, size: 18),
          border: OutlineInputBorder(
            borderRadius: BorderRadius.circular(10),
          ),
          isDense: true,
        ),
        onChanged: (_) => setState(() {}),
      ),
    );
  }
}
