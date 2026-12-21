import 'dart:io';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../components/app_layout.dart';
import '../../core/constants/app_colors.dart';
import '../../core/utils/formatters.dart';
import '../../core/utils/ui_utils.dart';
import '../../models/batch_model.dart';
import '../../models/category_model.dart';
import '../../models/product_model.dart';
import '../../providers/auth_provider.dart';
import '../../providers/category_provider.dart';
import '../../providers/inventory_provider.dart';
import '../../providers/product_provider.dart';
import '../../providers/report_provider.dart';
import '../../providers/settings_provider.dart';
import '../../routes/app_routes.dart';
import '../../services/batch_service.dart';
import '../../services/report_service.dart';
import '../../services/notification_service.dart';
import '../../services/restock_request_service.dart';
import 'damaged_stock_dialog.dart';
import '../purchases/auto_restock_dialog.dart';

class InventoryScreen extends StatefulWidget {
  const InventoryScreen({super.key});

  @override
  State<InventoryScreen> createState() => _InventoryScreenState();
}

class _InventoryScreenState extends State<InventoryScreen>
    with SingleTickerProviderStateMixin {
  late TabController _tabController;
  final TextEditingController _ledgerSearchController = TextEditingController();
  final TextEditingController _staffSearchController = TextEditingController();
  final TextEditingController _batchSearchController = TextEditingController();

  int? _staffSelectedCategoryId;
  bool _staffOnlyLowStock = false;
  String _selectedTxType = 'All';
  int _expiryDaysFilter = 90;

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 5, vsync: this);
    _tabController.addListener(() {
      if (mounted) setState(() {});
    });
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final productProvider =
      Provider.of<ProductProvider>(context, listen: false);
      final reportProvider =
      Provider.of<ReportProvider>(context, listen: false);
      productProvider.loadProducts();
      reportProvider.loadDashboardData();
    });
  }

  @override
  void dispose() {
    _tabController.dispose();
    _ledgerSearchController.dispose();
    _staffSearchController.dispose();
    _batchSearchController.dispose();
    super.dispose();
  }

  // ───────────────────────────── style helpers ─────────────────────────────

  bool _isDark(BuildContext c) => Theme.of(c).brightness == Brightness.dark;
  Color _muted(BuildContext c) => _isDark(c) ? Colors.white60 : Colors.black54;

  BoxDecoration _cardDeco(BuildContext c) => const BoxDecoration();

  InputDecoration _filterDeco(String label, {IconData? icon}) {
    final dark = _isDark(context);
    OutlineInputBorder b() => OutlineInputBorder(
      borderRadius: BorderRadius.circular(12),
      borderSide: BorderSide(
        color: dark ? Colors.white12 : Colors.grey.shade300,
      ),
    );
    return InputDecoration(
      labelText: label,
      prefixIcon: icon != null ? Icon(icon, size: 18) : null,
      isDense: true,
      filled: true,
      fillColor: dark ? Colors.white10 : Colors.grey.shade50,
      contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 11),
      border: b(),
      enabledBorder: b(),
    );
  }

  Widget _sectionTitle(IconData icon, String title, Color color,
      {String? subtitle, Widget? trailing}) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        Container(
          padding: const EdgeInsets.all(8),
          decoration: BoxDecoration(
            color: color.withValues(alpha: 0.12),
            borderRadius: BorderRadius.circular(10),
          ),
          child: Icon(icon, color: color, size: 18),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                title,
                style:
                const TextStyle(fontSize: 15.5, fontWeight: FontWeight.w800),
              ),
              if (subtitle != null)
                Text(
                  subtitle,
                  style: TextStyle(fontSize: 11.5, color: _muted(context)),
                ),
            ],
          ),
        ),
        if (trailing != null) trailing,
      ],
    );
  }

  Widget _emptyState(IconData icon, String text) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 36),
      child: Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 44, color: _muted(context)),
            const SizedBox(height: 10),
            Text(text, style: TextStyle(color: _muted(context), fontSize: 14)),
          ],
        ),
      ),
    );
  }

  Widget _squareImage(String? path, double size, IconData icon) {
    final s = path ?? '';
    final fallback = Icon(icon, size: size * 0.5, color: AppColors.primary);
    Widget child = fallback;
    if (s.startsWith('http')) {
      child = Image.network(s, fit: BoxFit.cover, errorBuilder: (_, __, ___) => fallback);
    } else if (s.isNotEmpty && File(s).existsSync()) {
      child = Image.file(File(s), fit: BoxFit.cover);
    }
    return ClipRRect(
      borderRadius: BorderRadius.circular(8),
      child: Container(
        width: size,
        height: size,
        color: AppColors.primary.withValues(alpha: 0.1),
        child: child,
      ),
    );
  }

  Widget _productAvatar(String? path, double radius) =>
      _squareImage(path, radius * 2, Icons.inventory_2);

  // ───────────────────────────── dialogs (behaviour unchanged) ─────────────────────────────

  void _showRestockRequestDialog(BuildContext context, ProductModel product) {
    final qtyCtrl = TextEditingController(text: '10');
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
        title: Text('Request Restock: ${product.name}'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Current Stock: ${Formatters.number(product.currentStock)} ${product.unit}',
              style: const TextStyle(fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: qtyCtrl,
              keyboardType:
              const TextInputType.numberWithOptions(decimal: true),
              decoration: const InputDecoration(
                labelText: 'Requested Quantity *',
                border: OutlineInputBorder(),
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
            style: ElevatedButton.styleFrom(
              backgroundColor: AppColors.primary,
              foregroundColor: Colors.white,
            ),
            onPressed: () async {
              final qty = double.tryParse(qtyCtrl.text.trim()) ?? 0.0;
              if (qty <= 0) return;

              final auth = Provider.of<AuthProvider>(context, listen: false);
              final req = RestockRequestModel(
                productId: product.id!,
                productName: product.name,
                requestedQty: qty,
                requestedBy: auth.currentUser?.id ?? 1,
                requestedByName: auth.currentUser?.name ?? 'Staff',
                createdAt: DateTime.now().toIso8601String(),
              );

              await RestockRequestService().createRequest(req);
              await NotificationService().createNotification(
                userId: 1,
                title: '📦 Restock Request: ${product.name}',
                message: '${auth.currentUser?.name ?? "Staff"} requested $qty ${product.unit} of ${product.name}.',
                type: 'restock_request',
              );
              if (ctx.mounted) Navigator.pop(ctx);
              if (context.mounted) {
                UiUtils.showTopMessage(
                  context,
                  'Restock request sent to Admin successfully!',
                  isError: false,
                );
              }
            },
            child: const Text('Send Request'),
          ),
        ],
      ),
    );
  }

  void _showStockLockDialog(BuildContext context, String actionLabel) {
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
        title: const Row(
          children: [
            Icon(Icons.lock_rounded, color: AppColors.warning),
            SizedBox(width: 10),
            Text('Stock Lock Active'),
          ],
        ),
        content: Text(
          'Direct manual stock $actionLabel are disabled for staff. '
              'Stock can only be updated via POS Sales, Returns, or Verified Stock Receiving.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('OK'),
          ),
        ],
      ),
    );
  }

  void _showStockInDialog(BuildContext context) {
    final productProvider =
    Provider.of<ProductProvider>(context, listen: false);
    final invProvider = Provider.of<InventoryProvider>(context, listen: false);
    final authProvider = Provider.of<AuthProvider>(context, listen: false);

    if (!authProvider.isAdmin) {
      _showStockLockDialog(context, 'additions');
      return;
    }

    if (productProvider.products.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Please add products first before adding stock.'),
        ),
      );
      return;
    }

    int selectedProductId = productProvider.products.first.id!;
    final qtyCtrl = TextEditingController(text: '1');
    final costCtrl = TextEditingController();
    final batchNoCtrl = TextEditingController();
    final notesCtrl = TextEditingController();
    String reason = 'Purchase Receipt';
    String? expiryDate;

    showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (context, setDialogState) {
          return AlertDialog(
            shape:
            RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
            title: const Text('Stock In (+) — Add Inventory'),
            content: SizedBox(
              width: 440,
              child: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    DropdownButtonFormField<int>(
                      initialValue: selectedProductId,
                      isExpanded: true,
                      decoration: const InputDecoration(
                        labelText: 'Select Product *',
                        prefixIcon: Icon(Icons.inventory_2),
                      ),
                      items: productProvider.products.map((p) {
                        return DropdownMenuItem<int>(
                          value: p.id,
                          child: Row(
                            children: [
                              _productAvatar(p.imagePath, 14),
                              const SizedBox(width: 8),
                              Expanded(
                                child: Text(
                                  '${p.name} (Stock: ${Formatters.number(p.currentStock)})',
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ),
                            ],
                          ),
                        );
                      }).toList(),
                      onChanged: (val) {
                        if (val != null) {
                          setDialogState(() => selectedProductId = val);
                        }
                      },
                    ),
                    const SizedBox(height: 12),
                    TextField(
                      controller: qtyCtrl,
                      keyboardType:
                      const TextInputType.numberWithOptions(decimal: true),
                      decoration: const InputDecoration(
                        labelText: 'Quantity to Add *',
                        prefixIcon: Icon(Icons.add),
                      ),
                    ),
                    const SizedBox(height: 12),
                    TextField(
                      controller: costCtrl,
                      keyboardType:
                      const TextInputType.numberWithOptions(decimal: true),
                      decoration: const InputDecoration(
                        labelText: 'Purchase Unit Cost (Optional)',
                        prefixIcon: Icon(Icons.attach_money),
                      ),
                    ),
                    const SizedBox(height: 12),
                    TextField(
                      controller: batchNoCtrl,
                      decoration: const InputDecoration(
                        labelText: 'Batch Number (Optional)',
                        prefixIcon: Icon(Icons.qr_code),
                      ),
                    ),
                    const SizedBox(height: 12),
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            expiryDate == null
                                ? 'Expiry Date: Not Set'
                                : 'Expiry Date: $expiryDate',
                            style: const TextStyle(fontWeight: FontWeight.w600),
                          ),
                        ),
                        TextButton.icon(
                          icon: const Icon(Icons.calendar_today, size: 16),
                          label: const Text('Pick Expiry'),
                          onPressed: () async {
                            final picked = await showDatePicker(
                              context: context,
                              initialDate:
                              DateTime.now().add(const Duration(days: 365)),
                              firstDate: DateTime.now(),
                              lastDate: DateTime.now()
                                  .add(const Duration(days: 3650)),
                            );
                            if (picked != null) {
                              setDialogState(
                                    () => expiryDate =
                                    picked.toIso8601String().split('T').first,
                              );
                            }
                          },
                        ),
                      ],
                    ),
                    const SizedBox(height: 12),
                    DropdownButtonFormField<String>(
                      initialValue: reason,
                      decoration: const InputDecoration(
                        labelText: 'Reason',
                        prefixIcon: Icon(Icons.help_outline),
                      ),
                      items: const [
                        DropdownMenuItem(
                          value: 'Purchase Receipt',
                          child: Text('Purchase Receipt'),
                        ),
                        DropdownMenuItem(
                          value: 'Opening Stock',
                          child: Text('Opening Stock'),
                        ),
                        DropdownMenuItem(
                          value: 'Customer Return',
                          child: Text('Customer Return'),
                        ),
                        DropdownMenuItem(
                          value: 'Found Inventory',
                          child: Text('Found Inventory'),
                        ),
                      ],
                      onChanged: (val) => setDialogState(
                              () => reason = val ?? 'Purchase Receipt'),
                    ),
                    const SizedBox(height: 12),
                    TextField(
                      controller: notesCtrl,
                      decoration: const InputDecoration(
                        labelText: 'Notes / Remarks',
                        prefixIcon: Icon(Icons.note),
                      ),
                    ),
                  ],
                ),
              ),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(ctx),
                child: const Text('Cancel'),
              ),
              ElevatedButton(
                style: ElevatedButton.styleFrom(
                  backgroundColor: AppColors.success,
                  foregroundColor: Colors.white,
                ),
                onPressed: () async {
                  final qty = double.tryParse(qtyCtrl.text) ?? 0.0;
                  final cost = double.tryParse(costCtrl.text);
                  if (qty <= 0) return;

                  final userId = authProvider.currentUser?.id ?? 1;
                  Navigator.pop(ctx);
                  final scaffoldMessenger = ScaffoldMessenger.of(context);

                  final success = await invProvider.addStockIn(
                    productId: selectedProductId,
                    quantity: qty,
                    purchaseCost: cost,
                    batchNumber: batchNoCtrl.text.trim().isNotEmpty
                        ? batchNoCtrl.text.trim()
                        : null,
                    expiryDate: expiryDate,
                    reason: reason,
                    notes: notesCtrl.text.trim().isNotEmpty
                        ? notesCtrl.text.trim()
                        : null,
                    userId: userId,
                  );

                  if (!mounted) return;
                  if (success) {
                    scaffoldMessenger.showSnackBar(
                      const SnackBar(
                        content: Text('Stock successfully added!'),
                        backgroundColor: AppColors.success,
                      ),
                    );
                    productProvider.loadProducts();
                  }
                },
                child: const Text('Confirm Stock In'),
              ),
            ],
          );
        },
      ),
    );
  }

  void _showStockOutDialog(BuildContext context) {
    final productProvider =
    Provider.of<ProductProvider>(context, listen: false);
    final invProvider = Provider.of<InventoryProvider>(context, listen: false);
    final authProvider = Provider.of<AuthProvider>(context, listen: false);

    if (!authProvider.isAdmin) {
      _showStockLockDialog(context, 'deductions');
      return;
    }

    if (productProvider.products.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('No products available.')),
      );
      return;
    }

    int selectedProductId = productProvider.products.first.id!;
    final qtyCtrl = TextEditingController(text: '1');
    final notesCtrl = TextEditingController();
    String reason = 'Damaged Goods';

    showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (context, setDialogState) {
          return AlertDialog(
            shape:
            RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
            title: const Text('Stock Out (—) — Deduct Inventory'),
            content: SizedBox(
              width: 440,
              child: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    DropdownButtonFormField<int>(
                      initialValue: selectedProductId,
                      isExpanded: true,
                      decoration: const InputDecoration(
                        labelText: 'Select Product *',
                        prefixIcon: Icon(Icons.inventory_2),
                      ),
                      items: productProvider.products.map((p) {
                        return DropdownMenuItem<int>(
                          value: p.id,
                          child: Row(
                            children: [
                              _productAvatar(p.imagePath, 14),
                              const SizedBox(width: 8),
                              Expanded(
                                child: Text(
                                  '${p.name} (Available: ${Formatters.number(p.currentStock)})',
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ),
                            ],
                          ),
                        );
                      }).toList(),
                      onChanged: (val) {
                        if (val != null) {
                          setDialogState(() => selectedProductId = val);
                        }
                      },
                    ),
                    const SizedBox(height: 12),
                    TextField(
                      controller: qtyCtrl,
                      keyboardType:
                      const TextInputType.numberWithOptions(decimal: true),
                      decoration: const InputDecoration(
                        labelText: 'Quantity to Deduct *',
                        prefixIcon: Icon(Icons.remove),
                      ),
                    ),
                    const SizedBox(height: 12),
                    DropdownButtonFormField<String>(
                      initialValue: reason,
                      decoration: const InputDecoration(
                        labelText: 'Reason',
                        prefixIcon: Icon(Icons.help_outline),
                      ),
                      items: const [
                        DropdownMenuItem(
                          value: 'Damaged Goods',
                          child: Text('Damaged Goods'),
                        ),
                        DropdownMenuItem(
                            value: 'Expired', child: Text('Expired')),
                        DropdownMenuItem(
                          value: 'Internal Usage',
                          child: Text('Internal Usage'),
                        ),
                        DropdownMenuItem(
                          value: 'Lost / Shrinkage',
                          child: Text('Lost / Shrinkage'),
                        ),
                        DropdownMenuItem(value: 'Other', child: Text('Other')),
                      ],
                      onChanged: (val) =>
                          setDialogState(() => reason = val ?? 'Damaged Goods'),
                    ),
                    const SizedBox(height: 12),
                    TextField(
                      controller: notesCtrl,
                      decoration: const InputDecoration(
                        labelText: 'Notes / Remarks',
                        prefixIcon: Icon(Icons.note),
                      ),
                    ),
                  ],
                ),
              ),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(ctx),
                child: const Text('Cancel'),
              ),
              ElevatedButton(
                style: ElevatedButton.styleFrom(
                  backgroundColor: AppColors.danger,
                  foregroundColor: Colors.white,
                ),
                onPressed: () async {
                  final qty = double.tryParse(qtyCtrl.text) ?? 0.0;
                  if (qty <= 0) return;

                  final userId = authProvider.currentUser?.id ?? 1;
                  Navigator.pop(ctx);

                  try {
                    final success = await invProvider.addStockOut(
                      productId: selectedProductId,
                      quantity: qty,
                      reason: reason,
                      notes: notesCtrl.text.trim().isNotEmpty
                          ? notesCtrl.text.trim()
                          : null,
                      userId: userId,
                    );

                    if (!mounted || !context.mounted) return;
                    if (success) {
                      UiUtils.showTopMessage(
                        context,
                        'Stock deducted successfully!',
                        isError: false,
                      );
                      productProvider.loadProducts();
                    }
                  } catch (e) {
                    if (!mounted || !context.mounted) return;
                    UiUtils.showTopMessage(
                      context,
                      e.toString().replaceAll('Exception: ', ''),
                      isError: true,
                    );
                  }
                },
                child: const Text('Confirm Stock Out'),
              ),
            ],
          );
        },
      ),
    );
  }

  void _showStockAdjustmentDialog(BuildContext context) {
    final productProvider =
    Provider.of<ProductProvider>(context, listen: false);
    final invProvider = Provider.of<InventoryProvider>(context, listen: false);
    final authProvider = Provider.of<AuthProvider>(context, listen: false);

    if (!authProvider.isAdmin) {
      _showStockLockDialog(context, 'adjustments');
      return;
    }

    if (productProvider.products.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('No products available.')),
      );
      return;
    }

    int selectedProductId = productProvider.products.first.id!;
    final product =
    productProvider.products.firstWhere((p) => p.id == selectedProductId);
    final qtyCtrl = TextEditingController(text: product.currentStock.toString());
    final notesCtrl = TextEditingController();
    String reason = 'Physical Stock Count';

    showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (context, setDialogState) {
          return AlertDialog(
            shape:
            RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
            title: const Text('Physical Stock Adjustment'),
            content: SizedBox(
              width: 440,
              child: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    DropdownButtonFormField<int>(
                      initialValue: selectedProductId,
                      isExpanded: true,
                      decoration: const InputDecoration(
                        labelText: 'Select Product *',
                        prefixIcon: Icon(Icons.inventory_2),
                      ),
                      items: productProvider.products.map((p) {
                        return DropdownMenuItem<int>(
                          value: p.id,
                          child: Row(
                            children: [
                              _productAvatar(p.imagePath, 14),
                              const SizedBox(width: 8),
                              Expanded(
                                child: Text(
                                  '${p.name} (System Stock: ${Formatters.number(p.currentStock)})',
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ),
                            ],
                          ),
                        );
                      }).toList(),
                      onChanged: (val) {
                        if (val != null) {
                          setDialogState(() {
                            selectedProductId = val;
                            final p = productProvider.products
                                .firstWhere((prod) => prod.id == val);
                            qtyCtrl.text = p.currentStock.toString();
                          });
                        }
                      },
                    ),
                    const SizedBox(height: 12),
                    TextField(
                      controller: qtyCtrl,
                      keyboardType:
                      const TextInputType.numberWithOptions(decimal: true),
                      decoration: const InputDecoration(
                        labelText: 'New Actual Physical Stock Count *',
                        prefixIcon: Icon(Icons.tune),
                      ),
                    ),
                    const SizedBox(height: 12),
                    TextField(
                      controller: notesCtrl,
                      decoration: const InputDecoration(
                        labelText: 'Audit Remarks / Notes',
                        prefixIcon: Icon(Icons.note),
                      ),
                    ),
                  ],
                ),
              ),
            ),
            actions: [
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
                  final newCount = double.tryParse(qtyCtrl.text) ?? 0.0;
                  final userId = authProvider.currentUser?.id ?? 1;
                  Navigator.pop(ctx);
                  final scaffoldMessenger = ScaffoldMessenger.of(context);

                  final success = await invProvider.addStockAdjustment(
                    productId: selectedProductId,
                    adjustedQuantity: newCount,
                    reason: reason,
                    notes: notesCtrl.text.trim().isNotEmpty
                        ? notesCtrl.text.trim()
                        : null,
                    userId: userId,
                  );

                  if (!mounted) return;
                  if (success) {
                    scaffoldMessenger.showSnackBar(
                      const SnackBar(
                        content: Text('Stock count adjusted successfully!'),
                        backgroundColor: AppColors.success,
                      ),
                    );
                    productProvider.loadProducts();
                  }
                },
                child: const Text('Update Stock Count'),
              ),
            ],
          );
        },
      ),
    );
  }

  // ───────────────────────────── build ─────────────────────────────

  @override
  Widget build(BuildContext context) {
    final auth = Provider.of<AuthProvider>(context);
    final isAdmin = auth.isAdmin;
    final invProvider = Provider.of<InventoryProvider>(context);
    final productProvider = Provider.of<ProductProvider>(context);
    final reportProvider = Provider.of<ReportProvider>(context);
    final settingsProvider = Provider.of<SettingsProvider>(context);
    final symbol = settingsProvider.currencySymbol;
    final metrics = reportProvider.metrics;

    return AppLayout(
      currentRoute: AppRoutes.inventory,
      title: isAdmin ? 'Inventory' : 'Stock',
      actions: [
        if (isAdmin)
          IconButton(
            icon: const Icon(Icons.auto_awesome_rounded, color: AppColors.success),
            tooltip: 'Auto-Restock Low Stock POs',
            onPressed: () {
              showDialog(
                context: context,
                builder: (_) => const AutoRestockDialog(),
              ).then((_) {
                productProvider.loadProducts();
              });
            },
          ),
        IconButton(
          icon: const Icon(Icons.refresh_rounded),
          tooltip: 'Refresh Inventory',
          onPressed: () {
            productProvider.loadProducts();
            reportProvider.loadDashboardData();
            invProvider.loadTransactions();
            invProvider.loadReorderSuggestions();
          },
        ),
      ],
      floatingActionButton: isAdmin
          ? FloatingActionButton.extended(
        backgroundColor: AppColors.primary,
        foregroundColor: Colors.white,
        onPressed: () => _showStockInDialog(context),
        icon: const Icon(Icons.add_circle_outline),
        label: const Text('Stock In'),
      )
          : null,
      body: RefreshIndicator(
        onRefresh: () async {
          productProvider.loadProducts();
          reportProvider.loadDashboardData();
          invProvider.loadTransactions();
          invProvider.loadReorderSuggestions();
        },
        child: SingleChildScrollView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: const EdgeInsets.fromLTRB(16, 14, 16, 140),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (isAdmin) ...[
                // 1. Key Metrics Overview Strip
                _Reveal(
                  index: 0,
                  child: _buildKpis(
                    totalProducts: (metrics?.totalProducts ?? 0).toDouble(),
                    totalStockValue: metrics?.totalStockValue ?? 0.0,
                    lowStockCount: (metrics?.lowStockCount ?? 0).toDouble(),
                    outOfStockCount: (metrics?.outOfStockCount ?? 0).toDouble(),
                    symbol: symbol,
                    isAdmin: true,
                  ),
                ),

                // 2. Conditional Stock Alert Banner
                if ((metrics?.lowStockCount ?? 0) > 0 ||
                    (metrics?.outOfStockCount ?? 0) > 0) ...[
                  const SizedBox(height: 12),
                  _Reveal(
                    index: 1,
                    child: _buildStockAlertBanner(
                      lowStockCount: metrics?.lowStockCount ?? 0,
                      outOfStockCount: metrics?.outOfStockCount ?? 0,
                    ),
                  ),
                ],

                // 3. Quick Inventory Operations Bar
                const SizedBox(height: 14),
                _Reveal(index: 2, child: _buildActions(context)),

                // 4. Module Navigation Tabs
                const SizedBox(height: 16),
                _Reveal(index: 3, child: _buildTabBar()),

                // 5. Active Tab Workspace
                const SizedBox(height: 14),
                AnimatedSwitcher(
                  duration: const Duration(milliseconds: 240),
                  switchInCurve: Curves.easeOutCubic,
                  transitionBuilder: (child, anim) => FadeTransition(
                    opacity: anim,
                    child: child,
                  ),
                  child: KeyedSubtree(
                    key: ValueKey(_tabController.index),
                    child: ListTileTheme.merge(
                      dense: true,
                      visualDensity: VisualDensity.compact,
                      horizontalTitleGap: 10,
                      contentPadding: EdgeInsets.zero,
                      child: _buildActiveTabContent(
                        reportProvider,
                        invProvider,
                        productProvider,
                        symbol,
                      ),
                    ),
                  ),
                ),
              ] else ...[
                // Staff Compact Stock Lookup View (NO COST/SELLING PRICES)
                _Reveal(
                  index: 0,
                  child: _buildStaffStockSummaryLine(
                    totalProducts: (metrics?.totalProducts ?? 0).toDouble(),
                    lowStockCount: (metrics?.lowStockCount ?? 0).toDouble(),
                  ),
                ),
                const SizedBox(height: 14),
                _Reveal(
                  index: 1,
                  child: _buildStaffProductListView(productProvider),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }

  // ───────────────────────────── KPI tiles ─────────────────────────────

  Widget _buildKpis({
    required double totalProducts,
    required double totalStockValue,
    required double lowStockCount,
    required double outOfStockCount,
    required String symbol,
    required bool isAdmin,
  }) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // 1. Upper Stock Valuation Banner (1 Full Line)
        if (isAdmin) ...[
          Material(
            borderRadius: BorderRadius.circular(18),
            child: Ink(
              decoration: BoxDecoration(
                gradient: const LinearGradient(
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                  colors: [AppColors.primaryDark, AppColors.indigoAccent],
                ),
                borderRadius: BorderRadius.circular(18),
                border: Border.all(
                  color: Colors.white.withValues(alpha: 0.18),
                ),
              ),
              child: InkWell(
                borderRadius: BorderRadius.circular(18),
                onTap: () {
                  _tabController.animateTo(0);
                  setState(() {});
                },
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 18,
                    vertical: 14,
                  ),
                  child: Row(
                    children: [
                      Container(
                        padding: const EdgeInsets.all(10),
                        decoration: BoxDecoration(
                          color: Colors.white.withValues(alpha: 0.16),
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: const Icon(
                          Icons.account_balance_rounded,
                          color: Colors.white,
                          size: 26,
                        ),
                      ),
                      const SizedBox(width: 14),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'Total Stock Valuation',
                              style: TextStyle(
                                fontSize: 12,
                                fontWeight: FontWeight.w600,
                                color: Colors.white.withValues(alpha: 0.8),
                              ),
                            ),
                            const SizedBox(height: 2),
                            FittedBox(
                              fit: BoxFit.scaleDown,
                              child: Text(
                                Formatters.currency(
                                  totalStockValue,
                                  symbol: symbol,
                                ),
                                style: const TextStyle(
                                  fontSize: 22,
                                  fontWeight: FontWeight.w900,
                                  color: Colors.white,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                      const Icon(
                        Icons.chevron_right_rounded,
                        color: Colors.white,
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
          const SizedBox(height: 10),
        ],

        // 2. Three Metric Cards in 1 Single Row (Active Products, Low Stock, Out of Stock)
        LayoutBuilder(
          builder: (context, constraints) {
            final columns = constraints.maxWidth < 420 ? 2 : 3;
            final tileWidth =
                (constraints.maxWidth - (columns - 1) * 8) / columns;
            return Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                SizedBox(
                  width: tileWidth,
                  child: _kpiTile(
                    title: 'Active Products',
                    value: Formatters.number(totalProducts),
                    icon: Icons.inventory_2_rounded,
                    color: AppColors.primary,
                    onTap: () {
                      _tabController.animateTo(0);
                      setState(() {});
                    },
                  ),
                ),
                SizedBox(
                  width: tileWidth,
                  child: _kpiTile(
                    title: 'Low Stock',
                    value: Formatters.number(lowStockCount),
                    icon: Icons.warning_amber_rounded,
                    color: AppColors.warning,
                    onTap: () {
                      _tabController.animateTo(4);
                      setState(() {});
                    },
                  ),
                ),
                SizedBox(
                  width: tileWidth,
                  child: _kpiTile(
                    title: 'Out of Stock',
                    value: Formatters.number(outOfStockCount),
                    icon: Icons.remove_shopping_cart_rounded,
                    color: AppColors.danger,
                    onTap: () {
                      _tabController.animateTo(4);
                      setState(() {});
                    },
                  ),
                ),
              ],
            );
          },
        ),
      ],
    );
  }

  Widget _kpiTile({
    required String title,
    required String value,
    required IconData icon,
    required Color color,
    required VoidCallback onTap,
  }) {
    return Material(
      color: color.withValues(alpha: 0.1),
      borderRadius: BorderRadius.circular(16),
      child: InkWell(
        borderRadius: BorderRadius.circular(16),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Icon(icon, color: color, size: 20),
              const SizedBox(height: 8),
              FittedBox(
                fit: BoxFit.scaleDown,
                alignment: Alignment.centerLeft,
                child: Text(value, style: TextStyle(fontSize: 18, fontWeight: FontWeight.w900, color: color)),
              ),
              const SizedBox(height: 2),
              Text(title, style: TextStyle(fontSize: 10.5, fontWeight: FontWeight.w600, color: _muted(context)), maxLines: 1, overflow: TextOverflow.ellipsis),
            ],
          ),
        ),
      ),
    );
  }

  // ───────────────────────────── alert banner ─────────────────────────────

  Widget _buildStockAlertBanner({
    required int lowStockCount,
    required int outOfStockCount,
  }) {
    final critical = outOfStockCount > 0;
    final color = critical ? AppColors.danger : AppColors.warning;
    return InkWell(
      borderRadius: BorderRadius.circular(14),
      onTap: () {
        _tabController.animateTo(4);
        setState(() {});
      },
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
        decoration: BoxDecoration(
          color: color.withValues(alpha: 0.10),
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: color.withValues(alpha: 0.35)),
        ),
        child: Row(
          children: [
            Icon(
              critical ? Icons.error_rounded : Icons.warning_amber_rounded,
              size: 19,
              color: color,
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                critical
                    ? 'STOCK ALERT: $outOfStockCount out-of-stock & $lowStockCount low-stock items need restocking.'
                    : 'LOW STOCK NOTICE: $lowStockCount items are below minimum reorder level.',
                style: TextStyle(
                  fontWeight: FontWeight.w700,
                  color: color,
                  fontSize: 12.5,
                ),
              ),
            ),
            Text(
              'View ›',
              style: TextStyle(
                fontWeight: FontWeight.w800,
                color: color,
                fontSize: 12,
              ),
            ),
          ],
        ),
      ),
    );
  }

  // ───────────────────────────── action cards (Stock In, Out, Adjustment, Damaged) ─────────────────────────────

  Widget _buildActions(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _sectionTitle(
          Icons.bolt_rounded,
          'Quick stock actions',
          AppColors.primary,
          subtitle: 'Common inventory operations',
        ),
        const SizedBox(height: 10),
        LayoutBuilder(
          builder: (context, constraints) {
            final columns = constraints.maxWidth < 720 ? 2 : 4;
            final tileWidth =
                (constraints.maxWidth - (columns - 1) * 8) / columns;
            return Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                SizedBox(
                  width: tileWidth,
                  child: _actionButton(
                    context,
                    'Stock In',
                    'Add stock',
                    Icons.add_circle_rounded,
                    AppColors.success,
                    () => _showStockInDialog(context),
                  ),
                ),
                SizedBox(
                  width: tileWidth,
                  child: _actionButton(
                    context,
                    'Stock Out',
                    'Deduct stock',
                    Icons.remove_circle_rounded,
                    AppColors.danger,
                    () => _showStockOutDialog(context),
                  ),
                ),
                SizedBox(
                  width: tileWidth,
                  child: _actionButton(
                    context,
                    'Adjustment',
                    'Physical audit',
                    Icons.tune_rounded,
                    AppColors.primary,
                    () => _showStockAdjustmentDialog(context),
                  ),
                ),
                SizedBox(
                  width: tileWidth,
                  child: _actionButton(
                    context,
                    'Damaged',
                    'Report loss',
                    Icons.warning_amber_rounded,
                    Colors.deepOrange,
                    () => DamagedStockDialog.show(context),
                  ),
                ),
              ],
            );
          },
        ),
      ],
    );
  }

  Widget _actionButton(
    BuildContext context,
    String label,
    String sub,
    IconData icon,
    Color color,
    VoidCallback onTap,
  ) {
    return Material(
      color: color.withValues(alpha: 0.1),
      borderRadius: BorderRadius.circular(16),
      child: InkWell(
        borderRadius: BorderRadius.circular(16),
        onTap: onTap,
        child: Container(
          width: double.infinity,
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: color.withValues(alpha: 0.3)),
          ),
          child: Row(
            children: [
              Container(
                width: 38,
                height: 38,
                decoration: BoxDecoration(
                  color: color.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Icon(icon, color: color, size: 21),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      label,
                      style: TextStyle(
                        fontWeight: FontWeight.w800,
                        fontSize: 12,
                        color: color,
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                    const SizedBox(height: 2),
                    Text(
                      sub,
                      style: TextStyle(fontSize: 10, color: _muted(context)),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  // ───────────────────────────── tabs ─────────────────────────────

  Widget _buildTabBar() {
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      child: Row(
        children: [
          for (final (i, label, icon) in const [
            (0, 'Overview', Icons.dashboard_customize_rounded),
            (1, 'Movement Ledger', Icons.receipt_long_rounded),
            (2, 'Batches', Icons.batch_prediction_rounded),
            (3, 'Expiry', Icons.timer_off_rounded),
            (4, 'Low Stock', Icons.warning_amber_rounded),
          ])
            Padding(
              padding: const EdgeInsets.only(right: 8),
              child: _tabButton(i, label, icon),
            ),
        ],
      ),
    );
  }

  Widget _tabButton(int index, String label, IconData icon) {
    final selected = _tabController.index == index;
    return GestureDetector(
      onTap: () {
        _tabController.animateTo(index);
        setState(() {});
      },
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 200),
        curve: Curves.easeOut,
        padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 14),
        decoration: BoxDecoration(
          color: selected ? AppColors.primary : AppColors.primary.withValues(alpha: 0.08),
          borderRadius: BorderRadius.circular(30),
          boxShadow: selected
              ? [
            BoxShadow(
              color: AppColors.primary.withValues(alpha: 0.3),
              blurRadius: 10,
              offset: const Offset(0, 3),
            ),
          ]
              : null,
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              icon,
              size: 16,
              color: selected ? Colors.white : _muted(context),
            ),
            const SizedBox(width: 6),
            Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: 12.5,
                fontWeight: FontWeight.w700,
                color: selected ? Colors.white : _muted(context),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildActiveTabContent(
      ReportProvider reportProvider,
      InventoryProvider invProvider,
      ProductProvider productProvider,
      String symbol,
      ) {
    switch (_tabController.index) {
      case 0:
        return _buildOverviewTab(reportProvider, symbol);
      case 1:
        return _buildLedgerTab(invProvider, symbol);
      case 2:
        return _buildBatchesTab(productProvider, symbol);
      case 3:
        return _buildExpiryTab(reportProvider, symbol);
      case 4:
        return _buildReorderTab(invProvider, symbol);
      default:
        return _buildOverviewTab(reportProvider, symbol);
    }
  }

  // ───────────────────────────── TAB 0: OVERVIEW ─────────────────────────────

  Widget _categoryAvatar(String? path) =>
      _squareImage(path, 40, Icons.category_rounded);

  void _showCategoryProductsSheet(
      BuildContext context, CategoryStockChartData c, String symbol) {
    final categoryProvider =
    Provider.of<CategoryProvider>(context, listen: false);
    final productProvider =
    Provider.of<ProductProvider>(context, listen: false);

    CategoryModel? matchingCat;
    try {
      matchingCat = categoryProvider.categories.firstWhere(
              (cat) => cat.name.toLowerCase() == c.categoryName.toLowerCase());
    } catch (_) {}

    final categoryProducts = productProvider.products.where((p) {
      if (matchingCat != null && p.categoryId == matchingCat.id) return true;
      return (p.categoryName ?? '').toLowerCase() ==
          c.categoryName.toLowerCase();
    }).toList();

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (ctx) => Container(
        height: MediaQuery.of(context).size.height * 0.75,
        padding: const EdgeInsets.fromLTRB(20, 10, 20, 20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Row(
                  children: [
                    _categoryAvatar(matchingCat?.imagePath),
                    const SizedBox(width: 12),
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(c.categoryName,
                            style: const TextStyle(
                                fontSize: 18, fontWeight: FontWeight.bold)),
                        Text(
                          '${categoryProducts.length} Products | ${Formatters.number(c.totalQuantity)} Units',
                          style:
                          TextStyle(fontSize: 12, color: _muted(context)),
                        ),
                      ],
                    ),
                  ],
                ),
                IconButton(
                  icon: const Icon(Icons.close),
                  onPressed: () => Navigator.pop(ctx),
                ),
              ],
            ),
            const Divider(height: 24),
            Expanded(
              child: categoryProducts.isEmpty
                  ? const Center(
                  child: Text('No products found in this category'))
                  : ListView.separated(
                itemCount: categoryProducts.length,
                separatorBuilder: (_, __) => const Divider(height: 1),
                itemBuilder: (context, index) {
                  final p = categoryProducts[index];
                  return ListTile(
                    leading: _productAvatar(p.imagePath, 20),
                    title: Text(p.name,
                        style:
                        const TextStyle(fontWeight: FontWeight.bold)),
                    subtitle: RichText(
                      text: TextSpan(
                        style: TextStyle(
                            fontSize: 12, color: _muted(context)),
                        children: [
                          TextSpan(text: 'SKU: ${p.sku} | '),
                          TextSpan(
                            text: 'Stock: ${p.currentStock} ${p.unit}',
                            style: TextStyle(
                              color: p.isOutOfStock || p.isLowStock
                                  ? AppColors.danger
                                  : AppColors.success,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                        ],
                      ),
                    ),
                    trailing: Text(
                      Formatters.currency(p.sellingPrice, symbol: symbol),
                      style: const TextStyle(
                        fontWeight: FontWeight.w700,
                        color: AppColors.success,
                      ),
                    ),
                  );
                },
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildOverviewTab(ReportProvider report, String symbol) {
    final metrics = report.metrics;
    if (metrics == null) {
      return Container(
        height: 180,
        decoration: _cardDeco(context),
        child: const Center(child: CircularProgressIndicator()),
      );
    }

    return Container(
      padding: EdgeInsets.zero,
      decoration: _cardDeco(context),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _sectionTitle(
            Icons.category_rounded,
            'Category-Wise Stock Breakdown & Valuation',
            AppColors.primary,
            subtitle:
            'SKU counts, physical units, and stock valuation per category.',
          ),
          const SizedBox(height: 14),
          const Divider(height: 1),
          const SizedBox(height: 10),
          report.categoryDistribution.isEmpty
              ? _emptyState(
              Icons.category_outlined, 'No category stock data found.')
              : ListView.builder(
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            itemCount: report.categoryDistribution.length,
            itemBuilder: (ctx, idx) {
              final c = report.categoryDistribution[idx];
              final categoryProvider =
              Provider.of<CategoryProvider>(context, listen: false);
              CategoryModel? matchingCat;
              try {
                matchingCat = categoryProvider.categories.firstWhere(
                        (cat) =>
                    cat.name.toLowerCase() ==
                        c.categoryName.toLowerCase());
              } catch (_) {}

              return InkWell(
                onTap: () => _showCategoryProductsSheet(context, c, symbol),
                child: Container(
                  padding: const EdgeInsets.symmetric(vertical: 8),
                  decoration: BoxDecoration(
                    border: Border(bottom: BorderSide(color: _muted(context).withValues(alpha: 0.12))),
                  ),
                  child: Row(
                    children: [
                      _categoryAvatar(matchingCat?.imagePath),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(c.categoryName, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 13)),
                            Text(
                              '${c.count} SKUs, ${Formatters.number(c.totalQuantity)} units',
                              style: TextStyle(fontSize: 11, color: _muted(context)),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(width: 8),
                      Text(
                        Formatters.currency(c.stockValue, symbol: symbol),
                        style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 12.5, color: AppColors.primary),
                      ),
                      Icon(Icons.chevron_right_rounded, size: 18, color: _muted(context)),
                    ],
                  ),
                ),
              );
            },
          ),
        ],
      ),
    );
  }

  // ───────────────────────────── TAB 1: MOVEMENT LEDGER ─────────────────────────────

  Widget _buildLedgerTab(InventoryProvider invProvider, String symbol) {
    final q = _ledgerSearchController.text.trim().toLowerCase();
    final filteredTx = invProvider.transactions.where((tx) {
      if (q.isEmpty) return true;
      return (tx.productName ?? '').toLowerCase().contains(q) ||
          (tx.batchNumber ?? '').toLowerCase().contains(q) ||
          (tx.notes ?? '').toLowerCase().contains(q) ||
          tx.transactionType.toLowerCase().contains(q);
    }).toList();

    return Column(
      children: [
        Container(
          padding: EdgeInsets.zero,
          decoration: _cardDeco(context),
          child: Wrap(
            spacing: 10,
            runSpacing: 10,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              SizedBox(
                width: 260,
                child: TextField(
                  controller: _ledgerSearchController,
                  onChanged: (_) => setState(() {}),
                  decoration: _filterDeco(
                    'Search product, batch, note...',
                    icon: Icons.search_rounded,
                  ).copyWith(
                    suffixIcon: q.isNotEmpty
                        ? IconButton(
                      icon: const Icon(Icons.clear_rounded, size: 18),
                      onPressed: () {
                        _ledgerSearchController.clear();
                        setState(() {});
                      },
                    )
                        : null,
                  ),
                ),
              ),
              SizedBox(
                width: 210,
                child: DropdownButtonFormField<String>(
                  initialValue: _selectedTxType,
                  decoration: _filterDeco('Movement Type'),
                  items: const [
                    DropdownMenuItem(
                        value: 'All', child: Text('All Movements')),
                    DropdownMenuItem(
                        value: 'Stock In', child: Text('Stock In')),
                    DropdownMenuItem(
                        value: 'Stock Out', child: Text('Stock Out')),
                    DropdownMenuItem(
                        value: 'Purchase', child: Text('Purchase')),
                    DropdownMenuItem(value: 'Sale', child: Text('Sale')),
                    DropdownMenuItem(value: 'Damaged', child: Text('Damaged')),
                    DropdownMenuItem(
                        value: 'Returned', child: Text('Returned')),
                  ],
                  onChanged: (val) {
                    if (val != null) {
                      setState(() => _selectedTxType = val);
                      invProvider.loadTransactions(typeFilter: val);
                    }
                  },
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 12),
        Container(
          decoration: _cardDeco(context),
          clipBehavior: Clip.antiAlias,
          child: filteredTx.isEmpty
              ? _emptyState(
            Icons.receipt_long_outlined,
            'No stock movement transactions matched.',
          )
              : ListView.separated(
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            itemCount: filteredTx.length,
            separatorBuilder: (_, __) => const Divider(height: 1),
            itemBuilder: (ctx, idx) {
              final tx = filteredTx[idx];
              final isPositive = tx.quantity > 0;
              final badgeColor =
              isPositive ? AppColors.success : AppColors.danger;

              return ListTile(
                contentPadding: const EdgeInsets.symmetric(
                  horizontal: 16,
                  vertical: 8,
                ),
                leading: _productAvatar(tx.imagePath, 20),
                title: Row(
                  children: [
                    Flexible(
                      child: Text(
                        tx.productName ?? 'Product',
                        style: const TextStyle(
                          fontWeight: FontWeight.w800,
                          fontSize: 14,
                        ),
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                    const SizedBox(width: 8),
                    Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 8, vertical: 2),
                      decoration: BoxDecoration(
                        color: badgeColor.withValues(alpha: 0.12),
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: Text(
                        tx.transactionType,
                        style: TextStyle(
                          fontSize: 10.5,
                          fontWeight: FontWeight.w700,
                          color: badgeColor,
                        ),
                      ),
                    ),
                  ],
                ),
                subtitle: Padding(
                  padding: const EdgeInsets.only(top: 3),
                  child: Text(
                    'Batch: ${tx.batchNumber ?? "DEFAULT"} • ${tx.createdAt.substring(0, 10)}${(tx.notes != null && tx.notes!.isNotEmpty) ? " • ${tx.notes}" : ""}',
                    style:
                    TextStyle(fontSize: 12, color: _muted(context)),
                  ),
                ),
                trailing: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    Text(
                      '${isPositive ? "+" : ""}${Formatters.number(tx.quantity)}',
                      style: TextStyle(
                        fontWeight: FontWeight.w800,
                        color: badgeColor,
                        fontSize: 14,
                      ),
                    ),
                    Text(
                      'Bal: ${Formatters.number(tx.newBalance)}',
                      style: TextStyle(
                        fontSize: 11.5,
                        fontWeight: FontWeight.w600,
                        color: _muted(context),
                      ),
                    ),
                  ],
                ),
              );
            },
          ),
        ),
      ],
    );
  }

  // ───────────────────────────── TAB 2: BATCHES ─────────────────────────────

  Widget _buildBatchesTab(ProductProvider productProvider, String symbol) {
    final q = _batchSearchController.text.trim().toLowerCase();
    final products = productProvider.products.where((p) {
      if (q.isEmpty) return true;
      return p.name.toLowerCase().contains(q) ||
          p.sku.toLowerCase().contains(q) ||
          p.batches.any((b) => b.batchNumber.toLowerCase().contains(q));
    }).toList();

    return Column(
      children: [
        Container(
          padding: EdgeInsets.zero,
          decoration: _cardDeco(context),
          child: Row(
            children: [
              SizedBox(
                width: 280,
                child: TextField(
                  controller: _batchSearchController,
                  onChanged: (_) => setState(() {}),
                  decoration: _filterDeco(
                    'Search product, SKU, or batch #...',
                    icon: Icons.search_rounded,
                  ),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 12),
        Container(
          padding: EdgeInsets.zero,
          decoration: _cardDeco(context),
          child: products.isEmpty
              ? _emptyState(
              Icons.batch_prediction_outlined, 'No product batches found.')
              : ListView.separated(
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            itemCount: products.length,
            separatorBuilder: (_, __) => const Divider(height: 1),
            itemBuilder: (ctx, idx) {
              final p = products[idx];
              return ExpansionTile(
                leading: _productAvatar(p.imagePath, 20),
                title: Text(
                  p.name,
                  style: const TextStyle(
                    fontWeight: FontWeight.w800,
                    fontSize: 14,
                  ),
                ),
                subtitle: Text(
                  'SKU: ${p.sku} • ${p.batches.length} Batch${p.batches.length == 1 ? '' : 'es'} • Stock: ${Formatters.number(p.currentStock)} ${p.unit}',
                  style: TextStyle(fontSize: 12, color: _muted(context)),
                ),
                children: [
                  p.batches.isEmpty
                      ? Padding(
                    padding: const EdgeInsets.all(12.0),
                    child: Text(
                      'No active batches found.',
                      style: TextStyle(color: _muted(context)),
                    ),
                  )
                      : ListView.builder(
                    shrinkWrap: true,
                    physics: const NeverScrollableScrollPhysics(),
                    itemCount: p.batches.length,
                    itemBuilder: (bCtx, bIdx) {
                      final b = p.batches[bIdx];
                      return ListTile(
                        dense: true,
                        leading: _productAvatar(p.imagePath, 16),
                        title: Text(
                          'Batch #${b.batchNumber}',
                          style: const TextStyle(
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        subtitle: Text(
                          'MFD: ${b.manufacturingDate ?? "N/A"} | Expiry: ${b.expiryDate ?? "N/A"}',
                          style: TextStyle(
                            fontSize: 11.5,
                            color: _muted(context),
                          ),
                        ),
                        trailing: Text(
                          'Available: ${Formatters.number(b.availableQuantity)} ${p.unit}\nPrice: ${Formatters.currency(b.retailPrice, symbol: symbol)}',
                          textAlign: TextAlign.right,
                          style: const TextStyle(
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      );
                    },
                  ),
                ],
              );
            },
          ),
        ),
      ],
    );
  }

  // ───────────────────────────── TAB 3: EXPIRY ─────────────────────────────

  Widget _buildExpiryTab(ReportProvider report, String symbol) {
    final batchService = BatchService();

    return FutureBuilder<List<BatchModel>>(
      future: _expiryDaysFilter == 0
          ? batchService.getExpiredBatches()
          : batchService.getNearExpiryBatches(daysLimit: _expiryDaysFilter),
      builder: (ctx, snapshot) {
        if (!snapshot.hasData) {
          return Container(
            height: 180,
            decoration: _cardDeco(context),
            child: const Center(child: CircularProgressIndicator()),
          );
        }

        final batches = snapshot.data!;
        final double riskValuation = batches.fold(
          0.0,
              (sum, b) => sum + (b.availableQuantity * b.purchasePrice),
        );

        return Column(
          children: [
            Container(
              padding: EdgeInsets.zero,
              decoration: _cardDeco(context),
              child: Row(
                children: [
                  Expanded(
                    child: Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: [
                        ChoiceChip(
                          label: const Text('Expiring in 90 Days'),
                          selected: _expiryDaysFilter == 90,
                          onSelected: (_) =>
                              setState(() => _expiryDaysFilter = 90),
                        ),
                        ChoiceChip(
                          label: const Text('30 Days'),
                          selected: _expiryDaysFilter == 30,
                          onSelected: (_) =>
                              setState(() => _expiryDaysFilter = 30),
                        ),
                        ChoiceChip(
                          label: const Text('7 Days'),
                          selected: _expiryDaysFilter == 7,
                          onSelected: (_) =>
                              setState(() => _expiryDaysFilter = 7),
                        ),
                        ChoiceChip(
                          label: const Text('Already Expired'),
                          selected: _expiryDaysFilter == 0,
                          selectedColor: AppColors.danger,
                          labelStyle: TextStyle(
                            color: _expiryDaysFilter == 0 ? Colors.white : null,
                          ),
                          onSelected: (_) =>
                              setState(() => _expiryDaysFilter = 0),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 8),
                  Chip(
                    label: Text(
                      'Risk: ${Formatters.currency(riskValuation, symbol: symbol)}',
                      style: const TextStyle(fontWeight: FontWeight.w700),
                    ),
                    backgroundColor: AppColors.warningBg,
                  ),
                ],
              ),
            ),
            const SizedBox(height: 12),
            Container(
              decoration: _cardDeco(context),
              clipBehavior: Clip.antiAlias,
              child: batches.isEmpty
                  ? _emptyState(
                Icons.timer_off_outlined,
                'No product batches matched this expiry filter.',
              )
                  : ListView.separated(
                shrinkWrap: true,
                physics: const NeverScrollableScrollPhysics(),
                itemCount: batches.length,
                separatorBuilder: (_, __) => const Divider(height: 1),
                itemBuilder: (bCtx, idx) {
                  final b = batches[idx];
                  return ListTile(
                    contentPadding: const EdgeInsets.symmetric(
                      horizontal: 14,
                      vertical: 6,
                    ),
                    leading: _productAvatar(null, 18),
                    title: Text(
                      'Batch #${b.batchNumber}',
                      style: const TextStyle(fontWeight: FontWeight.w800),
                    ),
                    subtitle: Text(
                      'Expiry Date: ${b.expiryDate ?? "N/A"}',
                      style: TextStyle(color: _muted(context)),
                    ),
                    trailing: Text(
                      'Qty: ${Formatters.number(b.availableQuantity)} Pcs\nVal: ${Formatters.currency(b.availableQuantity * b.purchasePrice, symbol: symbol)}',
                      textAlign: TextAlign.right,
                      style: const TextStyle(
                        fontWeight: FontWeight.w800,
                        color: AppColors.danger,
                      ),
                    ),
                  );
                },
              ),
            ),
          ],
        );
      },
    );
  }

  // ───────────────────────────── TAB 4: REORDER SUGGESTIONS ─────────────────────────────

  Widget _buildReorderTab(InventoryProvider invProvider, String symbol) {
    final reorderList = invProvider.reorderSuggestions;

    return Container(
      padding: EdgeInsets.zero,
      decoration: _cardDeco(context),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _sectionTitle(
            Icons.warning_amber_rounded,
            'Low Stock Product Reorder Suggestions',
            AppColors.warning,
            subtitle: 'Products below minimum alert threshold.',
            trailing: ElevatedButton.icon(
              style: ElevatedButton.styleFrom(
                backgroundColor: AppColors.primary,
                foregroundColor: Colors.white,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(10),
                ),
              ),
              icon: const Icon(Icons.add_shopping_cart, size: 16),
              label: const Text('Create PO'),
              onPressed: () =>
                  Navigator.pushNamed(context, AppRoutes.purchases),
            ),
          ),
          const Divider(height: 20),
          reorderList.isEmpty
              ? _emptyState(
            Icons.check_circle_outline_rounded,
            'All products have adequate stock levels above reorder threshold.',
          )
              : ListView.separated(
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            itemCount: reorderList.length,
            separatorBuilder: (_, __) => const Divider(height: 1),
            itemBuilder: (ctx, idx) {
              final item = reorderList[idx];
              return ListTile(
                contentPadding: const EdgeInsets.symmetric(
                  horizontal: 4,
                  vertical: 6,
                ),
                leading: _productAvatar(item.imagePath, 20),
                title: Text(
                  item.productName,
                  style: const TextStyle(fontWeight: FontWeight.w800),
                ),
                subtitle: Text(
                  'SKU: ${item.sku} | Min Alert Threshold: ${Formatters.number(item.minStock)} ${item.unit}',
                  style:
                  TextStyle(fontSize: 12, color: _muted(context)),
                ),
                trailing: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                  decoration: BoxDecoration(
                    color: AppColors.warningBg,
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    mainAxisAlignment: MainAxisAlignment.center,
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: [
                      Text(
                        'Current: ${Formatters.number(item.currentStock)} ${item.unit}',
                        style: const TextStyle(
                          fontSize: 11,
                          color: AppColors.danger,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                      Text(
                        'Suggest Buy: +${Formatters.number(item.suggestedReorderQty)} ${item.unit}',
                        style: const TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w800,
                          color: AppColors.primary,
                        ),
                      ),
                    ],
                  ),
                ),
              );
            },
          ),
        ],
      ),
    );
  }

  // ───────────────────────────── STAFF COMPACT STOCK LOOKUP ─────────────────────────────

  Widget _buildStaffStockSummaryLine({
    required double totalProducts,
    required double lowStockCount,
  }) {
    final dark = _isDark(context);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
      decoration: _cardDeco(context),
      child: Row(
        children: [
          Expanded(
            child: Row(
              children: [
                Container(
                  padding: const EdgeInsets.all(8),
                  decoration: BoxDecoration(
                    color: AppColors.primary.withValues(alpha: 0.12),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: const Icon(
                    Icons.inventory_2_rounded,
                    color: AppColors.primary,
                    size: 20,
                  ),
                ),
                const SizedBox(width: 10),
                Flexible(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Available Stock',
                        style: TextStyle(
                          fontSize: 11,
                          color: _muted(context),
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      Text(
                        '${Formatters.number(totalProducts)} Items',
                        style: const TextStyle(
                          fontSize: 15.5,
                          fontWeight: FontWeight.w800,
                          color: AppColors.primary,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          Container(
            height: 32,
            width: 1,
            color: dark ? Colors.white12 : Colors.grey.shade300,
          ),
          Expanded(
            child: InkWell(
              borderRadius: BorderRadius.circular(10),
              onTap: () =>
                  setState(() => _staffOnlyLowStock = !_staffOnlyLowStock),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.end,
                children: [
                  Container(
                    padding: const EdgeInsets.all(8),
                    decoration: BoxDecoration(
                      color: AppColors.warning.withValues(alpha: 0.12),
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: const Icon(
                      Icons.warning_amber_rounded,
                      color: AppColors.warning,
                      size: 20,
                    ),
                  ),
                  const SizedBox(width: 10),
                  Flexible(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          _staffOnlyLowStock
                              ? 'Showing Low Stock'
                              : 'Low Stock Alert',
                          style: TextStyle(
                            fontSize: 11,
                            color: _muted(context),
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        Text(
                          '${Formatters.number(lowStockCount)} Items',
                          style: const TextStyle(
                            fontSize: 15.5,
                            fontWeight: FontWeight.w800,
                            color: AppColors.warning,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildStaffProductListView(ProductProvider productProvider) {
    final categoryProvider = Provider.of<CategoryProvider>(context);
    final categories = categoryProvider.categories;
    final query = _staffSearchController.text.trim().toLowerCase();

    final filteredProducts = productProvider.products.where((p) {
      final matchesSearch = query.isEmpty ||
          p.name.toLowerCase().contains(query) ||
          p.sku.toLowerCase().contains(query) ||
          (p.barcode?.toLowerCase().contains(query) ?? false);

      final matchesCategory = _staffSelectedCategoryId == null ||
          _staffSelectedCategoryId == 0 ||
          p.categoryId == _staffSelectedCategoryId;

      final matchesLowFilter =
          !_staffOnlyLowStock || p.isLowStock || p.isOutOfStock;

      return matchesSearch && matchesCategory && matchesLowFilter;
    }).toList();

    return Container(
      padding: EdgeInsets.zero,
      decoration: _cardDeco(context),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                  color: AppColors.primary.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: const Icon(
                  Icons.inventory_2_outlined,
                  color: AppColors.primary,
                  size: 20,
                ),
              ),
              const SizedBox(width: 10),
              const Expanded(
                child: Text(
                  'Stock Availability List',
                  style: TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
              FilterChip(
                label: const Text('Low Stock Only',
                    style: TextStyle(fontSize: 11)),
                selected: _staffOnlyLowStock,
                onSelected: (v) => setState(() => _staffOnlyLowStock = v),
              ),
              const SizedBox(width: 8),
              Text(
                '${filteredProducts.length}',
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w800,
                  color: _muted(context),
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          TextField(
            controller: _staffSearchController,
            onChanged: (_) => setState(() {}),
            decoration: InputDecoration(
              hintText: 'Search product name, SKU, or barcode...',
              prefixIcon: const Icon(Icons.search_rounded),
              suffixIcon: query.isNotEmpty
                  ? IconButton(
                icon: const Icon(Icons.clear_rounded),
                onPressed: () {
                  _staffSearchController.clear();
                  setState(() {});
                },
              )
                  : null,
              isDense: true,
              filled: true,
              fillColor:
              _isDark(context) ? Colors.white10 : Colors.grey.shade100,
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(14),
                borderSide: BorderSide.none,
              ),
            ),
          ),
          const SizedBox(height: 12),
          if (categories.isNotEmpty)
            SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(
                children: [
                  Padding(
                    padding: const EdgeInsets.only(right: 8),
                    child: ChoiceChip(
                      label: const Text('All Categories'),
                      selected: _staffSelectedCategoryId == null,
                      showCheckmark: false,
                      selectedColor: AppColors.primary,
                      shape: const StadiumBorder(),
                      labelStyle: TextStyle(
                        color: _staffSelectedCategoryId == null
                            ? Colors.white
                            : null,
                        fontWeight: _staffSelectedCategoryId == null
                            ? FontWeight.bold
                            : FontWeight.w500,
                        fontSize: 12,
                      ),
                      onSelected: (_) =>
                          setState(() => _staffSelectedCategoryId = null),
                    ),
                  ),
                  for (final cat in categories)
                    Padding(
                      padding: const EdgeInsets.only(right: 8),
                      child: ChoiceChip(
                        label: Text(cat.name),
                        selected: _staffSelectedCategoryId == cat.id,
                        showCheckmark: false,
                        selectedColor: AppColors.primary,
                        shape: const StadiumBorder(),
                        labelStyle: TextStyle(
                          color: _staffSelectedCategoryId == cat.id
                              ? Colors.white
                              : null,
                          fontWeight: _staffSelectedCategoryId == cat.id
                              ? FontWeight.bold
                              : FontWeight.w500,
                          fontSize: 12,
                        ),
                        onSelected: (selected) => setState(() {
                          _staffSelectedCategoryId = selected ? cat.id : null;
                        }),
                      ),
                    ),
                ],
              ),
            ),
          const SizedBox(height: 14),
          const Divider(height: 1),
          const SizedBox(height: 8),
          filteredProducts.isEmpty
              ? _emptyState(
            Icons.inventory_2_outlined,
            'No matching products found in stock.',
          )
              : ListView.separated(
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            itemCount: filteredProducts.length,
            separatorBuilder: (_, __) => const Divider(height: 1),
            itemBuilder: (context, index) {
              final p = filteredProducts[index];
              final isOut = p.isOutOfStock;
              final isLow = p.isLowStock;
              final badgeColor = isOut
                  ? AppColors.danger
                  : (isLow ? AppColors.warning : AppColors.success);

              final badgeText = isOut
                  ? 'Out of Stock'
                  : (isLow
                  ? '${p.currentStock.toStringAsFixed(0)} ${p.unit} (Low)'
                  : '${p.currentStock.toStringAsFixed(0)} ${p.unit}');

              return ListTile(
                contentPadding: const EdgeInsets.symmetric(
                  horizontal: 4,
                  vertical: 4,
                ),
                onTap: () => _showStaffProductDetailsSheet(context, p),
                leading: _productAvatar(p.imagePath, 22),
                title: Text(
                  p.name,
                  style: const TextStyle(
                    fontWeight: FontWeight.w800,
                    fontSize: 14,
                  ),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
                subtitle: Text(
                  'SKU: ${p.sku}${p.barcode != null && p.barcode!.isNotEmpty ? " • BC: ${p.barcode}" : ""}${p.categoryName != null ? " • ${p.categoryName}" : ""}',
                  style: TextStyle(
                    fontSize: 11.5,
                    color: _muted(context),
                  ),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
                trailing: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 5,
                  ),
                  decoration: BoxDecoration(
                    color: badgeColor.withValues(alpha: 0.12),
                    borderRadius: BorderRadius.circular(20),
                    border: Border.all(
                      color: badgeColor.withValues(alpha: 0.3),
                    ),
                  ),
                  child: Text(
                    badgeText,
                    style: TextStyle(
                      color: badgeColor,
                      fontWeight: FontWeight.w800,
                      fontSize: 11.5,
                    ),
                  ),
                ),
              );
            },
          ),
        ],
      ),
    );
  }

  Widget _infoChip(String label, String value, {Color? color}) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      decoration: BoxDecoration(
        color: (color ?? AppColors.primary).withValues(alpha: 0.10),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
          color: (color ?? AppColors.primary).withValues(alpha: 0.25),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            label,
            style: TextStyle(
              fontSize: 10.5,
              color: _muted(context),
              fontWeight: FontWeight.w600,
            ),
          ),
          const SizedBox(height: 2),
          Text(
            value,
            style: TextStyle(
              fontSize: 13,
              fontWeight: FontWeight.w800,
              color: color ?? AppColors.primary,
            ),
          ),
        ],
      ),
    );
  }

  void _showStaffProductDetailsSheet(BuildContext context, ProductModel p) {
    showModalBottomSheet(
      context: context,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(22)),
      ),
      builder: (ctx) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  _productAvatar(p.imagePath, 26),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          p.name,
                          style: const TextStyle(
                            fontSize: 17,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                        Text(
                          'SKU: ${p.sku} | Barcode: ${p.barcode ?? "N/A"}',
                          style: TextStyle(
                            fontSize: 12,
                            color: _muted(context),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              const Divider(height: 24),
              Wrap(
                spacing: 10,
                runSpacing: 10,
                children: [
                  _infoChip('Category', p.categoryName ?? 'General'),
                  if (p.brand != null) _infoChip('Brand', p.brand!),
                  _infoChip(
                    'Current Stock',
                    '${p.currentStock.toStringAsFixed(0)} ${p.unit}',
                    color: p.isOutOfStock
                        ? AppColors.danger
                        : (p.isLowStock
                        ? AppColors.warning
                        : AppColors.success),
                  ),
                  _infoChip('Min Stock Threshold',
                      '${p.minStock.toStringAsFixed(0)} ${p.unit}'),
                  if (p.gstRate > 0)
                    _infoChip('GST Rate', '${Formatters.number(p.gstRate)}%'),
                ],
              ),
              const SizedBox(height: 16),
              SizedBox(
                width: double.infinity,
                child: ElevatedButton.icon(
                  style: ElevatedButton.styleFrom(
                    backgroundColor: AppColors.primary,
                    foregroundColor: Colors.white,
                    padding: const EdgeInsets.symmetric(vertical: 12),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                  ),
                  icon: const Icon(Icons.add_alert_rounded, size: 18),
                  label: const Text(
                    'Request Restock from Admin',
                    style: TextStyle(fontWeight: FontWeight.w700),
                  ),
                  onPressed: () {
                    Navigator.pop(ctx);
                    _showRestockRequestDialog(context, p);
                  },
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

// ───────────────────────────── small shared widgets ─────────────────────────────

class _Reveal extends StatelessWidget {
  final int index;
  final Widget child;
  const _Reveal({required this.index, required this.child});

  @override
  Widget build(BuildContext context) {
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: 0, end: 1),
      duration: Duration(milliseconds: 340 + index * 70),
      curve: Curves.easeOutCubic,
      builder: (_, v, c) => Opacity(
        opacity: v,
        child: Transform.translate(
          offset: Offset(0, (1 - v) * 12),
          child: c,
        ),
      ),
      child: child,
    );
  }
}