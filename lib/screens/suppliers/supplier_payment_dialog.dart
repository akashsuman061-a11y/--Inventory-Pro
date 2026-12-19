import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../core/constants/app_colors.dart';
import '../../core/utils/formatters.dart';
import '../../core/utils/ui_utils.dart';
import '../../models/purchase_model.dart';
import '../../models/supplier_model.dart';
import '../../providers/auth_provider.dart';
import '../../providers/purchase_provider.dart';
import '../../providers/settings_provider.dart';
import '../../providers/supplier_provider.dart';
import '../../services/supplier_payment_service.dart';

class SupplierPaymentDialog extends StatefulWidget {
  final SupplierModel? preselectedSupplier;
  final PurchaseModel? preselectedPurchase;

  const SupplierPaymentDialog({
    super.key,
    this.preselectedSupplier,
    this.preselectedPurchase,
  });

  @override
  State<SupplierPaymentDialog> createState() => _SupplierPaymentDialogState();
}

class _SupplierPaymentDialogState extends State<SupplierPaymentDialog> {
  final _formKey = GlobalKey<FormState>();
  final SupplierPaymentService _paymentService = SupplierPaymentService();

  SupplierModel? _selectedSupplier;
  PurchaseModel? _selectedPurchase;

  late TextEditingController _amountController;
  late TextEditingController _referenceController;
  late TextEditingController _notesController;

  String _paymentMethod = 'Cash';
  bool _isAdvancePayment = false;
  bool _isSaving = false;

  final List<String> _paymentMethods = [
    'Cash',
    'UPI',
    'Bank Transfer',
    'Card',
    'Cheque',
    'Other',
  ];

  @override
  void initState() {
    super.initState();
    _selectedSupplier = widget.preselectedSupplier;
    _selectedPurchase = widget.preselectedPurchase;

    double defaultAmount = 0.0;
    if (_selectedPurchase != null) {
      defaultAmount = _selectedPurchase!.dueAmount;
    } else if (_selectedSupplier != null && _selectedSupplier!.outstandingBalance > 0) {
      defaultAmount = _selectedSupplier!.outstandingBalance;
    }

    _amountController = TextEditingController(
      text: defaultAmount > 0 ? defaultAmount.toStringAsFixed(2) : '',
    );
    _referenceController = TextEditingController();
    _notesController = TextEditingController();
  }

  @override
  void dispose() {
    _amountController.dispose();
    _referenceController.dispose();
    _notesController.dispose();
    super.dispose();
  }

