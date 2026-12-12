import 'dart:io';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../core/constants/app_colors.dart';
import '../../models/product_model.dart';
import '../../providers/auth_provider.dart';
import '../../providers/inventory_provider.dart';
import '../../providers/notification_provider.dart';
import '../../providers/product_provider.dart';
import '../../services/damaged_stock_service.dart';

class DamagedStockDialog extends StatefulWidget {
  final ProductModel? preSelectedProduct;

  const DamagedStockDialog({super.key, this.preSelectedProduct});

  static Future<void> show(BuildContext context, {ProductModel? product}) async {
    await showDialog(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => DamagedStockDialog(preSelectedProduct: product),
    );
  }

  @override
  State<DamagedStockDialog> createState() => _DamagedStockDialogState();
}

class _DamagedStockDialogState extends State<DamagedStockDialog> {
  final _formKey = GlobalKey<FormState>();
  final DamagedStockService _damagedService = DamagedStockService();

  int? _selectedProductId;
  late TextEditingController _quantityController;
  late TextEditingController _notesController;

  String _selectedReason = '🔥 Heat / Perishable Spoilage (Garam / Kharab Stock)';
  bool _isSaving = false;

  final List<String> _spoilageReasons = [
    '🔥 Heat / Perishable Spoilage (Garam / Kharab Stock)',
    '💔 Physical Damage / Breakage',
    '⏳ Expired Product',
    '📦 Transit / Packaging Damage',
    '🔍 Stock Audit Loss / Discrepancy',
  ];

  @override
  void initState() {
    super.initState();
    _selectedProductId = widget.preSelectedProduct?.id;
    _quantityController = TextEditingController(text: '1');
    _notesController = TextEditingController();
  }

