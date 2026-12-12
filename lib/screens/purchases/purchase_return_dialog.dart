import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../core/constants/app_colors.dart';
import '../../core/utils/formatters.dart';
import '../../models/purchase_model.dart';
import '../../models/purchase_return_model.dart';
import '../../providers/auth_provider.dart';
import '../../providers/product_provider.dart';
import '../../providers/purchase_provider.dart';
import '../../providers/settings_provider.dart';
import '../../providers/supplier_provider.dart';
import '../../services/purchase_return_service.dart';

class PurchaseReturnDialog extends StatefulWidget {
  final PurchaseModel purchase;

  const PurchaseReturnDialog({super.key, required this.purchase});

  @override
  State<PurchaseReturnDialog> createState() => _PurchaseReturnDialogState();
}

class _PurchaseReturnDialogState extends State<PurchaseReturnDialog> {
  final _formKey = GlobalKey<FormState>();
  final PurchaseReturnService _returnService = PurchaseReturnService();

  late TextEditingController _creditNoteController;
  late TextEditingController _notesController;

  final Map<int, TextEditingController> _returnQtyControllers = {};
  final Map<int, TextEditingController> _reasonControllers = {};

  String _refundMethod = 'Account Credit';
  bool _isSaving = false;

  @override
  void initState() {
    super.initState();
    _creditNoteController = TextEditingController();
    _notesController = TextEditingController();

    for (int i = 0; i < widget.purchase.items.length; i++) {
      _returnQtyControllers[i] = TextEditingController(text: '0');
      _reasonControllers[i] = TextEditingController(text: 'Damaged / Defective Goods');
    }
  }

  @override
  void dispose() {
    _creditNoteController.dispose();
    _notesController.dispose();
    for (var c in _returnQtyControllers.values) {
      c.dispose();
    }
    for (var c in _reasonControllers.values) {
      c.dispose();
    }
    super.dispose();
  }

  void _saveReturn() async {
    if (!_formKey.currentState!.validate()) return;

    final userId = Provider.of<AuthProvider>(context, listen: false).currentUser?.id ?? 1;
    final nowStr = DateTime.now().toIso8601String().split('T').first;

    List<PurchaseReturnItemModel> returnItems = [];

    for (int i = 0; i < widget.purchase.items.length; i++) {
      final item = widget.purchase.items[i];
      final qtyText = _returnQtyControllers[i]?.text.trim() ?? '0';
      final returnQty = double.tryParse(qtyText) ?? 0.0;

      if (returnQty > 0) {
        final reason = _reasonControllers[i]?.text.trim();
        final itemSub = returnQty * item.purchasePrice;
        final tax = itemSub * (item.gstRate / 100);
        final total = itemSub + tax;

        returnItems.add(PurchaseReturnItemModel(
          productId: item.productId,
          productName: item.productName,
          productSku: item.productSku,
          returnQuantity: returnQty,
          unitPrice: item.purchasePrice,
          taxAmount: tax,
          totalAmount: total,
          returnReason: reason,
        ));
      }
    }

    if (returnItems.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Enter a return quantity greater than zero for at least one item.'), backgroundColor: AppColors.danger),
      );
      return;
    }

    setState(() => _isSaving = true);