  Future<void> _savePayment() async {
    if (_isSaving || !_formKey.currentState!.validate()) return;

    final symbol = Provider.of<SettingsProvider>(context, listen: false).currencySymbol;
    final suppliers = Provider.of<SupplierProvider>(context, listen: false).suppliers;
    if (_selectedSupplier == null && suppliers.isNotEmpty) {
      _selectedSupplier = suppliers.first;
    }

    final supplierId = _selectedSupplier?.id ?? _selectedPurchase?.supplierId;
    if (supplierId == null) {
      UiUtils.showTopMessage(context, 'Please select or add a supplier first.', isError: true);
      return;
    }

    final amount = double.tryParse(_amountController.text.trim()) ?? 0.0;
    if (amount <= 0) {
      UiUtils.showTopMessage(context, 'Enter a valid payment amount greater than zero.', isError: true);
      return;
    }

    final double maxDue = _selectedPurchase != null
        ? _selectedPurchase!.dueAmount
        : (_selectedSupplier?.outstandingBalance ?? 0.0);

    if (!_isAdvancePayment && maxDue > 0 && amount > maxDue + 0.01) {
      UiUtils.showTopMessage(
        context,
        'Payment amount (${Formatters.currency(amount, symbol: symbol)}) cannot exceed due amount (${Formatters.currency(maxDue, symbol: symbol)}). Enable Advance Payment if applicable.',
        isError: true,
      );
      return;
    }

    final userId = Provider.of<AuthProvider>(context, listen: false).currentUser?.id ?? 1;

    setState(() => _isSaving = true);

    try {
      await _paymentService.recordPayment(
        supplierId: supplierId,
        purchaseId: _isAdvancePayment ? null : _selectedPurchase?.id,
        amount: amount,
        paymentMethod: _paymentMethod,
        transactionReference: _referenceController.text.trim().isEmpty ? null : _referenceController.text.trim(),
        notes: _notesController.text.trim().isEmpty ? null : _notesController.text.trim(),
        userId: userId,
        isAdvance: _isAdvancePayment,
      );

      if (!mounted) return;
      await Provider.of<SupplierProvider>(context, listen: false).loadSuppliers();
      if (!mounted) return;
      await Provider.of<PurchaseProvider>(context, listen: false).loadPurchases();

      if (mounted) {
        Navigator.pop(context, true);
        UiUtils.showTopMessage(context, 'Supplier payment recorded successfully!', isError: false);
      }
    } catch (e) {
      if (mounted) {
        setState(() => _isSaving = false);
        UiUtils.showTopMessage(context, e.toString().replaceAll('Exception: ', ''), isError: true);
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

  @override
  Widget build(BuildContext context) {
    final suppliers = Provider.of<SupplierProvider>(context).suppliers;
    final purchases = Provider.of<PurchaseProvider>(context).purchases;
    final symbol = Provider.of<SettingsProvider>(context).currencySymbol;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final mediaQuery = MediaQuery.of(context);

    if (_selectedSupplier == null && suppliers.isNotEmpty) {
      if (widget.preselectedPurchase != null) {
        _selectedSupplier = suppliers.where((s) => s.id == widget.preselectedPurchase!.supplierId).firstOrNull;
      } else {
        _selectedSupplier = suppliers.first;
      }
    }

    final supplierPurchases = _selectedSupplier != null
        ? purchases.where((p) => p.supplierId == _selectedSupplier!.id && (p.dueAmount > 0 || p.id == _selectedPurchase?.id) && !p.isCancelled).toList()
        : purchases.where((p) => (p.dueAmount > 0 || p.id == _selectedPurchase?.id) && !p.isCancelled).toList();

    final bool hasMatchingSupplier = _selectedSupplier?.id != null && suppliers.any((s) => s.id == _selectedSupplier!.id);
    final int? effectiveSupplierId = hasMatchingSupplier ? _selectedSupplier!.id : null;

    final bool hasMatchingPurchase = _selectedPurchase?.id != null && supplierPurchases.any((p) => p.id == _selectedPurchase!.id);
    final int? effectivePurchaseId = hasMatchingPurchase ? _selectedPurchase!.id : null;

    return Dialog(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
      insetPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 24),
      clipBehavior: Clip.antiAlias,
      child: Container(
        width: 540,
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
                    child: const Icon(Icons.payment_rounded, color: Colors.white, size: 22),
                  ),
                  const SizedBox(width: 12),
                  const Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Record Supplier Payment',
                          style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800, color: Colors.white),
                        ),
                        Text(
                          'Settle outstanding vendor dues or record advance payments',
                          style: TextStyle(fontSize: 11.5, color: Colors.white70),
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
                      DropdownButtonFormField<int>(
                        value: effectiveSupplierId,
                        isExpanded: true,
                        decoration: _deco(labelText: 'Select Supplier *', prefixIcon: const Icon(Icons.business, size: 18)),
                        items: suppliers.map((s) {
                          final due = Formatters.currency(s.outstandingBalance, symbol: symbol);
                          return DropdownMenuItem<int>(
                            value: s.id,
                            child: Text('${s.name} (Due: $due)', overflow: TextOverflow.ellipsis),
                          );
                        }).toList(),
                        onChanged: widget.preselectedSupplier != null
                            ? null
                            : (val) {
                                if (val != null) {
                                  final supp = suppliers.firstWhere((s) => s.id == val);
                                  setState(() {
                                    _selectedSupplier = supp;
                                    _selectedPurchase = null;
                                    if (supp.outstandingBalance > 0) {
                                      _amountController.text = supp.outstandingBalance.toStringAsFixed(2);
                                    }
                                  });
                                }
                              },
                        validator: (v) => v == null ? 'Select supplier' : null,
                      ),
                      const SizedBox(height: 12),

                      CheckboxListTile(
                        contentPadding: EdgeInsets.zero,
                        title: const Text('Explicit Advance Payment (Unlinked to specific bill)', style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.bold)),
                        value: _isAdvancePayment,
                        activeColor: AppColors.primary,
                        onChanged: (val) {
                          setState(() {
                            _isAdvancePayment = val ?? false;
                            if (_isAdvancePayment) _selectedPurchase = null;
                          });
                        },
                      ),
                      const SizedBox(height: 8),

                      if (!_isAdvancePayment) ...[
                        DropdownButtonFormField<int?>(
                          value: effectivePurchaseId,
                          isExpanded: true,
                          decoration: _deco(labelText: 'Select Purchase Bill / PO (Optional)', prefixIcon: const Icon(Icons.receipt_long_outlined, size: 18)),
                          items: [
                            const DropdownMenuItem<int?>(
                              value: null,
                              child: Text('General Account Payment (Reduces total due)',overflow: TextOverflow.ellipsis),
                            ),
                            ...supplierPurchases.map((p) {
                              final due = Formatters.currency(p.dueAmount, symbol: symbol);
                              final total = Formatters.currency(p.grandTotal, symbol: symbol);
                              return DropdownMenuItem<int?>(
                                value: p.id,
                                child: Text('PO #${p.purchaseNumber} - Total $total (Due: $due)', overflow: TextOverflow.ellipsis),
                              );
                            }),
                          ],
                          onChanged: widget.preselectedPurchase != null
                              ? null
                              : (val) {
                                  if (val == null) {
                                    setState(() => _selectedPurchase = null);
                                  } else {
                                    final pur = purchases.firstWhere((p) => p.id == val);
                                    setState(() {
                                      _selectedPurchase = pur;
                                      _amountController.text = pur.dueAmount.toStringAsFixed(2);
                                    });
                                  }
                                },
                        ),
                        const SizedBox(height: 12),
                      ],

                      if (_selectedPurchase != null)
                        Container(
                          margin: const EdgeInsets.only(bottom: 12),
                          padding: const EdgeInsets.all(10),
                          decoration: BoxDecoration(
                            color: isDark ? Colors.amber.shade900.withValues(alpha: 0.25) : AppColors.warningBg,
                            borderRadius: BorderRadius.circular(10),
                            border: Border.all(color: isDark ? Colors.amber.shade700.withValues(alpha: 0.5) : AppColors.warning.withValues(alpha: 0.4)),
                          ),
                          child: Row(
                            children: [
                              Expanded(
                                child: Text(
                                  'Purchase #${_selectedPurchase!.purchaseNumber} Due:',
                                  style: TextStyle(
                                    fontWeight: FontWeight.bold,
                                    fontSize: 12,
                                    color: isDark ? Colors.amber.shade200 : Colors.brown.shade900,
                                  ),
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ),
                              const SizedBox(width: 8),
                              Text(
                                Formatters.currency(_selectedPurchase!.dueAmount, symbol: symbol),
                                style: TextStyle(
                                  fontWeight: FontWeight.w900,
                                  fontSize: 13.5,
                                  color: isDark ? Colors.amber.shade300 : AppColors.danger,
                                ),
                              ),
                            ],
                          ),
                        ),

                      LayoutBuilder(builder: (context, constraints) {
                        final amountField = TextFormField(
                          controller: _amountController,
                          keyboardType: const TextInputType.numberWithOptions(decimal: true),
                          decoration: _deco(labelText: 'Payment Amount ($symbol) *', prefixIcon: const Icon(Icons.payments_outlined, size: 18)),
                          validator: (v) {
                            if (v == null || v.trim().isEmpty) return 'Enter amount';
                            final val = double.tryParse(v.trim());
                            if (val == null || val <= 0) return 'Invalid amount';
                            return null;
                          },
                        );
                        final methodField = DropdownButtonFormField<String>(
                          initialValue: _paymentMethod,
                          isExpanded: true,
                          decoration: _deco(labelText: 'Payment Method', prefixIcon: const Icon(Icons.payment, size: 18)),
                          items: _paymentMethods.map((m) => DropdownMenuItem(value: m, child: Text(m))).toList(),
                          onChanged: (val) {
                            if (val != null) setState(() => _paymentMethod = val);
                          },
                        );

                        if (constraints.maxWidth < 430) {
                          return Column(
                            children: [
                              amountField,
                              const SizedBox(height: 12),
                              methodField,
                            ],
                          );
                        }
                        return Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Expanded(child: amountField),
                            const SizedBox(width: 12),
                            Expanded(child: methodField),
                          ],
                        );
                      }),
                      const SizedBox(height: 12),

                      TextFormField(
                        controller: _referenceController,
                        decoration: _deco(labelText: 'Transaction Reference / Cheque # / UTR', hintText: 'e.g. UTR12345678', prefixIcon: const Icon(Icons.confirmation_number, size: 18)),
                      ),
                      const SizedBox(height: 12),

                      TextFormField(
                        controller: _notesController,
                        maxLines: 2,
                        decoration: _deco(labelText: 'Notes / Remarks', hintText: 'Payment remarks or bank details...', prefixIcon: const Icon(Icons.notes, size: 18)),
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
                    onPressed: _isSaving ? null : () => Navigator.pop(context),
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
                    icon: _isSaving
                        ? const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(color: Colors.white, strokeWidth: 2))
                        : const Icon(Icons.payment),
                    label: Text(_isSaving ? 'Recording...' : 'Record Payment', style: const TextStyle(fontWeight: FontWeight.bold)),
                    onPressed: _isSaving ? null : _savePayment,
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