  @override
  void dispose() {
    _quantityController.dispose();
    _notesController.dispose();
    super.dispose();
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
      child: img == null
          ? Icon(Icons.inventory_2_rounded, size: radius, color: AppColors.primary)
          : null,
    );
  }

  void _submit() async {
    if (_isSaving || !_formKey.currentState!.validate() || _selectedProductId == null) {
      if (_selectedProductId == null) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Please select a product.'),
            backgroundColor: AppColors.danger,
          ),
        );
      }
      return;
    }

    final qty = double.tryParse(_quantityController.text.trim()) ?? 0.0;
    if (qty <= 0) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Enter a valid quantity greater than 0.'),
          backgroundColor: AppColors.danger,
        ),
      );
      return;
    }

    setState(() => _isSaving = true);

    try {
      final auth = Provider.of<AuthProvider>(context, listen: false);
      final productProvider = Provider.of<ProductProvider>(context, listen: false);
      final invProvider = Provider.of<InventoryProvider>(context, listen: false);
      final notifProvider = Provider.of<NotificationProvider>(context, listen: false);

      final userId = auth.currentUser?.id ?? 1;
      final userName = auth.currentUser?.name ?? 'User';

      await _damagedService.logDamagedStock(
        productId: _selectedProductId!,
        quantity: qty,
        reason: _selectedReason,
        notes: _notesController.text.trim().isEmpty ? null : _notesController.text.trim(),
        userId: userId,
        userName: userName,
      );

      if (!mounted) return;
      Navigator.pop(context);

      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            'Damaged/Spoiled stock adjustment recorded ($qty units deducted) & sent to Admin.',
          ),
          backgroundColor: AppColors.success,
        ),
      );

      productProvider.loadProducts();
      invProvider.loadTransactions();
      notifProvider.refresh();
    } catch (e) {
      if (!mounted) return;
      setState(() => _isSaving = false);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(e.toString().replaceAll('Exception: ', '')),
          backgroundColor: AppColors.danger,
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final productProvider = Provider.of<ProductProvider>(context);
    final products = productProvider.products;

    if (_selectedProductId == null && products.isNotEmpty) {
      _selectedProductId = products.first.id;
    }

    final selectedProduct = products.firstWhere(
      (p) => p.id == _selectedProductId,
      orElse: () => products.first,
    );

    return AlertDialog(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
      title: Row(
        children: [
          Container(
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(
              color: Colors.deepOrange.withValues(alpha: 0.15),
              borderRadius: BorderRadius.circular(12),
            ),
            child: const Icon(
              Icons.warning_rounded,
              color: Colors.deepOrange,
              size: 24,
            ),
          ),
          const SizedBox(width: 12),
          const Expanded(
            child: Text(
              'Damaged / Spoiled Stock Report',
              style: TextStyle(fontWeight: FontWeight.w800, fontSize: 16.5),
            ),
          ),
        ],
      ),
      content: SizedBox(
        width: 440,
        child: SingleChildScrollView(
          child: Form(
            key: _formKey,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'Record product damage, heat spoilage, or expiration to deduct stock & notify Admin.',
                  style: TextStyle(fontSize: 12, color: Colors.grey),
                ),
                const SizedBox(height: 16),
                // Product Dropdown with Image Preview
                DropdownButtonFormField<int>(
                  value: _selectedProductId,
                  isExpanded: true,
                  decoration: InputDecoration(
                    labelText: 'Select Product *',
                    prefixIcon: const Icon(Icons.inventory_2_outlined),
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                    isDense: true,
                  ),
                  items: products.map((p) {
                    return DropdownMenuItem<int>(
                      value: p.id,
                      child: Row(
                        children: [
                          _productAvatar(p.imagePath, 14),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Text(
                              '${p.name} (${p.currentStock.toStringAsFixed(0)} ${p.unit})',
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(fontSize: 13),
                            ),
                          ),
                        ],
                      ),
                    );
                  }).toList(),
                  onChanged: (val) {
                    if (val != null) setState(() => _selectedProductId = val);
                  },
                ),
                const SizedBox(height: 12),
                // Selected Product Thumbnail Card
                Container(
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: AppColors.primary.withValues(alpha: 0.05),
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(
                      color: AppColors.primary.withValues(alpha: 0.2),
                    ),
                  ),
                  child: Row(
                    children: [
                      _productAvatar(selectedProduct.imagePath, 22),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                              Text(
                                selectedProduct.name,
                                style: const TextStyle(
                                  fontWeight: FontWeight.w800,
                                  fontSize: 13.5,
                                ),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                              ),
                              Text(
                                'SKU: ${selectedProduct.sku} • Available: ${selectedProduct.currentStock.toStringAsFixed(0)} ${selectedProduct.unit}',
                                style: TextStyle(
                                  fontSize: 11.5,
                                  color: selectedProduct.currentStock <= 0
                                      ? AppColors.danger
                                      : AppColors.success,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                const SizedBox(height: 14),
                // Reason Dropdown
                DropdownButtonFormField<String>(
                  value: _selectedReason,
                  isExpanded: true,
                  decoration: InputDecoration(
                    labelText: 'Damage / Spoilage Reason *',
                    prefixIcon: const Icon(Icons.psychology_alt_outlined),
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                    isDense: true,
                  ),
                  items: _spoilageReasons.map((r) {
                    return DropdownMenuItem<String>(
                      value: r,
                      child: Text(
                        r,
                        style: const TextStyle(fontSize: 13),
                        overflow: TextOverflow.ellipsis,
                      ),
                    );
                  }).toList(),
                  onChanged: (val) {
                    if (val != null) setState(() => _selectedReason = val);
                  },
                ),
                const SizedBox(height: 14),
                // Quantity Field
                TextFormField(
                  controller: _quantityController,
                  keyboardType: const TextInputType.numberWithOptions(
                    decimal: true,
                  ),
                  decoration: InputDecoration(
                    labelText: 'Damaged Quantity * (${selectedProduct.unit})',
                    prefixIcon: const Icon(Icons.remove_circle_outline),
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                    isDense: true,
                  ),
                  validator: (v) {
                    if (v == null || double.tryParse(v.trim()) == null) {
                      return 'Enter a valid quantity';
                    }
                    return null;
                  },
                ),
                const SizedBox(height: 14),
                // Notes Field
                TextFormField(
                  controller: _notesController,
                  maxLines: 2,
                  decoration: InputDecoration(
                    labelText: 'Audit Remarks / Details (Optional)',
                    hintText: 'e.g., Spoiled due to heat, broken packaging during handling...',
                    prefixIcon: const Icon(Icons.note_alt_outlined),
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                    isDense: true,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: _isSaving ? null : () => Navigator.pop(context),
          child: const Text('Cancel'),
        ),
        ElevatedButton.icon(
          style: ElevatedButton.styleFrom(
            backgroundColor: Colors.deepOrange,
            foregroundColor: Colors.white,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(12),
            ),
          ),
          icon: _isSaving
              ? const SizedBox(
                  width: 16,
                  height: 16,
                  child: CircularProgressIndicator(
                    strokeWidth: 2,
                    color: Colors.white,
                  ),
                )
              : const Icon(Icons.send_rounded),
          label: Text(_isSaving ? 'Submitting...' : 'Submit & Notify Admin'),
          onPressed: _isSaving ? null : _submit,
        ),
      ],
    );
  }
}
