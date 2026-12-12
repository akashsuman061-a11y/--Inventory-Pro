import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../components/app_layout.dart';
import '../../core/constants/app_colors.dart';
import '../../core/utils/formatters.dart';
import '../../providers/auth_provider.dart';
import '../../providers/product_provider.dart';
import '../../routes/app_routes.dart';
import '../../core/database/database_helper.dart';

class StaffReceivingScreen extends StatefulWidget {
  const StaffReceivingScreen({super.key});

  @override
  State<StaffReceivingScreen> createState() => _StaffReceivingScreenState();
}

class _StaffReceivingScreenState extends State<StaffReceivingScreen> with SingleTickerProviderStateMixin {
  late TabController _tabController;
  bool _isLoading = false;
  List<Map<String, dynamic>> _expectedItems = [];
  List<Map<String, dynamic>> _receivingHistory = [];

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 2, vsync: this);
    _loadReceivingData();
  }

  @override
  void dispose() {
    _tabController.dispose();
    super.dispose();
  }

  Future<void> _loadReceivingData() async {
    setState(() => _isLoading = true);
    try {
      final db = await DatabaseHelper.instance.database;

      // Load expected items from active purchase orders
      final expected = await db.rawQuery('''
        SELECT poi.*, po.order_number, po.expected_arrival_date, p.name as product_name, p.sku, p.image_path, s.name as supplier_name
        FROM purchase_order_items poi
        INNER JOIN purchase_orders po ON poi.purchase_order_id = po.id
        LEFT JOIN products p ON poi.product_id = p.id
        LEFT JOIN suppliers s ON po.supplier_id = s.id
        WHERE po.status IN ('ordered', 'partially_received')
      ''');

      // Load receiving history
      final history = await db.rawQuery('''
        SELECT rr.*, p.name as product_name, po.order_number
        FROM receiving_records rr
        LEFT JOIN purchase_orders po ON rr.purchase_order_id = po.id
        LEFT JOIN products p ON rr.product_id = p.id
        ORDER BY rr.created_at DESC
      ''');

      setState(() {
        _expectedItems = expected;
        _receivingHistory = history;
        _isLoading = false;
      });
    } catch (e) {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  Future<void> _createTestShipment() async {
    final db = await DatabaseHelper.instance.database;
    final now = DateTime.now().toIso8601String();
    final orderNum = 'PO-${DateTime.now().millisecondsSinceEpoch.toString().substring(6)}';
    final poId = await db.insert('purchase_orders', {
      'order_number': orderNum,
      'supplier_id': 1,
      'status': 'ordered',
      'expected_arrival_date': DateTime.now().add(const Duration(days: 2)).toIso8601String().substring(0, 10),
      'total_amount': 2000.0,
      'created_by': 1,
      'created_at': now,
      'updated_at': now,
    });

    final prods = await db.query('products', limit: 2, where: 'is_deleted = 0');
    if (prods.isNotEmpty) {
      for (var p in prods) {
        final prodId = p['id'] as int;
        final price = (p['purchase_price'] as num? ?? 15.0).toDouble();
        await db.insert('purchase_order_items', {
          'purchase_order_id': poId,
          'product_id': prodId,
          'ordered_qty': 30.0,
          'received_qty': 0.0,
          'damaged_qty': 0.0,
          'purchase_price': price > 0 ? price : 20.0,
        });
      }
    }
    await _loadReceivingData();
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Test shipment created successfully!'), backgroundColor: AppColors.success),
      );
    }
  }

  void _showReceiveDialog(Map<String, dynamic> item) {
    final qtyCtrl = TextEditingController(text: '${(item['ordered_qty'] as num) - (item['received_qty'] as num)}');
    final damagedCtrl = TextEditingController(text: '0');
    final notesCtrl = TextEditingController();

    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        title: Text('Confirm Arrival: ${item['product_name']}'),
        content: SizedBox(
          width: 400,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text('Order #: ${item['order_number']} | Ordered: ${item['ordered_qty']} | Remaining: ${(item['ordered_qty'] as num) - (item['received_qty'] as num)}'),
              const SizedBox(height: 12),
              TextField(
                controller: qtyCtrl,
                keyboardType: const TextInputType.numberWithOptions(decimal: true),
                decoration: const InputDecoration(labelText: 'Received Quantity *', prefixIcon: Icon(Icons.check_circle)),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: damagedCtrl,
                keyboardType: const TextInputType.numberWithOptions(decimal: true),
                decoration: const InputDecoration(labelText: 'Damaged / Missing Quantity', prefixIcon: Icon(Icons.warning)),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: notesCtrl,
                decoration: const InputDecoration(labelText: 'Inspection Notes / Remarks', prefixIcon: Icon(Icons.note)),
              ),
            ],
          ),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
          ElevatedButton(
            style: ElevatedButton.styleFrom(backgroundColor: AppColors.success, foregroundColor: Colors.white),
            onPressed: () async {
              final recQty = double.tryParse(qtyCtrl.text) ?? 0.0;
              final damQty = double.tryParse(damagedCtrl.text) ?? 0.0;
              if (recQty <= 0) return;

              final auth = Provider.of<AuthProvider>(context, listen: false);
              final productProvider = Provider.of<ProductProvider>(context, listen: false);
              final scaffoldMessenger = ScaffoldMessenger.of(context);
              final db = await DatabaseHelper.instance.database;
              final now = DateTime.now().toIso8601String();

              await db.transaction((txn) async {
                final poId = item['purchase_order_id'] as int;
                final prodId = item['product_id'] as int;

                // 1. Insert receiving record
                await txn.insert('receiving_records', {
                  'purchase_order_id': poId,
                  'product_id': prodId,
                  'received_qty': recQty,
                  'damaged_qty': damQty,
                  'missing_qty': 0.0,
                  'staff_id': auth.currentUser?.id ?? 1,
                  'staff_name': auth.currentUser?.name ?? 'Staff',
                  'notes': notesCtrl.text.trim().isNotEmpty ? notesCtrl.text.trim() : 'Received by staff',
                  'created_at': now,
                });

                // 2. Update purchase order item received qty
                final currentRec = (item['received_qty'] as num).toDouble();
                await txn.update(
                  'purchase_order_items',
                  {'received_qty': currentRec + recQty},
                  where: 'purchase_order_id = ? AND product_id = ?',
                  whereArgs: [poId, prodId],
                );

                // 3. Update product current stock
                final prodMap = await txn.query('products', where: 'id = ?', whereArgs: [prodId]);
                if (prodMap.isNotEmpty) {
                  final currStock = (prodMap.first['current_stock'] as num).toDouble();
                  await txn.update('products', {'current_stock': currStock + recQty, 'updated_at': now}, where: 'id = ?', whereArgs: [prodId]);
                }

                // 4. Check if order is fully received
                final items = await txn.query('purchase_order_items', where: 'purchase_order_id = ?', whereArgs: [poId]);
                bool allReceived = true;
                for (var it in items) {
                  final ordered = (it['ordered_qty'] as num).toDouble();
                  final received = (it['received_qty'] as num).toDouble();
                  if (received < ordered) {
                    allReceived = false;
                    break;
                  }
                }

                await txn.update(
                  'purchase_orders',
                  {'status': allReceived ? 'received' : 'partially_received', 'updated_at': now},
                  where: 'id = ?',
                  whereArgs: [poId],
                );

                // 5. Log staff activity
                await txn.insert('staff_activity_logs', {
                  'staff_id': auth.currentUser?.id ?? 1,
                  'staff_name': auth.currentUser?.name ?? 'Staff',
                  'activity_type': 'arrival_confirmed',
                  'related_id': poId,
                  'result_status': 'success',
                  'details': 'Confirmed arrival of $recQty units for product ID $prodId',
                  'created_at': now,
                });
              });

              if (ctx.mounted) Navigator.pop(ctx);
              _loadReceivingData();
              productProvider.loadProducts();

              if (!mounted) return;
              scaffoldMessenger.showSnackBar(const SnackBar(content: Text('Product arrival confirmed successfully!'), backgroundColor: AppColors.success));
            },
            child: const Text('Confirm Arrival'),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return AppLayout(
      currentRoute: AppRoutes.staffReceiving,
      title: 'Staff Product Receiving',
      body: Column(
        children: [
          TabBar(
            controller: _tabController,
            labelColor: AppColors.primary,
            unselectedLabelColor: Colors.grey,
            indicatorColor: AppColors.primary,
            tabs: const [
              Tab(icon: Icon(Icons.inventory_2_outlined), text: 'Expected Products'),
              Tab(icon: Icon(Icons.history), text: 'Receiving History'),
            ],
          ),
          const SizedBox(height: 12),
          Expanded(
            child: TabBarView(
              controller: _tabController,
              children: [
                // Tab 1: Expected Products
                _isLoading
                    ? const Center(child: CircularProgressIndicator())
                    : _expectedItems.isEmpty
                        ? Center(
                            child: Column(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                const Icon(Icons.local_shipping_outlined, size: 48, color: Colors.grey),
                                const SizedBox(height: 12),
                                const Text('No expected products pending arrival.'),
                                const SizedBox(height: 16),
                                ElevatedButton.icon(
                                  style: ElevatedButton.styleFrom(backgroundColor: AppColors.primary, foregroundColor: Colors.white),
                                  icon: const Icon(Icons.add),
                                  label: const Text('Create Test Shipment'),
                                  onPressed: _createTestShipment,
                                ),
                              ],
                            ),
                          )
                        : ListView.separated(
                            itemCount: _expectedItems.length,
                            separatorBuilder: (_, __) => const Divider(height: 1),
                            itemBuilder: (ctx, idx) {
                              final item = _expectedItems[idx];
                              final ordered = (item['ordered_qty'] as num).toDouble();
                              final received = (item['received_qty'] as num).toDouble();
                              final remaining = ordered - received;

                              return ListTile(
                                leading: CircleAvatar(backgroundColor: AppColors.primary.withValues(alpha: 0.1), child: const Icon(Icons.local_shipping, color: AppColors.primary, size: 18)),
                                title: Text(item['product_name'] ?? 'Product', style: const TextStyle(fontWeight: FontWeight.bold)),
                                subtitle: Text('PO #: ${item['order_number']} | Supplier: ${item['supplier_name'] ?? "General"} | Expected: ${item['expected_arrival_date'] ?? "N/A"}'),
                                trailing: Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Column(
                                      mainAxisAlignment: MainAxisAlignment.center,
                                      crossAxisAlignment: CrossAxisAlignment.end,
                                      children: [
                                        Text('Ordered: ${Formatters.number(ordered)}', style: const TextStyle(fontSize: 12, fontWeight: FontWeight.bold)),
                                        Text('Remaining: ${Formatters.number(remaining)}', style: const TextStyle(fontSize: 12, color: AppColors.danger, fontWeight: FontWeight.bold)),
                                      ],
                                    ),
                                    const SizedBox(width: 12),
                                    ElevatedButton(
                                      style: ElevatedButton.styleFrom(backgroundColor: AppColors.success, foregroundColor: Colors.white, visualDensity: VisualDensity.compact),
                                      onPressed: () => _showReceiveDialog(item),
                                      child: const Text('Receive'),
                                    ),
                                  ],
                                ),
                              );
                            },
                          ),

                // Tab 2: Receiving History
                _isLoading
                    ? const Center(child: CircularProgressIndicator())
                    : _receivingHistory.isEmpty
                        ? const Center(child: Text('No receiving history recorded.'))
                        : ListView.separated(
                            itemCount: _receivingHistory.length,
                            separatorBuilder: (_, __) => const Divider(height: 1),
                            itemBuilder: (ctx, idx) {
                              final h = _receivingHistory[idx];
                              return ListTile(
                                leading: CircleAvatar(backgroundColor: AppColors.success.withValues(alpha: 0.1), child: const Icon(Icons.check_circle, color: AppColors.success, size: 18)),
                                title: Text('${h['product_name']} (Received: ${Formatters.number(h['received_qty'])})', style: const TextStyle(fontWeight: FontWeight.bold)),
                                subtitle: Text('PO #: ${h['order_number']} | Staff: ${h['staff_name']} | Date: ${h['created_at'].toString().substring(0, 10)}'),
                                trailing: Text('Damaged: ${Formatters.number(h['damaged_qty'])}', style: const TextStyle(color: AppColors.danger, fontWeight: FontWeight.bold, fontSize: 12)),
                              );
                            },
                          ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
