import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../core/constants/app_colors.dart';
import '../../core/database/database_helper.dart';
import '../../models/product_model.dart';
import '../../models/purchase_model.dart';
import '../../providers/auth_provider.dart';
import '../../providers/purchase_provider.dart';
import '../../services/purchase_service.dart';

class AutoRestockDialog extends StatefulWidget {
  const AutoRestockDialog({super.key});

  @override
  State<AutoRestockDialog> createState() => _AutoRestockDialogState();
}

class _AutoRestockDialogState extends State<AutoRestockDialog> {
  final PurchaseService _purchaseService = PurchaseService();
  bool _isLoading = true;
  bool _isGenerating = false;
  List<Map<String, dynamic>> _lowStockItems = [];

  @override
  void initState() {
    super.initState();
    _loadLowStockItems();
  }

  Future<void> _loadLowStockItems() async {
    setState(() => _isLoading = true);
    try {
      final db = await DatabaseHelper.instance.database;
      final products = await db.query(
        'products',
        where: 'is_deleted = 0 AND current_stock <= min_stock',
      );

      final List<Map<String, dynamic>> items = [];
      for (final pMap in products) {
        final p = ProductModel.fromMap(pMap);
        final supps = await db.query(
          'product_suppliers',
          where: 'product_id = ?',
          whereArgs: [p.id],
          orderBy: 'is_preferred DESC, id ASC',
          limit: 1,
        );

        int supplierId = 1;
        String supplierName = 'Default Supplier';
        if (supps.isNotEmpty) {
          supplierId = supps.first['supplier_id'] as int;
          final sRes = await db.query('suppliers', where: 'id = ?', whereArgs: [supplierId]);
          if (sRes.isNotEmpty) {
            supplierName = sRes.first['name'] as String? ?? 'Supplier';
          }
        } else {
          final allSupps = await db.query('suppliers', where: 'is_deleted = 0', limit: 1);
          if (allSupps.isNotEmpty) {
            supplierId = allSupps.first['id'] as int;
            supplierName = allSupps.first['name'] as String? ?? 'Supplier';
          }
        }

        final suggestedQty = math.max(10.0, (p.minStock * 2) - p.currentStock);

        items.add({
          'product': p,
          'supplier_id': supplierId,
          'supplier_name': supplierName,
          'suggested_qty': suggestedQty,
          'controller': TextEditingController(text: suggestedQty.toStringAsFixed(0)),
        });
      }

      if (mounted) {
        setState(() {
          _lowStockItems = items;
          _isLoading = false;
        });
      }
    } catch (e) {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  Future<void> _generatePurchaseOrders() async {
    if (_lowStockItems.isEmpty) return;
    setState(() => _isGenerating = true);

    try {
      final userId = Provider.of<AuthProvider>(context, listen: false).currentUser?.id ?? 1;

      final Map<int, List<Map<String, dynamic>>> grouped = {};
      for (final item in _lowStockItems) {
        final suppId = item['supplier_id'] as int;
        grouped.putIfAbsent(suppId, () => []).add(item);
      }

      int createdCount = 0;
      final nowStr = DateTime.now().toIso8601String();

      for (final entry in grouped.entries) {
        final suppId = entry.key;
        final entries = entry.value;

        final purchaseItems = <PurchaseItemModel>[];
        double totalAmount = 0.0;

        for (final e in entries) {
          final p = e['product'] as ProductModel;
          final ctrl = e['controller'] as TextEditingController;
          final qty = double.tryParse(ctrl.text.trim()) ?? e['suggested_qty'] as double;
          if (qty <= 0) continue;

          final itemSub = qty * p.purchasePrice;
          final itemTax = itemSub * (p.gstRate / 100);
          final itemTotal = itemSub + itemTax;

          totalAmount += itemTotal;

          purchaseItems.add(
            PurchaseItemModel(
              productId: p.id!,
              productName: p.name,
              productSku: p.sku,
              quantityOrdered: qty,
              quantityReceived: 0.0,
              purchasePrice: p.purchasePrice,
              gstRate: p.gstRate,
              discount: 0.0,
              totalAmount: itemTotal,
            ),
          );
        }

        if (purchaseItems.isEmpty) continue;

        final poNumber = 'PO-RESTOCK-${DateTime.now().millisecondsSinceEpoch.toString().substring(7)}';

        final purchase = PurchaseModel(
          purchaseNumber: poNumber,
          invoiceNumber: poNumber,
          supplierId: suppId,
          purchaseDate: nowStr.split('T').first,
          purchaseStatus: 'Ordered',
          paymentStatus: 'Unpaid',
          subtotal: totalAmount,
          tax: 0.0,
          discount: 0.0,
          grandTotal: totalAmount,
          paidAmount: 0.0,
          notes: 'Auto-generated Restock Order for Low Stock items',
          createdBy: userId,
          createdAt: nowStr,
          updatedAt: nowStr,
          items: purchaseItems,
        );

        await _purchaseService.createPurchase(purchase, purchaseItems);
        createdCount++;
      }

      if (mounted) {
        await Provider.of<PurchaseProvider>(context, listen: false).loadPurchases();
        Navigator.pop(context, true);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Successfully generated $createdCount Purchase Order(s) for low stock items!'),
            backgroundColor: AppColors.success,
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        setState(() => _isGenerating = false);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(e.toString().replaceAll('Exception: ', '')), backgroundColor: AppColors.danger),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;

    return Dialog(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
      insetPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 24),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 720, maxHeight: 600),
        child: Column(
          children: [
            Container(
              padding: const EdgeInsets.all(18),
              decoration: const BoxDecoration(
                color: AppColors.primary,
                borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
              ),
              child: Row(
                children: [
                  const Icon(Icons.auto_awesome_rounded, color: Colors.white, size: 24),
                  const SizedBox(width: 12),
                  const Expanded(
                    child: Text(
                      'Auto-Restock Purchase Order Generator',
                      style: TextStyle(fontSize: 17, fontWeight: FontWeight.bold, color: Colors.white),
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
              child: _isLoading
                  ? const Center(child: CircularProgressIndicator())
                  : _lowStockItems.isEmpty
                      ? Center(
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(Icons.check_circle_outline_rounded, size: 56, color: AppColors.success.withValues(alpha: 0.8)),
                              const SizedBox(height: 12),
                              const Text(
                                'All products have healthy stock levels!',
                                style: TextStyle(fontWeight: FontWeight.bold, fontSize: 15),
                              ),
                              const SizedBox(height: 4),
                              const Text(
                                'No low stock or out-of-stock items require restocking right now.',
                                style: TextStyle(color: Colors.grey, fontSize: 12),
                                textAlign: TextAlign.center,
                              ),
                            ],
                          ),
                        )
                      : ListView.separated(
                          padding: const EdgeInsets.all(16),
                          itemCount: _lowStockItems.length,
                          separatorBuilder: (_, __) => const SizedBox(height: 10),
                          itemBuilder: (ctx, idx) {
                            final item = _lowStockItems[idx];
                            final p = item['product'] as ProductModel;
                            final supplierName = item['supplier_name'] as String;
                            final ctrl = item['controller'] as TextEditingController;

                            return Container(
                              padding: const EdgeInsets.all(12),
                              decoration: BoxDecoration(
                                color: isDark ? Colors.white.withValues(alpha: 0.04) : Colors.grey.shade50,
                                borderRadius: BorderRadius.circular(12),
                                border: Border.all(color: isDark ? Colors.white10 : Colors.grey.shade300),
                              ),
                              child: Row(
                                children: [
                                  Expanded(
                                    flex: 3,
                                    child: Column(
                                      crossAxisAlignment: CrossAxisAlignment.start,
                                      children: [
                                        Text(p.name, style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 13.5)),
                                        const SizedBox(height: 2),
                                        Text('Supplier: $supplierName | SKU: ${p.sku}', style: const TextStyle(fontSize: 11, color: Colors.grey)),
                                        const SizedBox(height: 4),
                                        Text(
                                          'Current Stock: ${p.currentStock} ${p.unit} (Min: ${p.minStock})',
                                          style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w700, color: p.currentStock == 0 ? AppColors.danger : AppColors.warning),
                                        ),
                                      ],
                                    ),
                                  ),
                                  const SizedBox(width: 12),
                                  SizedBox(
                                    width: 110,
                                    child: TextField(
                                      controller: ctrl,
                                      keyboardType: const TextInputType.numberWithOptions(decimal: true),
                                      decoration: InputDecoration(
                                        labelText: 'Order Qty',
                                        isDense: true,
                                        border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            );
                          },
                        ),
            ),
            Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: Theme.of(context).cardColor,
                border: Border(top: BorderSide(color: isDark ? Colors.white10 : Colors.grey.shade300)),
              ),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.end,
                children: [
                  TextButton(
                    onPressed: () => Navigator.pop(context),
                    child: const Text('Cancel'),
                  ),
                  const SizedBox(width: 12),
                  ElevatedButton.icon(
                    style: ElevatedButton.styleFrom(
                      backgroundColor: AppColors.success,
                      foregroundColor: Colors.white,
                      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                    ),
                    icon: _isGenerating
                        ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(color: Colors.white, strokeWidth: 2))
                        : const Icon(Icons.playlist_add_check_rounded),
                    label: Text(_isGenerating ? 'Generating...' : 'Generate Purchase Orders (${_lowStockItems.length})'),
                    onPressed: _isGenerating || _lowStockItems.isEmpty ? null : _generatePurchaseOrders,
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