    try {
      await _returnService.createPurchaseReturn(
        purchaseId: widget.purchase.id!,
        supplierId: widget.purchase.supplierId,
        returnDate: nowStr,
        returnItems: returnItems,
        creditNoteNumber: _creditNoteController.text.trim().isEmpty ? null : _creditNoteController.text.trim(),
        notes: _notesController.text.trim().isEmpty ? null : _notesController.text.trim(),
        userId: userId,
        refundMethod: _refundMethod,
      );

      if (mounted) {
        await Provider.of<PurchaseProvider>(context, listen: false).loadPurchases();
        await Provider.of<SupplierProvider>(context, listen: false).loadSuppliers();

        Navigator.pop(context, true);
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Purchase return processed successfully & stock updated!'), backgroundColor: AppColors.success),
        );
      }
    } catch (e) {
      if (mounted) {
        setState(() => _isSaving = false);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(e.toString().replaceAll('Exception: ', '')), backgroundColor: AppColors.danger),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final symbol = Provider.of<SettingsProvider>(context).currencySymbol;
    final isDark = Theme.of(context).brightness == Brightness.dark;

    final itemBg = isDark ? Colors.white.withValues(alpha: 0.05) : Colors.grey.shade50;
    final itemBorder = isDark ? Colors.white10 : Colors.grey.shade300;
    final titleColor = isDark ? Colors.white : Colors.black87;
    final subColor = isDark ? Colors.grey.shade400 : Colors.grey.shade700;

    return Dialog(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      insetPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 20),
      clipBehavior: Clip.antiAlias,
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxWidth: 680,
          maxHeight: MediaQuery.of(context).size.height * 0.85,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              padding: const EdgeInsets.fromLTRB(20, 14, 12, 14),
              decoration: const BoxDecoration(
                gradient: LinearGradient(
                  colors: [
                    AppColors.danger,
                    Color(0xFF881337),
                  ],
                ),
              ),
              child: Row(
                children: [
                  const Icon(Icons.assignment_return_rounded, color: Colors.white, size: 22),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Process Purchase Return - PO #${widget.purchase.purchaseNumber}',
                          style: const TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.w800,
                            color: Colors.white,
                          ),
                          overflow: TextOverflow.ellipsis,
                        ),
                        const SizedBox(height: 2),
                        Text(
                          'Return stock to vendor & settle refund or ledger credit',
                          style: TextStyle(
                            fontSize: 11,
                            color: Colors.white.withValues(alpha: 0.85),
                          ),
                          overflow: TextOverflow.ellipsis,
                        ),
                      ],
                    ),
                  ),
                  IconButton(
                    icon: const Icon(Icons.close, color: Colors.white),
                    onPressed: () => Navigator.pop(context),
                  ),
                ],
              ),
            ),
            Expanded(
              child: SingleChildScrollView(
                padding: const EdgeInsets.all(16),
                child: Form(
                  key: _formKey,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Supplier: ${widget.purchase.supplierName ?? "Supplier"}',
                        style: TextStyle(fontWeight: FontWeight.bold, fontSize: 13, color: titleColor),
                      ),
                      const SizedBox(height: 12),
                      Row(
                        children: [
                          Expanded(
                            child: TextFormField(
                              controller: _creditNoteController,
                              decoration: const InputDecoration(
                                labelText: 'Credit Note Number',
                                hintText: 'e.g. CN-2025-001',
                                prefixIcon: Icon(Icons.receipt_long, size: 20),
                              ),
                            ),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: DropdownButtonFormField<String>(
                              initialValue: _refundMethod,
                              isExpanded: true,
                              decoration: const InputDecoration(
                                labelText: 'Refund Settlement Method',
                                prefixIcon: Icon(Icons.payments_outlined, size: 20),
                              ),
                              items: const [
                                DropdownMenuItem(
                                  value: 'Account Credit',
                                  child: Text('Account Credit (Adjust in Future Purchases)', overflow: TextOverflow.ellipsis),
                                ),
                                DropdownMenuItem(
                                  value: 'Cash',
                                  child: Text('Cash Refund Received (Add to Cash Box)', overflow: TextOverflow.ellipsis),
                                ),
                                DropdownMenuItem(
                                  value: 'Bank',
                                  child: Text('Bank / UPI Refund Received', overflow: TextOverflow.ellipsis),
                                ),
                              ],
                              onChanged: (val) {
                                if (val != null) setState(() => _refundMethod = val);
                              },
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 12),
                      TextFormField(
                        controller: _notesController,
                        decoration: const InputDecoration(
                          labelText: 'Return Notes / Reason',
                          hintText: 'e.g. Quality defect or damaged items',
                        ),
                      ),
                      const SizedBox(height: 16),
                      Text(
                        'Select Purchased Items to Return:',
                        style: TextStyle(fontWeight: FontWeight.bold, fontSize: 14, color: titleColor),
                      ),
                      const SizedBox(height: 8),
                      ListView.separated(
                        shrinkWrap: true,
                        physics: const NeverScrollableScrollPhysics(),
                        itemCount: widget.purchase.items.length,
                        separatorBuilder: (_, __) => const SizedBox(height: 10),
                        itemBuilder: (ctx, idx) {
                          final item = widget.purchase.items[idx];
                          final qtyController = _returnQtyControllers[idx];
                          final reasonController = _reasonControllers[idx];

                          final productProvider = Provider.of<ProductProvider>(context, listen: false);
                          final product = productProvider.products.where((p) => p.id == item.productId).firstOrNull;
                          final currentStock = product?.currentStock ?? 0.0;

                          final purchasedQty = item.quantityReceived > 0
                              ? item.quantityReceived
                              : (item.quantityOrdered > 0 ? item.quantityOrdered : item.quantity);
                          final maxReturnable = math.min(purchasedQty, currentStock);

                          return Container(
                            padding: const EdgeInsets.all(12),
                            decoration: BoxDecoration(
                              color: itemBg,
                              borderRadius: BorderRadius.circular(10),
                              border: Border.all(color: itemBorder),
                            ),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Row(
                                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                  children: [
                                    Expanded(
                                      child: Text(
                                        item.productName ?? 'Product #${item.productId}',
                                        style: TextStyle(fontWeight: FontWeight.bold, fontSize: 13, color: titleColor),
                                        overflow: TextOverflow.ellipsis,
                                      ),
                                    ),
                                    Container(
                                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                                      decoration: BoxDecoration(
                                        color: AppColors.primary.withValues(alpha: 0.12),
                                        borderRadius: BorderRadius.circular(8),
                                      ),
                                      child: Text(
                                        'Max Returnable: $maxReturnable pcs',
                                        style: const TextStyle(fontWeight: FontWeight.w800, color: AppColors.primary, fontSize: 11),
                                      ),
                                    ),
                                  ],
                                ),
                                const SizedBox(height: 4),
                                Text(
                                  'Unit Cost: ${Formatters.currency(item.purchasePrice, symbol: symbol)} | GST: ${item.gstRate}%',
                                  style: TextStyle(fontSize: 11, color: subColor),
                                ),
                                const SizedBox(height: 8),
                                Row(
                                  children: [
                                    Expanded(
                                      flex: 2,
                                      child: TextFormField(
                                        controller: qtyController,
                                        enabled: maxReturnable > 0,
                                        keyboardType: const TextInputType.numberWithOptions(decimal: true),
                                        decoration: InputDecoration(
                                          labelText: maxReturnable > 0 ? 'Return Qty (Max: $maxReturnable)' : 'Not Eligible (0)',
                                          isDense: true,
                                        ),
                                      ),
                                    ),
                                    const SizedBox(width: 8),
                                    Expanded(
                                      flex: 3,
                                      child: TextFormField(
                                        controller: reasonController,
                                        enabled: maxReturnable > 0,
                                        decoration: const InputDecoration(
                                          labelText: 'Reason for Return',
                                          isDense: true,
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                              ],
                            ),
                          );
                        },
                      ),
                    ],
                  ),
                ),
              ),
            ),
            const Divider(height: 1),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.end,
                children: [
                  OutlinedButton(
                    onPressed: _isSaving ? null : () => Navigator.pop(context),
                    child: const Text('Cancel'),
                  ),
                  const SizedBox(width: 12),
                  ElevatedButton(
                    style: ElevatedButton.styleFrom(
                      backgroundColor: AppColors.danger,
                      foregroundColor: Colors.white,
                    ),
                    onPressed: _isSaving ? null : _saveReturn,
                    child: _isSaving
                        ? const SizedBox(
                            width: 18,
                            height: 18,
                            child: CircularProgressIndicator(color: Colors.white, strokeWidth: 2),
                          )
                        : const Text('Confirm Purchase Return'),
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
