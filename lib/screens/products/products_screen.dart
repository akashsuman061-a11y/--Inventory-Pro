import 'dart:io';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';
import 'package:provider/provider.dart';
import '../../components/app_layout.dart';
import '../../core/constants/app_colors.dart';
import '../../core/utils/barcode_utils.dart';
import '../../core/utils/formatters.dart';
import '../../core/utils/ui_utils.dart';
import '../../models/category_model.dart';
import '../../models/product_model.dart';
import '../../providers/auth_provider.dart';
import '../../providers/category_provider.dart';
import '../../providers/inventory_provider.dart';
import '../../providers/product_provider.dart';
import '../../providers/settings_provider.dart';
import '../../routes/app_routes.dart';
import '../../services/barcode_lookup_service.dart';
import '../../services/notification_service.dart';
import '../../services/restock_request_service.dart';
import '../inventory/barcode_scanner_screen.dart';
import '../purchases/purchase_form_dialog.dart';
import 'barcode_label_dialog.dart';

// ═════════════════════════════════════════════════════════════════════════════
//  PRODUCTS LIST SCREEN
// ═════════════════════════════════════════════════════════════════════════════

class ProductsScreen extends StatefulWidget {
  const ProductsScreen({super.key});

  @override
  State<ProductsScreen> createState() => _ProductsScreenState();
}

class _ProductsScreenState extends State<ProductsScreen>
    with SingleTickerProviderStateMixin {
  final TextEditingController _searchController = TextEditingController();
  final ScrollController _scrollController = ScrollController();
  late final TabController _tabController =
      TabController(length: 2, vsync: this)..addListener(_handleTabChanged);
  bool _isFilterBarVisible = true;
  bool _isGridView = false;
  double _lastScrollOffset = 0.0;
  int _selectedTabIndex = 0;

  @override
  void initState() {
    super.initState();
    _scrollController.addListener(_onScroll);
  }

  void _handleTabChanged() {
    if (_selectedTabIndex == _tabController.index) return;
    setState(() => _selectedTabIndex = _tabController.index);
  }

  void _onScroll() {
    if (!_scrollController.hasClients) return;
    final currentOffset = _scrollController.offset;
    if (currentOffset > _lastScrollOffset + 15 &&
        currentOffset > 50 &&
        _isFilterBarVisible) {
      setState(() {
        _isFilterBarVisible = false;
      });
    } else if ((currentOffset < _lastScrollOffset - 15 ||
            currentOffset <= 10) &&
        !_isFilterBarVisible) {
      setState(() {
        _isFilterBarVisible = true;
      });
    }
    _lastScrollOffset = currentOffset;
  }

  @override
  void dispose() {
    _tabController.removeListener(_handleTabChanged);
    _tabController.dispose();
    _scrollController.removeListener(_onScroll);
    _scrollController.dispose();
    _searchController.dispose();
    super.dispose();
  }

  // ───────────────────────────── helpers ─────────────────────────────

  bool _isDark(BuildContext c) => Theme.of(c).brightness == Brightness.dark;
  Color _muted(BuildContext c) => _isDark(c) ? Colors.white60 : Colors.black54;

  BoxDecoration _cardDeco(BuildContext c) => BoxDecoration(
        color: Theme.of(c).colorScheme.surface,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(
          color: Theme.of(c).colorScheme.outlineVariant.withValues(alpha: 0.55),
        ),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: _isDark(c) ? 0.16 : 0.045),
            blurRadius: 16,
            offset: const Offset(0, 5),
          ),
        ],
      );

  Widget _productAvatar(String? path, double radius, {double? borderRadius}) {
    final s = path ?? '';
    final isNet = s.startsWith('http');
    ImageProvider<Object>? img;
    if (isNet) {
      img = NetworkImage(s);
    } else if (s.isNotEmpty) {
      img = FileImage(File(s));
    }

    if (borderRadius != null) {
      return Container(
        width: radius * 2,
        height: radius * 2,
        decoration: BoxDecoration(
          color: AppColors.primary.withValues(alpha: 0.1),
          borderRadius: BorderRadius.circular(borderRadius),
        ),
        clipBehavior: Clip.antiAlias,
        child: img != null
            ? Image(
                image: img,
                fit: BoxFit.cover,
                errorBuilder: (_, __, ___) => Icon(Icons.inventory_2,
                    size: radius, color: AppColors.primary),
              )
            : Icon(Icons.inventory_2, size: radius, color: AppColors.primary),
      );
    }

    return CircleAvatar(
      radius: radius,
      backgroundColor: AppColors.primary.withValues(alpha: 0.1),
      child: img == null
          ? Icon(Icons.inventory_2, size: radius, color: AppColors.primary)
          : ClipOval(
              child: Image(
                image: img,
                width: radius * 2,
                height: radius * 2,
                fit: BoxFit.cover,
                errorBuilder: (_, __, ___) => Icon(Icons.inventory_2,
                    size: radius, color: AppColors.primary),
              ),
            ),
    );
  }

  ({Color bg, Color fg, String label}) _stockInfo(ProductModel p) {
    if (p.isOutOfStock) {
      return (bg: AppColors.dangerBg, fg: AppColors.danger, label: 'Out');
    }
    if (p.isLowStock) {
      return (bg: AppColors.warningBg, fg: AppColors.warning, label: 'Low');
    }
    return (bg: AppColors.successBg, fg: AppColors.success, label: 'In Stock');
  }

  double _marginPercent(ProductModel p) {
    if (p.sellingPrice <= 0) return 0.0;
    return ((p.sellingPrice - p.purchasePrice) / p.sellingPrice) * 100;
  }

  void _showProductForm(
    BuildContext context, {
    ProductModel? product,
    bool autoLookupBarcode = false,
  }) {
    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (context) => ProductFormDialog(
        product: product,
        autoLookupBarcode: autoLookupBarcode,
      ),
    );
  }

  // ───────────────────────────── row actions ─────────────────────────────

  Future<void> _generateBarcode(
      ProductProvider provider, ProductModel p) async {
    final newBarcode = BarcodeUtils.generateEan13WithCheckDigit(
      '890${DateTime.now().millisecondsSinceEpoch.toString().substring(4)}',
    );
    final updated = p.copyWith(barcode: newBarcode);
    final success = await provider.updateProduct(updated);
    if (success && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
            content: Text('Generated Barcode: $newBarcode'),
            backgroundColor: AppColors.success),
      );
    }
  }

  void _duplicate(ProductModel p) {
    final duplicated = p.copyWith(
      id: null,
      name: '${p.name} (Copy)',
      sku:
          'SKU-${DateTime.now().millisecondsSinceEpoch.toString().substring(7)}',
      barcode: null,
      currentStock: 0.0,
      createdAt: DateTime.now().toIso8601String(),
      updatedAt: DateTime.now().toIso8601String(),
    );
    _showProductForm(context, product: duplicated);
  }

  void _printLabels(ProductModel p) {
    showDialog(
        context: context, builder: (ctx) => BarcodeLabelDialog(product: p));
  }

  Future<void> _openRestockPurchase(ProductModel p) async {
    final isAdmin = Provider.of<AuthProvider>(context, listen: false).isAdmin;
    if (!isAdmin) {
      _showRestockRequestDialog(context, p);
      return;
    }
    await showDialog(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => PurchaseFormDialog(preselectedProduct: p),
    );
    if (!mounted) return;
    await Provider.of<ProductProvider>(context, listen: false).loadProducts();
  }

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

              try {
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
                  message:
                      '${auth.currentUser?.name ?? "Staff"} requested $qty ${product.unit} of ${product.name}.',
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
              } catch (e) {
                if (context.mounted) {
                  UiUtils.showTopMessage(
                    context,
                    'Failed to send request: $e',
                    isError: true,
                  );
                }
              }
            },
            child: const Text('Send Request'),
          ),
        ],
      ),
    );
  }

  void _showQuickStockAdjustDialog(ProductModel p) {
    showDialog(
      context: context,
      builder: (ctx) => _QuickStockAdjustDialog(product: p),
    );
  }

  void _handleAction(
      String action, ProductModel p, ProductProvider provider, String symbol) {
    switch (action) {
      case 'details':
        _showProductDetails(context, p, symbol);
        break;
      case 'adjust_stock':
        _showQuickStockAdjustDialog(p);
        break;
      case 'restock':
        _openRestockPurchase(p);
        break;
      case 'labels':
        _printLabels(p);
        break;
      case 'barcode':
        _generateBarcode(provider, p);
        break;
      case 'duplicate':
        _duplicate(p);
        break;
      case 'edit':
        _showProductForm(context, product: p);
        break;
      case 'delete':
        _confirmDelete(context, p);
        break;
    }
  }

  // ───────────────────────────── details sheet ─────────────────────────────

  void _showProductDetails(
      BuildContext context, ProductModel product, String symbol) async {
    final provider = Provider.of<ProductProvider>(context, listen: false);
    final isAdmin = Provider.of<AuthProvider>(context, listen: false).isAdmin;
    final fullProduct =
        await provider.getProductDetails(product.id!) ?? product;

    if (!context.mounted) return;

    final profit = fullProduct.sellingPrice - fullProduct.purchasePrice;
    final margin = _marginPercent(fullProduct);
    final stockValue = fullProduct.currentStock * fullProduct.purchasePrice;
    final stock = _stockInfo(fullProduct);

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(24))),
      builder: (ctx) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    _productAvatar(fullProduct.imagePath, 32, borderRadius: 16),
                    const SizedBox(width: 16),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(fullProduct.name,
                              style: const TextStyle(
                                  fontSize: 20, fontWeight: FontWeight.w800)),
                          const SizedBox(height: 2),
                          Text(
                            'SKU: ${fullProduct.sku}  •  BC: ${fullProduct.barcode ?? "N/A"}',
                            style:
                                TextStyle(fontSize: 12.5, color: _muted(ctx)),
                          ),
                          if (fullProduct.brand != null ||
                              (fullProduct.hsnSac != null &&
                                  fullProduct.hsnSac!.isNotEmpty))
                            Padding(
                              padding: const EdgeInsets.only(top: 2),
                              child: Text(
                                [
                                  if (fullProduct.brand != null)
                                    'Brand: ${fullProduct.brand}',
                                  if (fullProduct.hsnSac != null &&
                                      fullProduct.hsnSac!.isNotEmpty)
                                    'HSN: ${fullProduct.hsnSac}',
                                ].join('  •  '),
                                style: const TextStyle(
                                    color: AppColors.primary,
                                    fontWeight: FontWeight.bold,
                                    fontSize: 12.5),
                              ),
                            ),
                        ],
                      ),
                    ),
                    _statusPill(fullProduct.status),
                  ],
                ),
                const SizedBox(height: 16),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    _tag(
                      Icons.category_outlined,
                      '${fullProduct.categoryName ?? "General"}${fullProduct.subcategoryName != null ? " › ${fullProduct.subcategoryName}" : ""}',
                      AppColors.primary,
                    ),
                    _tag(
                      Icons.inventory_2_outlined,
                      '${Formatters.number(fullProduct.currentStock)} ${fullProduct.unit} (Min: ${Formatters.number(fullProduct.minStock)})',
                      stock.fg,
                    ),
                  ],
                ),
                const SizedBox(height: 16),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    FilledButton.icon(
                      onPressed: () {
                        Navigator.pop(ctx);
                        _showProductForm(context, product: fullProduct);
                      },
                      icon: const Icon(Icons.edit, size: 16),
                      label: const Text('Edit'),
                    ),
                    OutlinedButton.icon(
                      onPressed: () {
                        Navigator.pop(ctx);
                        _showQuickStockAdjustDialog(fullProduct);
                      },
                      icon: const Icon(Icons.tune_rounded, size: 16),
                      label: const Text('Adjust Stock'),
                    ),
                    OutlinedButton.icon(
                      onPressed: () {
                        Navigator.pop(ctx);
                        _openRestockPurchase(fullProduct);
                      },
                      icon: const Icon(Icons.add_shopping_cart_rounded,
                          size: 16, color: AppColors.success),
                      label: const Text('Restock'),
                    ),
                    OutlinedButton.icon(
                      onPressed: () {
                        Navigator.pop(ctx);
                        _printLabels(fullProduct);
                      },
                      icon: const Icon(Icons.print,
                          size: 16, color: Colors.purple),
                      label: const Text('Labels'),
                    ),
                  ],
                ),
                const Divider(height: 28),
                const Text('Pricing, Valuation & Margin',
                    style:
                        TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
                const SizedBox(height: 12),
                Wrap(
                  spacing: 10,
                  runSpacing: 10,
                  children: [
                    if (isAdmin)
                      _infoChip(
                          'Purchase Price',
                          Formatters.currency(fullProduct.purchasePrice,
                              symbol: symbol)),
                    _infoChip(
                        'Retail Price',
                        Formatters.currency(fullProduct.sellingPrice,
                            symbol: symbol)),
                    _infoChip(
                        'Wholesale Price',
                        Formatters.currency(fullProduct.wholesalePrice,
                            symbol: symbol)),
                    if (isAdmin) ...[
                      _infoChip(
                        'Unit Profit',
                        Formatters.currency(profit, symbol: symbol),
                        color:
                            profit >= 0 ? AppColors.success : AppColors.danger,
                      ),
                      _infoChip(
                        'Margin %',
                        '${margin.toStringAsFixed(1)}%',
                        color: margin >= 15
                            ? AppColors.success
                            : AppColors.warning,
                      ),
                      _infoChip('Stock Value',
                          Formatters.currency(stockValue, symbol: symbol),
                          color: Colors.teal),
                    ],
                    _infoChip('GST Rate',
                        '${Formatters.number(fullProduct.gstRate)}%'),
                  ],
                ),
                if (fullProduct.description != null &&
                    fullProduct.description!.isNotEmpty)
                  Padding(
                    padding: const EdgeInsets.only(top: 16.0),
                    child: Container(
                      width: double.infinity,
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: _isDark(ctx)
                            ? Colors.white.withValues(alpha: 0.04)
                            : Colors.grey.shade100,
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: Text(fullProduct.description!,
                          style: const TextStyle(fontSize: 13)),
                    ),
                  ),
                const Divider(height: 28),
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    const Text('Batch-Wise Stock Inventory',
                        style: TextStyle(
                            fontSize: 16, fontWeight: FontWeight.bold)),
                    Text(
                      '${fullProduct.batches.length} Active',
                      style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.bold,
                          color: _muted(ctx)),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                if (fullProduct.batches.isEmpty)
                  Text('No batch records found for this product.',
                      style: TextStyle(color: _muted(ctx)))
                else
                  ListView.separated(
                    shrinkWrap: true,
                    physics: const NeverScrollableScrollPhysics(),
                    itemCount: fullProduct.batches.length,
                    separatorBuilder: (_, __) => const SizedBox(height: 8),
                    itemBuilder: (ctx, idx) {
                      final b = fullProduct.batches[idx];
                      final expiry = b.expiryDate != null
                          ? DateTime.tryParse(b.expiryDate!)
                          : null;
                      final daysToExpiry =
                          expiry?.difference(DateTime.now()).inDays;
                      final isExpired =
                          daysToExpiry != null && daysToExpiry < 0;
                      final isExpiringSoon = daysToExpiry != null &&
                          daysToExpiry >= 0 &&
                          daysToExpiry <= 30;
                      final badgeColor = isExpired
                          ? AppColors.danger
                          : (isExpiringSoon
                              ? AppColors.warning
                              : AppColors.primary);

                      return Container(
                        padding: const EdgeInsets.all(12),
                        decoration: BoxDecoration(
                          color: badgeColor.withValues(alpha: 0.06),
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(
                              color: badgeColor.withValues(alpha: 0.25)),
                        ),
                        child: Row(
                          children: [
                            CircleAvatar(
                              radius: 15,
                              backgroundColor:
                                  badgeColor.withValues(alpha: 0.14),
                              child: Icon(Icons.layers_rounded,
                                  size: 16, color: badgeColor),
                            ),
                            const SizedBox(width: 12),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Row(
                                    children: [
                                      Text('Batch #${b.batchNumber}',
                                          style: const TextStyle(
                                              fontWeight: FontWeight.bold)),
                                      if (isExpired || isExpiringSoon) ...[
                                        const SizedBox(width: 8),
                                        Container(
                                          padding: const EdgeInsets.symmetric(
                                              horizontal: 6, vertical: 2),
                                          decoration: BoxDecoration(
                                            color: badgeColor.withValues(
                                                alpha: 0.16),
                                            borderRadius:
                                                BorderRadius.circular(10),
                                          ),
                                          child: Text(
                                            isExpired
                                                ? 'EXPIRED'
                                                : 'EXPIRING IN ${daysToExpiry}D',
                                            style: TextStyle(
                                                fontSize: 10,
                                                fontWeight: FontWeight.w800,
                                                color: badgeColor),
                                          ),
                                        ),
                                      ],
                                    ],
                                  ),
                                  const SizedBox(height: 2),
                                  Text(
                                    'MFD: ${b.manufacturingDate ?? "N/A"}  •  Expiry: ${b.expiryDate ?? "N/A"}',
                                    style: TextStyle(
                                        fontSize: 12, color: _muted(ctx)),
                                  ),
                                ],
                              ),
                            ),
                            Column(
                              crossAxisAlignment: CrossAxisAlignment.end,
                              children: [
                                Text(
                                  '${Formatters.number(b.availableQuantity)} ${fullProduct.unit}',
                                  style: const TextStyle(
                                      fontWeight: FontWeight.w800,
                                      fontSize: 13.5),
                                ),
                                Text(
                                  'Buy: ${Formatters.currency(b.purchasePrice, symbol: symbol)}',
                                  style: TextStyle(
                                      fontSize: 11, color: _muted(ctx)),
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
    );
  }

  Widget _statusPill(String status) {
    final active = status == 'active';
    final c = active ? AppColors.success : AppColors.danger;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
          color: c.withValues(alpha: 0.12),
          borderRadius: BorderRadius.circular(20)),
      child: Text(status.toUpperCase(),
          style:
              TextStyle(color: c, fontWeight: FontWeight.w800, fontSize: 11)),
    );
  }

  Widget _tag(IconData icon, String text, Color color) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
          color: color.withValues(alpha: 0.1),
          borderRadius: BorderRadius.circular(20)),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 14, color: color),
          const SizedBox(width: 6),
          Flexible(
            child: Text(
              text,
              style: TextStyle(
                  color: color, fontSize: 12, fontWeight: FontWeight.w700),
              overflow: TextOverflow.ellipsis,
            ),
          ),
        ],
      ),
    );
  }

  Widget _infoChip(String label, String val, {Color? color}) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      decoration: BoxDecoration(
        color: (color ?? AppColors.primary).withValues(alpha: 0.1),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(
            color: (color ?? AppColors.primary).withValues(alpha: 0.3)),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(fontSize: 11, color: Colors.grey)),
          Text(
            val,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
                fontWeight: FontWeight.bold,
                fontSize: 14,
                color: color ?? AppColors.primary),
          ),
        ],
      ),
    );
  }

  // ───────────────────────────── CSV / bulk / delete ─────────────────────────────

  void _showCsvExportDialog(
      BuildContext context, ProductProvider productProvider) {
    final csvStr = productProvider.exportToCsv();
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Row(
          children: [
            const Icon(Icons.download_for_offline, color: AppColors.primary),
            const SizedBox(width: 8),
            const Expanded(child: Text('Export Product Data (CSV)')),
            Text(
              '${productProvider.products.length} rows',
              style: TextStyle(fontSize: 12, color: _muted(ctx)),
            ),
          ],
        ),
        content: SizedBox(
          width: 520,
          child: Container(
            constraints: const BoxConstraints(maxHeight: 280),
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: _isDark(ctx) ? Colors.black26 : Colors.grey.shade100,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: Colors.grey.shade300),
            ),
            child: SingleChildScrollView(
              child: SelectableText(
                csvStr,
                style: const TextStyle(fontSize: 11.5, fontFamily: 'monospace'),
              ),
            ),
          ),
        ),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx), child: const Text('Close')),
          ElevatedButton.icon(
            icon: const Icon(Icons.copy, size: 16),
            label: const Text('Copy CSV'),
            onPressed: () async {
              final messenger = ScaffoldMessenger.of(context);
              await Clipboard.setData(ClipboardData(text: csvStr));
              if (!ctx.mounted) return;
              Navigator.pop(ctx);
              messenger.showSnackBar(
                const SnackBar(
                    content: Text('CSV copied to clipboard!'),
                    backgroundColor: AppColors.success),
              );
            },
          ),
        ],
      ),
    );
  }

  Future<void> _handleFastScanAndAdd(BuildContext context,
      ProductProvider productProvider, String symbol) async {
    final scanned = await Navigator.push<String>(
      context,
      MaterialPageRoute(
          builder: (_) => const BarcodeScannerScreen(mode: 'add_product')),
    );
    if (!mounted || scanned == null || scanned.trim().isEmpty) return;
    final code = scanned.trim();

    final existing = await productProvider.getProductByBarcode(code);
    if (!context.mounted) return;

    if (existing != null) {
      _showProductDetails(context, existing, symbol);
    } else {
      final newProduct = ProductModel(
        name: '',
        sku:
            'SKU-${DateTime.now().millisecondsSinceEpoch.toString().substring(7)}',
        barcode: code,
        categoryId: 1,
        purchasePrice: 0.0,
        sellingPrice: 0.0,
        currentStock: 0.0,
        minStock: 5.0,
        unit: 'pcs',
        createdAt: DateTime.now().toIso8601String(),
        updatedAt: DateTime.now().toIso8601String(),
      );
      _showProductForm(context, product: newProduct, autoLookupBarcode: true);
    }
  }

  Widget _buildProductTabs(BuildContext context) {
    final theme = Theme.of(context);
    return Container(
      padding: const EdgeInsets.all(5),
      decoration: BoxDecoration(
        color: theme.colorScheme.surfaceContainerHighest.withValues(alpha: 0.6),
        borderRadius: BorderRadius.circular(24),
      ),
      child: TabBar(
        controller: _tabController,
        labelColor: Colors.white,
        unselectedLabelColor: theme.brightness == Brightness.dark
            ? Colors.white60
            : AppColors.textSecondary,
        labelStyle: const TextStyle(fontWeight: FontWeight.w800, fontSize: 12),
        indicatorSize: TabBarIndicatorSize.tab,
        indicator: BoxDecoration(
          color: AppColors.primary,
          borderRadius: BorderRadius.circular(20),
          boxShadow: [
            BoxShadow(
              color: AppColors.primary.withValues(alpha: 0.35),
              blurRadius: 8,
              offset: const Offset(0, 2),
            ),
          ],
        ),
        dividerColor: Colors.transparent,
        tabs: const [
          Tab(
            height: 44,
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Icon(Icons.inventory_2_outlined, size: 18),
                SizedBox(width: 6),
                Text('All products'),
              ],
            ),
          ),
          Tab(
            height: 44,
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Icon(Icons.qr_code_scanner_rounded, size: 18),
                SizedBox(width: 6),
                Text('Scan & add'),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildScanAddTab(
      BuildContext context, ProductProvider productProvider, String symbol) {
    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(2, 12, 2, 100),
      child: Align(
        alignment: Alignment.topCenter,
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 720),
          child: Container(
            width: double.infinity,
            padding: const EdgeInsets.all(24),
            decoration: _cardDeco(context),
            child: Column(
              children: [
                Container(
                  width: 84,
                  height: 84,
                  decoration: BoxDecoration(
                    color: AppColors.primary.withValues(alpha: 0.1),
                    shape: BoxShape.circle,
                  ),
                  child: const Icon(
                    Icons.qr_code_scanner_rounded,
                    size: 42,
                    color: AppColors.primary,
                  ),
                ),
                const SizedBox(height: 18),
                const Text(
                  'Scan and add products faster',
                  textAlign: TextAlign.center,
                  style: TextStyle(fontSize: 20, fontWeight: FontWeight.w800),
                ),
                const SizedBox(height: 8),
                Text(
                  'Scan a barcode to open an existing product or start a new product form with online details filled in when available.',
                  textAlign: TextAlign.center,
                  style: TextStyle(color: _muted(context), height: 1.45),
                ),
                const SizedBox(height: 20),
                ElevatedButton.icon(
                  onPressed: () =>
                      _handleFastScanAndAdd(context, productProvider, symbol),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: AppColors.primary,
                    foregroundColor: Colors.white,
                    padding: const EdgeInsets.symmetric(
                        horizontal: 24, vertical: 14),
                    shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12)),
                  ),
                  icon: const Icon(Icons.qr_code_scanner_rounded, size: 22),
                  label: const Text('Scan Barcode Now',
                      style:
                          TextStyle(fontSize: 15, fontWeight: FontWeight.bold)),
                ),
                const SizedBox(height: 20),
                const Divider(),
                const SizedBox(height: 12),
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Icon(Icons.tips_and_updates_outlined,
                        color: AppColors.primary),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text(
                        'Review the product name, photo, price and stock before saving. If no online photo is available, add one from the product form.',
                        style: TextStyle(color: _muted(context), height: 1.4),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 18),
                OutlinedButton.icon(
                  onPressed: () => _showProductForm(context),
                  icon: const Icon(Icons.add_rounded),
                  label: const Text('Add product manually'),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  void _showCsvImportDialog(
      BuildContext context, ProductProvider provider) async {
    final TextEditingController csvInputController = TextEditingController();

    await showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Import Products from CSV'),
        content: SizedBox(
          width: 500,
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text('Paste raw CSV data with header format below:'),
                const SizedBox(height: 8),
                const SelectableText(
                  'Name,SKU,Barcode,Category,Subcategory,Brand,Purchase Price,Selling Price,Wholesale Price,GST Rate,Current Stock,Min Stock,Unit,Status,Description,Image URL',
                  style: TextStyle(
                      fontSize: 11,
                      fontFamily: 'monospace',
                      color: AppColors.primary),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: csvInputController,
                  maxLines: 8,
                  decoration: const InputDecoration(
                      hintText: 'Paste CSV rows here...',
                      border: OutlineInputBorder()),
                ),
              ],
            ),
          ),
        ),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
          ElevatedButton(
            onPressed: () async {
              final content = csvInputController.text.trim();
              if (content.isEmpty) return;

              final messenger = ScaffoldMessenger.of(context);
              final result = await provider.validateCsvImport(content);

              if (!context.mounted || !ctx.mounted) return;
              Navigator.pop(ctx);

              if (result.hasErrors) {
                showDialog(
                  context: context,
                  builder: (errCtx) => AlertDialog(
                    title: const Text('CSV Import Validation Errors'),
                    content: SizedBox(
                      width: 450,
                      height: 300,
                      child: ListView.builder(
                        itemCount: result.errors.length,
                        itemBuilder: (_, idx) => ListTile(
                          leading: const Icon(Icons.error,
                              color: AppColors.danger, size: 18),
                          title: Text(result.errors[idx],
                              style: const TextStyle(fontSize: 12)),
                        ),
                      ),
                    ),
                    actions: [
                      TextButton(
                          onPressed: () => Navigator.pop(errCtx),
                          child: const Text('Close')),
                      if (result.hasValidData)
                        ElevatedButton(
                          onPressed: () async {
                            Navigator.pop(errCtx);
                            final success = await provider
                                .importValidProducts(result.validProducts);
                            if (success) {
                              messenger.showSnackBar(
                                SnackBar(
                                  content: Text(
                                      'Successfully imported ${result.validProducts.length} valid products'),
                                  backgroundColor: AppColors.success,
                                ),
                              );
                            }
                          },
                          child: Text(
                              'Import Valid ${result.validProducts.length} Rows'),
                        ),
                    ],
                  ),
                );
              } else {
                final success =
                    await provider.importValidProducts(result.validProducts);
                if (success) {
                  messenger.showSnackBar(
                    SnackBar(
                      content: Text(
                          'Successfully imported ${result.validProducts.length} products'),
                      backgroundColor: AppColors.success,
                    ),
                  );
                }
              }
            },
            child: const Text('Validate & Import'),
          ),
        ],
      ),
    );
    Future.delayed(
        const Duration(milliseconds: 500), () => csvInputController.dispose());
  }

  void _showBulkCategoryDialog(BuildContext context, ProductProvider provider) {
    int? selectedCat;
    final categories =
        Provider.of<CategoryProvider>(context, listen: false).categories;

    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Bulk Category Assignment'),
        content: DropdownButtonFormField<int>(
          decoration: const InputDecoration(labelText: 'Select New Category'),
          items: categories
              .map((c) => DropdownMenuItem(value: c.id, child: Text(c.name)))
              .toList(),
          onChanged: (val) => selectedCat = val,
        ),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
          ElevatedButton(
            onPressed: () async {
              if (selectedCat != null) {
                final messenger = ScaffoldMessenger.of(context);
                Navigator.pop(ctx);
                final ok = await provider.bulkAssignCategory(selectedCat!);
                if (ok) {
                  messenger.showSnackBar(
                    const SnackBar(
                        content: Text('Category updated for selected products'),
                        backgroundColor: AppColors.success),
                  );
                }
              }
            },
            child: const Text('Apply'),
          ),
        ],
      ),
    );
  }

  void _showBulkGstDialog(BuildContext context, ProductProvider provider) {
    final gstController = TextEditingController(text: '18');
    showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) => AlertDialog(
          title: const Text('Bulk Update GST %'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              TextField(
                controller: gstController,
                keyboardType:
                    const TextInputType.numberWithOptions(decimal: true),
                decoration: const InputDecoration(
                  labelText: 'GST Rate (%)',
                  suffixText: '%',
                  border: OutlineInputBorder(),
                ),
              ),
              const SizedBox(height: 12),
              Wrap(
                spacing: 8,
                runSpacing: 6,
                children: [0, 5, 12, 18, 28].map((rate) {
                  return ActionChip(
                    label: Text('$rate%'),
                    onPressed: () =>
                        setDialogState(() => gstController.text = '$rate'),
                  );
                }).toList(),
              ),
            ],
          ),
          actions: [
            TextButton(
                onPressed: () => Navigator.pop(ctx),
                child: const Text('Cancel')),
            ElevatedButton(
              onPressed: () async {
                final rate = double.tryParse(gstController.text.trim());
                if (rate == null || rate < 0 || rate > 100) return;
                final messenger = ScaffoldMessenger.of(context);
                Navigator.pop(ctx);
                final ok = await provider.bulkUpdateGst(rate);
                if (ok) {
                  messenger.showSnackBar(
                    SnackBar(
                      content: Text(
                          'GST updated to ${Formatters.number(rate)}% for selected products'),
                      backgroundColor: AppColors.success,
                    ),
                  );
                }
              },
              child: const Text('Apply GST'),
            ),
          ],
        ),
      ),
    ).then((_) => Future.delayed(
        const Duration(milliseconds: 500), () => gstController.dispose()));
  }

  void _confirmBulkDelete(BuildContext context, ProductProvider provider) {
    final count = provider.selectedProductIds.length;
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Delete Selected Products'),
        content: Text(
          'Are you sure you want to delete $count selected product${count == 1 ? '' : 's'}? Historical sales and purchase records will be preserved.',
        ),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
          ElevatedButton(
            style: ElevatedButton.styleFrom(
                backgroundColor: AppColors.danger,
                foregroundColor: Colors.white),
            onPressed: () async {
              final messenger = ScaffoldMessenger.of(context);
              Navigator.pop(ctx);
              final ok = await provider.bulkDelete();
              if (ok) {
                messenger.showSnackBar(
                  SnackBar(
                      content: Text('$count products deleted successfully'),
                      backgroundColor: AppColors.success),
                );
              }
            },
            child: const Text('Delete All'),
          ),
        ],
      ),
    );
  }

  void _confirmDelete(BuildContext context, ProductModel product) {
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Delete Product'),
        content: Text(
          'Are you sure you want to delete "${product.name}"? Historical sales and purchases records will be preserved.',
        ),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
          ElevatedButton(
            style: ElevatedButton.styleFrom(
                backgroundColor: AppColors.danger,
                foregroundColor: Colors.white),
            onPressed: () async {
              final messenger = ScaffoldMessenger.of(context);
              Navigator.pop(ctx);
              final provider =
                  Provider.of<ProductProvider>(context, listen: false);
              final success = await provider.deleteProduct(product.id!);
              if (success) {
                messenger.showSnackBar(
                  const SnackBar(
                      content: Text('Product deleted successfully'),
                      backgroundColor: AppColors.success),
                );
              }
            },
            child: const Text('Delete'),
          ),
        ],
      ),
    );
  }

  // ───────────────────────────── build ─────────────────────────────

  @override
  Widget build(BuildContext context) {
    final productProvider = Provider.of<ProductProvider>(context);
    final categoryProvider = Provider.of<CategoryProvider>(context);
    final settingsProvider = Provider.of<SettingsProvider>(context);
    final symbol = settingsProvider.currencySymbol;

    return AppLayout(
      currentRoute: AppRoutes.products,
      title: 'Products',
      actions: _selectedTabIndex == 0
          ? [
              IconButton(
                icon: Icon(
                    _isGridView
                        ? Icons.view_list_rounded
                        : Icons.grid_view_rounded,
                    color: AppColors.primary),
                tooltip:
                    _isGridView ? 'Switch to List View' : 'Switch to Grid View',
                onPressed: () => setState(() => _isGridView = !_isGridView),
              ),
              PopupMenuButton<String>(
                tooltip: 'Product options',
                onSelected: (action) {
                  if (action == 'export') {
                    _showCsvExportDialog(context, productProvider);
                  } else {
                    _showCsvImportDialog(context, productProvider);
                  }
                },
                itemBuilder: (_) => const [
                  PopupMenuItem(
                    value: 'import',
                    child: Row(children: [
                      Icon(Icons.upload_file_rounded, size: 19),
                      SizedBox(width: 12),
                      Text('Import CSV')
                    ]),
                  ),
                  PopupMenuItem(
                    value: 'export',
                    child: Row(children: [
                      Icon(Icons.download_rounded, size: 19),
                      SizedBox(width: 12),
                      Text('Export CSV')
                    ]),
                  ),
                ],
              ),
            ]
          : const [],
      floatingActionButton: Padding(
        padding: const EdgeInsets.only(bottom: 8),
        child: FloatingActionButton.extended(
          heroTag: 'scan_add_product_fab',
          backgroundColor: AppColors.primary,
          foregroundColor: Colors.white,
          onPressed: () =>
              _handleFastScanAndAdd(context, productProvider, symbol),
          icon: const Icon(Icons.qr_code_scanner_rounded),
          label: const Text('Scan barcode'),
        ),
      ),
      body: Column(
        children: [
          _buildProductTabs(context),
          Expanded(
            child: TabBarView(
              controller: _tabController,
              children: [
                RefreshIndicator(
                  onRefresh: () async {
                    final productProvider =
                        Provider.of<ProductProvider>(context, listen: false);
                    final categoryProvider =
                        Provider.of<CategoryProvider>(context, listen: false);
                    await productProvider.loadProducts();
                    await categoryProvider.loadCategories();
                  },
                  child: SingleChildScrollView(
                    controller: _scrollController,
                    physics: const AlwaysScrollableScrollPhysics(),
                    padding: const EdgeInsets.fromLTRB(2, 8, 2, 104),
                    child: Align(
                      alignment: Alignment.topCenter,
                      child: ConstrainedBox(
                        constraints: const BoxConstraints(maxWidth: 1180),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            AnimatedCrossFade(
                              alignment: Alignment.topCenter,
                              firstChild: Column(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  _buildStats(productProvider, symbol),
                                  const SizedBox(height: 6),
                                  _buildFilterBar(context, productProvider,
                                      categoryProvider),
                                  const SizedBox(height: 6),
                                ],
                              ),
                              secondChild: Container(
                                width: double.infinity,
                                margin: const EdgeInsets.only(bottom: 6),
                                padding: const EdgeInsets.symmetric(
                                    horizontal: 14, vertical: 8),
                                decoration: BoxDecoration(
                                  color:
                                      AppColors.primary.withValues(alpha: 0.08),
                                  borderRadius: BorderRadius.circular(10),
                                  border: Border.all(
                                      color: AppColors.primary
                                          .withValues(alpha: 0.2)),
                                ),
                                child: Row(
                                  mainAxisAlignment:
                                      MainAxisAlignment.spaceBetween,
                                  children: [
                                    Expanded(
                                      child: InkWell(
                                        onTap: () => setState(
                                            () => _isFilterBarVisible = true),
                                        child: const Row(
                                          mainAxisSize: MainAxisSize.min,
                                          children: [
                                            Icon(Icons.filter_list,
                                                size: 16,
                                                color: AppColors.primary),
                                            SizedBox(width: 6),
                                            Expanded(
                                              child: Text(
                                                'Filters Collapsed (Tap to Show)',
                                                style: TextStyle(
                                                    fontSize: 12,
                                                    fontWeight: FontWeight.bold,
                                                    color: AppColors.primary),
                                                maxLines: 1,
                                                overflow: TextOverflow.ellipsis,
                                              ),
                                            ),
                                            SizedBox(width: 4),
                                            Icon(Icons.keyboard_arrow_down,
                                                size: 16,
                                                color: AppColors.primary),
                                          ],
                                        ),
                                      ),
                                    ),
                                    const SizedBox(width: 8),
                                    Text(
                                      '${productProvider.products.length} Items',
                                      style: const TextStyle(
                                          fontSize: 11,
                                          fontWeight: FontWeight.bold,
                                          color: Colors.grey),
                                    ),
                                  ],
                                ),
                              ),
                              crossFadeState: _isFilterBarVisible
                                  ? CrossFadeState.showFirst
                                  : CrossFadeState.showSecond,
                              duration: const Duration(milliseconds: 250),
                            ),
                            if (productProvider
                                .selectedProductIds.isNotEmpty) ...[
                              _buildBulkBar(context, productProvider),
                              const SizedBox(height: 12),
                            ],
                            Padding(
                              padding: const EdgeInsets.fromLTRB(2, 8, 2, 10),
                              child: Row(
                                children: [
                                  const Expanded(
                                    child: Text('Product catalog',
                                        style: TextStyle(
                                            fontSize: 16,
                                            fontWeight: FontWeight.w800)),
                                  ),
                                  Text(
                                    '${productProvider.products.length} found',
                                    style: TextStyle(
                                        fontSize: 12,
                                        color: _muted(context),
                                        fontWeight: FontWeight.w600),
                                  ),
                                ],
                              ),
                            ),
                            _buildList(context, productProvider, symbol),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
                _buildScanAddTab(context, productProvider, symbol),
              ],
            ),
          ),
        ],
      ),
    );
  }

  // ───────────────────────────── stats strip ─────────────────────────────

  Widget _buildStats(ProductProvider provider, String symbol) {
    final isAdmin = Provider.of<AuthProvider>(context, listen: false).isAdmin;
    final products = provider.products;
    final costValue = products.fold<double>(
        0, (sum, p) => sum + p.purchasePrice * p.currentStock);
    final retailValue = products.fold<double>(
        0, (sum, p) => sum + p.sellingPrice * p.currentStock);
    final out = products.where((p) => p.isOutOfStock).length;
    final low = products.where((p) => p.isLowStock && !p.isOutOfStock).length;
    final items = <(IconData, String, String, Color, String?)>[
      (
        Icons.inventory_2_rounded,
        '${products.length}',
        'Products in view',
        AppColors.primary,
        'all'
      ),
      if (isAdmin)
        (
          Icons.account_balance_rounded,
          Formatters.currency(costValue, symbol: symbol),
          'Cost value · retail ${Formatters.currency(retailValue, symbol: symbol)}',
          AppColors.success,
          null,
        ),
      (
        Icons.warning_amber_rounded,
        '$low',
        'Low stock · tap to filter',
        AppColors.warning,
        'low'
      ),
      (
        Icons.remove_shopping_cart_rounded,
        '$out',
        'Out of stock · tap to filter',
        AppColors.danger,
        'out'
      ),
    ];

    return LayoutBuilder(
      builder: (context, constraints) {
        final columns = constraints.maxWidth >= 800 ? items.length : 2;
        const spacing = 10.0;
        final cardWidth =
            (constraints.maxWidth - spacing * (columns - 1)) / columns;

        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: Row(
                children: [
                  const Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text('Inventory overview',
                            style: TextStyle(
                                fontSize: 17, fontWeight: FontWeight.w800)),
                        SizedBox(height: 2),
                        Text('Stock at a glance',
                            style: TextStyle(
                                fontSize: 12, color: AppColors.textMuted)),
                      ],
                    ),
                  ),
                  Text('${products.length} items',
                      style: TextStyle(fontSize: 12, color: _muted(context))),
                ],
              ),
            ),
            Wrap(
              spacing: spacing,
              runSpacing: spacing,
              children: [
                for (final item in items)
                  SizedBox(
                    width: cardWidth,
                    child: Material(
                      color: Colors.transparent,
                      borderRadius: BorderRadius.circular(16),
                      child: InkWell(
                        borderRadius: BorderRadius.circular(16),
                        onTap: item.$5 == null
                            ? null
                            : () {
                                final filter = item.$5!;
                                if (filter == 'all') {
                                  provider.setStockFilter('all');
                                } else {
                                  provider.setStockFilter(
                                      provider.stockFilter == filter
                                          ? 'all'
                                          : filter);
                                }
                              },
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 12, vertical: 13),
                          decoration: _cardDeco(context),
                          child: Row(
                            children: [
                              Container(
                                width: 38,
                                height: 38,
                                decoration: BoxDecoration(
                                  color: item.$4.withValues(alpha: 0.12),
                                  borderRadius: BorderRadius.circular(12),
                                ),
                                child: Icon(item.$1, size: 19, color: item.$4),
                              ),
                              const SizedBox(width: 10),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      item.$3,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: TextStyle(
                                          fontSize: 10.5,
                                          color: _muted(context)),
                                    ),
                                    const SizedBox(height: 3),
                                    Text(
                                      item.$2,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: TextStyle(
                                          fontSize: 16,
                                          fontWeight: FontWeight.w800,
                                          color: item.$4),
                                    ),
                                  ],
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          ],
        );
      },
    );
  }

  // ───────────────────────────── filters ─────────────────────────────

  InputDecoration _filterDeco(BuildContext c, String label) => InputDecoration(
        labelText: label,
        isDense: true,
        filled: true,
        fillColor: Theme.of(c).colorScheme.surface,
        contentPadding:
            const EdgeInsets.symmetric(horizontal: 12, vertical: 11),
        border: OutlineInputBorder(
            borderRadius: BorderRadius.circular(13),
            borderSide:
                BorderSide(color: Theme.of(c).colorScheme.outlineVariant)),
        enabledBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(13),
            borderSide:
                BorderSide(color: Theme.of(c).colorScheme.outlineVariant)),
        focusedBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(13),
            borderSide: const BorderSide(color: AppColors.primary, width: 1.5)),
      );

  Widget _filterDropdown<T>({
    required BuildContext context,
    required String label,
    required T value,
    required List<DropdownMenuItem<T>> items,
    required ValueChanged<T?> onChanged,
    required double width,
  }) {
    return SizedBox(
      width: width,
      child: DropdownButtonFormField<T>(
        key: ValueKey('$label-$value'),
        initialValue: value,
        isExpanded: true,
        style: TextStyle(
          fontSize: 13,
          color: Theme.of(context).colorScheme.onSurface,
          fontWeight: FontWeight.w600,
        ),
        dropdownColor: Theme.of(context).colorScheme.surface,
        decoration: _filterDeco(context, label),
        items: items,
        onChanged: onChanged,
      ),
    );
  }

  Widget _buildFilterBar(BuildContext context, ProductProvider productProvider,
      CategoryProvider categoryProvider) {
    final parentCategories =
        categoryProvider.categories.where((c) => !c.isSubcategory).toList();
    final subcategories = productProvider.selectedCategoryId != null
        ? categoryProvider.categories
            .where((c) =>
                c.isSubcategory &&
                c.parentId == productProvider.selectedCategoryId)
            .toList()
        : const <CategoryModel>[];

    final filtersActive = _searchController.text.isNotEmpty ||
        productProvider.selectedCategoryId != null ||
        productProvider.selectedSubcategoryId != null ||
        productProvider.selectedBrand != 'All Brands' ||
        productProvider.stockFilter != 'all' ||
        productProvider.statusFilter != 'all' ||
        productProvider.sortBy != 'name';
    final activeFilterCount = [
      productProvider.selectedCategoryId != null,
      productProvider.selectedSubcategoryId != null,
      productProvider.selectedBrand != 'All Brands',
      productProvider.stockFilter != 'all',
      productProvider.statusFilter != 'all',
      productProvider.sortBy != 'name',
    ].where((active) => active).length;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SizedBox(
          width: double.infinity,
          child: TextField(
            controller: _searchController,
            decoration: InputDecoration(
              hintText: 'Search SKU, Name, Barcode...',
              isDense: true,
              filled: true,
              fillColor: Theme.of(context).colorScheme.surface,
              prefixIcon: const Icon(Icons.search_rounded,
                  size: 20, color: AppColors.primary),
              contentPadding:
                  const EdgeInsets.symmetric(horizontal: 16, vertical: 15),
              border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(16),
                  borderSide: BorderSide(
                      color: Theme.of(context).colorScheme.outlineVariant)),
              enabledBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(16),
                  borderSide: BorderSide(
                      color: Theme.of(context).colorScheme.outlineVariant)),
              focusedBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(16),
                  borderSide:
                      const BorderSide(color: AppColors.primary, width: 1.6)),
              suffixIcon: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (_searchController.text.isNotEmpty)
                    IconButton(
                      icon: const Icon(Icons.clear),
                      onPressed: () {
                        _searchController.clear();
                        productProvider.setSearchQuery('');
                      },
                    ),
                  IconButton.filled(
                    style: IconButton.styleFrom(
                        backgroundColor: AppColors.primary,
                        foregroundColor: Colors.white,
                        visualDensity: VisualDensity.compact),
                    icon: const Icon(Icons.qr_code_scanner_rounded, size: 18),
                    tooltip: 'Scan Barcode to Open Product',
                    onPressed: () async {
                      final scanned = await Navigator.push<String>(
                        context,
                        MaterialPageRoute(
                            builder: (_) => const BarcodeScannerScreen(
                                mode: 'add_product')),
                      );
                      if (!context.mounted ||
                          scanned == null ||
                          scanned.trim().isEmpty) {
                        return;
                      }
                      final code = scanned.trim();
                      _searchController.text = code;
                      productProvider.setSearchQuery(code);

                      final symbol =
                          Provider.of<SettingsProvider>(context, listen: false)
                              .currencySymbol;
                      final matchedProduct =
                          await productProvider.getProductByBarcode(code);
                      if (!context.mounted) return;
                      if (matchedProduct != null) {
                        _showProductDetails(context, matchedProduct, symbol);
                      }
                    },
                  ),
                ],
              ),
            ),
            onChanged: (val) => productProvider.setSearchQuery(val),
          ),
        ),
        const SizedBox(height: 8),
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: Row(
            children: [
              for (final (int? id, String name) in [
                (null, 'All'),
                ...parentCategories.map((c) => (c.id, c.name)),
              ])
                Padding(
                  padding: const EdgeInsets.only(right: 6),
                  child: ChoiceChip(
                    label: Text(name),
                    selected: productProvider.selectedCategoryId == id,
                    showCheckmark: false,
                    shape: const StadiumBorder(),
                    selectedColor: AppColors.primary,
                    labelStyle: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w700,
                      color: productProvider.selectedCategoryId == id
                          ? Colors.white
                          : null,
                    ),
                    onSelected: (_) => productProvider.setCategoryFilter(id),
                  ),
                ),
            ],
          ),
        ),
        const SizedBox(height: 8),
        ExpansionTile(
          initiallyExpanded: filtersActive,
          tilePadding: EdgeInsets.zero,
          childrenPadding: const EdgeInsets.only(bottom: 8),
          leading: const Icon(Icons.tune_rounded, color: AppColors.primary),
          title: Text(
            activeFilterCount == 0
                ? 'More filters'
                : 'Filters ($activeFilterCount applied)',
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(fontWeight: FontWeight.w700),
          ),
          children: [
            SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(
                children: [
                  if (subcategories.isNotEmpty) ...[
                    _filterDropdown<int?>(
                      context: context,
                      label: 'Subcategory',
                      value: productProvider.selectedSubcategoryId,
                      width: 185,
                      items: [
                        const DropdownMenuItem<int?>(
                            value: null,
                            child: Text('All Subcategories',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis)),
                        ...subcategories.map((c) => DropdownMenuItem<int?>(
                              value: c.id,
                              child:
                                  Text(c.name, maxLines: 1, overflow: TextOverflow.ellipsis),
                            )),
                      ],
                      onChanged: (val) =>
                          productProvider.setSubcategoryFilter(val),
                    ),
                    const SizedBox(width: 8),
                  ],
                  _filterDropdown<String>(
                    context: context,
                    label: 'Brand',
                    value: productProvider.brandsList
                            .contains(productProvider.selectedBrand)
                        ? productProvider.selectedBrand
                        : 'All Brands',
                    width: 170,
                    items: [
                      const DropdownMenuItem(
                          value: 'All Brands',
                          child: Text('All Brands',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis)),
                      ...productProvider.brandsList.map((b) => DropdownMenuItem(
                          value: b,
                          child: Text(b, maxLines: 1, overflow: TextOverflow.ellipsis))),
                    ],
                    onChanged: (val) {
                      if (val != null) productProvider.setBrandFilter(val);
                    },
                  ),
                  const SizedBox(width: 8),
                  _filterDropdown<String>(
                    context: context,
                    label: 'Stock Level',
                    value: productProvider.stockFilter,
                    width: 160,
                    items: const [
                      DropdownMenuItem(
                          value: 'all',
                          child:
                              Text('All Stock', maxLines: 1, overflow: TextOverflow.ellipsis)),
                      DropdownMenuItem(
                          value: 'in_stock',
                          child:
                              Text('In Stock', maxLines: 1, overflow: TextOverflow.ellipsis)),
                      DropdownMenuItem(
                          value: 'low',
                          child:
                              Text('Low Stock', maxLines: 1, overflow: TextOverflow.ellipsis)),
                      DropdownMenuItem(
                          value: 'out',
                          child: Text('Out of Stock',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis)),
                    ],
                    onChanged: (val) {
                      if (val != null) productProvider.setStockFilter(val);
                    },
                  ),
                  const SizedBox(width: 8),
                  _filterDropdown<String>(
                    context: context,
                    label: 'Status',
                    value: productProvider.statusFilter,
                    width: 150,
                    items: const [
                      DropdownMenuItem(
                          value: 'all',
                          child: Text('All Status',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis)),
                      DropdownMenuItem(
                          value: 'active',
                          child: Text('Active', maxLines: 1, overflow: TextOverflow.ellipsis)),
                      DropdownMenuItem(
                          value: 'inactive',
                          child:
                              Text('Inactive', maxLines: 1, overflow: TextOverflow.ellipsis)),
                    ],
                    onChanged: (val) {
                      if (val != null) productProvider.setStatusFilter(val);
                    },
                  ),
                  const SizedBox(width: 8),
                  _filterDropdown<String>(
                    context: context,
                    label: 'Sort By',
                    value: productProvider.sortBy,
                    width: 210,
                    items: const [
                      DropdownMenuItem(
                          value: 'name',
                          child: Text('Name (A - Z)',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis)),
                      DropdownMenuItem(
                          value: 'stock_low',
                          child: Text('Stock: Low → High',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis)),
                      DropdownMenuItem(
                          value: 'stock_high',
                          child: Text('Stock: High → Low',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis)),
                      DropdownMenuItem(
                          value: 'price_low',
                          child: Text('Price: Low → High',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis)),
                      DropdownMenuItem(
                          value: 'price_high',
                          child: Text('Price: High → Low',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis)),
                      DropdownMenuItem(
                          value: 'newest',
                          child: Text('Newest First',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis)),
                    ],
                    onChanged: (val) {
                      if (val != null) productProvider.setSortBy(val);
                    },
                  ),
                  if (filtersActive) ...[
                    const SizedBox(width: 8),
                    TextButton.icon(
                      icon: const Icon(Icons.filter_alt_off_outlined, size: 18),
                      label: const Text('Reset'),
                      onPressed: () => _resetFilters(productProvider),
                    ),
                  ],
                ],
              ),
            ),
          ],
        ),
      ],
    );
  }

  void _resetFilters(ProductProvider productProvider) {
    _searchController.clear();
    productProvider.setSearchQuery('');
    productProvider.setCategoryFilter(null);
    productProvider.setBrandFilter('All Brands');
    productProvider.setStockFilter('all');
    productProvider.setStatusFilter('all');
    productProvider.setSortBy('name');
  }

  // ───────────────────────────── bulk bar ─────────────────────────────

  Widget _buildBulkBar(BuildContext context, ProductProvider productProvider) {
    final allSelected = productProvider.selectedProductIds.length ==
            productProvider.products.length &&
        productProvider.products.isNotEmpty;

    return Container(
      width: double.infinity,
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      decoration: BoxDecoration(
        color: AppColors.primary.withValues(alpha: 0.1),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: AppColors.primary.withValues(alpha: 0.3)),
      ),
      child: Wrap(
        spacing: 8,
        runSpacing: 8,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          Text(
            '${productProvider.selectedProductIds.length} Selected',
            style: const TextStyle(
                fontWeight: FontWeight.bold, color: AppColors.primary),
          ),
          OutlinedButton.icon(
            icon:
                Icon(allSelected ? Icons.deselect : Icons.select_all, size: 16),
            label: Text(allSelected ? 'Deselect All' : 'Select All'),
            onPressed: () => productProvider.toggleSelectAllProducts(),
          ),
          OutlinedButton.icon(
            icon: const Icon(Icons.category, size: 16),
            label: const Text('Assign Category'),
            onPressed: () => _showBulkCategoryDialog(context, productProvider),
          ),
          OutlinedButton.icon(
            icon: const Icon(Icons.percent, size: 16),
            label: const Text('Update GST %'),
            onPressed: () => _showBulkGstDialog(context, productProvider),
          ),
          OutlinedButton.icon(
            icon: const Icon(Icons.toggle_on, size: 16),
            label: const Text('Set Active'),
            onPressed: () => productProvider.bulkUpdateStatus('active'),
          ),
          OutlinedButton.icon(
            icon: const Icon(Icons.toggle_off, size: 16),
            label: const Text('Set Inactive'),
            onPressed: () => productProvider.bulkUpdateStatus('inactive'),
          ),
          ElevatedButton.icon(
            style: ElevatedButton.styleFrom(
                backgroundColor: AppColors.danger,
                foregroundColor: Colors.white),
            icon: const Icon(Icons.delete, size: 16),
            label: const Text('Bulk Delete'),
            onPressed: () => _confirmBulkDelete(context, productProvider),
          ),
          IconButton(
            icon: const Icon(Icons.close),
            tooltip: 'Clear selection',
            onPressed: () => productProvider.clearSelection(),
          ),
        ],
      ),
    );
  }

  // ───────────────────────────── list / grid / table ─────────────────────────────

  Widget _buildList(
      BuildContext context, ProductProvider productProvider, String symbol) {
    if (productProvider.isLoading) {
      return const Center(child: CircularProgressIndicator());
    }
    if (productProvider.products.isEmpty) {
      final hasFilters = productProvider.searchQuery.isNotEmpty ||
          productProvider.selectedCategoryId != null ||
          productProvider.selectedSubcategoryId != null ||
          productProvider.selectedBrand != 'All Brands' ||
          productProvider.stockFilter != 'all' ||
          productProvider.statusFilter != 'all' ||
          productProvider.sortBy != 'name';

      return Container(
        width: double.infinity,
        margin: const EdgeInsets.only(top: 4),
        padding: const EdgeInsets.symmetric(horizontal: 22, vertical: 26),
        decoration: _cardDeco(context),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 68,
              height: 68,
              decoration: BoxDecoration(
                color: AppColors.primary.withValues(alpha: 0.11),
                borderRadius: BorderRadius.circular(22),
              ),
              child: const Icon(Icons.inventory_2_outlined,
                  size: 34, color: AppColors.primary),
            ),
            const SizedBox(height: 14),
            Text(
              hasFilters ? 'No matching products' : 'Your catalog is empty',
              style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w800),
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 6),
            Text(
              hasFilters
                  ? 'Try adjusting your search or filters.'
                  : 'Add your first product or import your catalog to get started.',
              style: TextStyle(fontSize: 13, color: _muted(context)),
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 18),
            Wrap(
              spacing: 10,
              runSpacing: 10,
              alignment: WrapAlignment.center,
              children: [
                FilledButton.icon(
                  onPressed: hasFilters
                      ? () => _resetFilters(productProvider)
                      : () => _showProductForm(context),
                  icon: Icon(hasFilters
                      ? Icons.filter_alt_off_rounded
                      : Icons.add_rounded),
                  label:
                      Text(hasFilters ? 'Clear filters' : 'Add first product'),
                ),
                if (!hasFilters)
                  OutlinedButton.icon(
                    onPressed: () =>
                        _showCsvImportDialog(context, productProvider),
                    icon: const Icon(Icons.upload_file_rounded),
                    label: const Text('Import CSV'),
                  ),
              ],
            ),
          ],
        ),
      );
    }

    if (_isGridView) {
      return _buildGrid(context, productProvider, symbol);
    }

    return _buildCardList(context, productProvider, symbol);
  }

  PopupMenuButton<String> _buildPopupMenu(
      ProductModel p, ProductProvider productProvider, String symbol) {
    return PopupMenuButton<String>(
      tooltip: 'Actions',
      onSelected: (v) => _handleAction(v, p, productProvider, symbol),
      itemBuilder: (_) => const [
        PopupMenuItem(
          value: 'details',
          child: ListTile(
            dense: true,
            contentPadding: EdgeInsets.zero,
            leading: Icon(Icons.info_outline, color: AppColors.info),
            title: Text('Details & Batches'),
          ),
        ),
        PopupMenuItem(
          value: 'adjust_stock',
          child: ListTile(
            dense: true,
            contentPadding: EdgeInsets.zero,
            leading: Icon(Icons.tune_rounded, color: Colors.orange),
            title: Text('Quick Stock Adjust'),
          ),
        ),
        PopupMenuItem(
          value: 'restock',
          child: ListTile(
            dense: true,
            contentPadding: EdgeInsets.zero,
            leading:
                Icon(Icons.add_shopping_cart_rounded, color: AppColors.success),
            title: Text('Restock (Purchase)'),
          ),
        ),
        PopupMenuItem(
          value: 'labels',
          child: ListTile(
            dense: true,
            contentPadding: EdgeInsets.zero,
            leading: Icon(Icons.print, color: Colors.purple),
            title: Text('Print Labels'),
          ),
        ),
        PopupMenuItem(
          value: 'barcode',
          child: ListTile(
            dense: true,
            contentPadding: EdgeInsets.zero,
            leading: Icon(Icons.qr_code_2, color: Colors.teal),
            title: Text('Generate Barcode'),
          ),
        ),
        PopupMenuItem(
          value: 'duplicate',
          child: ListTile(
            dense: true,
            contentPadding: EdgeInsets.zero,
            leading: Icon(Icons.copy, color: Colors.amber),
            title: Text('Duplicate'),
          ),
        ),
        PopupMenuItem(
          value: 'edit',
          child: ListTile(
            dense: true,
            contentPadding: EdgeInsets.zero,
            leading: Icon(Icons.edit, color: AppColors.primary),
            title: Text('Edit'),
          ),
        ),
        PopupMenuItem(
          value: 'delete',
          child: ListTile(
            dense: true,
            contentPadding: EdgeInsets.zero,
            leading: Icon(Icons.delete, color: AppColors.danger),
            title: Text('Delete'),
          ),
        ),
      ],
    );
  }

  int? _findLatestProductId(List<ProductModel> products) {
    if (products.isEmpty) return null;
    final valid = products.where((p) => p.id != null).toList();
    if (valid.isEmpty) return null;
    valid.sort((a, b) => b.id!.compareTo(a.id!));
    return valid.first.id;
  }

  Widget _buildGrid(
      BuildContext context, ProductProvider productProvider, String symbol) {
    final products = productProvider.products;
    final latestId = _findLatestProductId(products);
    final isAdmin = Provider.of<AuthProvider>(context, listen: false).isAdmin;
    final still = MediaQuery.disableAnimationsOf(context);
    Widget entrance(int i, Widget child) {
      if (still || i > 11) return child;
      return TweenAnimationBuilder<double>(
        tween: Tween(begin: 0, end: 1),
        duration: Duration(milliseconds: 380 + i * 45),
        curve: Curves.easeOutCubic,
        child: child,
        builder: (_, v, c) => Opacity(
          opacity: v,
          child: Transform.translate(offset: Offset(0, 24 * (1 - v)), child: c),
        ),
      );
    }

    return GridView.builder(
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      padding: const EdgeInsets.fromLTRB(2, 4, 2, 90),
      gridDelegate: const SliverGridDelegateWithMaxCrossAxisExtent(
        maxCrossAxisExtent: 235,
        childAspectRatio: 0.66,
        crossAxisSpacing: 12,
        mainAxisSpacing: 16,
      ),
      itemCount: products.length,
      itemBuilder: (context, i) {
        final p = products[i];
        final isNew = p.id != null && p.id == latestId;
        final selected = productProvider.selectedProductIds.contains(p.id);
        final stock = _stockInfo(p);
        final margin = _marginPercent(p);

        void toggle() {
          if (p.id != null) productProvider.toggleProductSelection(p.id!);
        }

        return entrance(
          i,
          GestureDetector(
            onTap: () => _showProductDetails(context, p, symbol),
            onLongPress: toggle,
            child: AnimatedScale(
              scale: selected ? 0.98 : 1,
              duration: const Duration(milliseconds: 180),
              child: Container(
                padding: const EdgeInsets.all(10),
                decoration: _cardDeco(context),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(
                      child: LayoutBuilder(
                        builder: (_, box) => Stack(
                          children: [
                            AnimatedContainer(
                              duration: const Duration(milliseconds: 180),
                              padding: EdgeInsets.all(selected ? 3 : 0),
                              decoration: BoxDecoration(
                                borderRadius: BorderRadius.circular(20),
                                border: Border.all(
                                    color: selected
                                        ? AppColors.primary
                                        : Colors.transparent,
                                    width: 2.5),
                              ),
                              child: _productAvatar(p.imagePath,
                                  (box.maxWidth - (selected ? 11 : 0)) / 2,
                                  borderRadius: 16),
                            ),
                            Positioned(
                              left: 8,
                              bottom: 8,
                              child: Container(
                                padding: const EdgeInsets.symmetric(
                                    horizontal: 9, vertical: 4),
                                decoration: BoxDecoration(
                                    color: stock.fg,
                                    borderRadius: BorderRadius.circular(20)),
                                child: Text(
                                  '${Formatters.number(p.currentStock)} ${p.unit}',
                                  style: const TextStyle(
                                      color: Colors.white,
                                      fontSize: 10.5,
                                      fontWeight: FontWeight.w800),
                                ),
                              ),
                            ),
                            Positioned(
                              right: 6,
                              top: 6,
                              child: InkWell(
                                onTap: toggle,
                                child: CircleAvatar(
                                  radius: 12,
                                  backgroundColor: selected
                                      ? AppColors.primary
                                      : Colors.black38,
                                  child: Icon(
                                      selected
                                          ? Icons.check_rounded
                                          : Icons.add_rounded,
                                      size: 15,
                                      color: Colors.white),
                                ),
                              ),
                            ),
                            if (isNew)
                              Positioned(
                                left: 8,
                                top: 8,
                                child: Container(
                                  padding: const EdgeInsets.symmetric(
                                      horizontal: 8, vertical: 3.5),
                                  decoration: BoxDecoration(
                                    gradient: const LinearGradient(colors: [
                                      Color(0xFFFF3B30),
                                      Color(0xFFFF9500)
                                    ]),
                                    borderRadius: BorderRadius.circular(12),
                                    boxShadow: [
                                      BoxShadow(
                                        color: const Color(0xFFFF3B30)
                                            .withValues(alpha: 0.45),
                                        blurRadius: 8,
                                        offset: const Offset(0, 2),
                                      ),
                                    ],
                                  ),
                                  child: const Text(
                                    'NEW 🔥',
                                    style: TextStyle(
                                        color: Colors.white,
                                        fontSize: 10,
                                        fontWeight: FontWeight.w900,
                                        letterSpacing: 0.5),
                                  ),
                                ),
                              )
                            else if (isAdmin && margin >= 30)
                              Positioned(
                                left: 8,
                                top: 8,
                                child: Container(
                                  padding: const EdgeInsets.symmetric(
                                      horizontal: 7, vertical: 3),
                                  decoration: BoxDecoration(
                                      color: Colors.black54,
                                      borderRadius: BorderRadius.circular(20)),
                                  child: Text(
                                      '${margin.toStringAsFixed(0)}% margin',
                                      style: const TextStyle(
                                          color: Colors.white,
                                          fontSize: 9.5,
                                          fontWeight: FontWeight.w700)),
                                ),
                              ),
                          ],
                        ),
                      ),
                    ),
                    const SizedBox(height: 8),
                    Row(
                      children: [
                        Expanded(
                          child: Text(p.name,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                  fontSize: 14, fontWeight: FontWeight.w800)),
                        ),
                        SizedBox(
                            width: 26,
                            height: 24,
                            child: _buildPopupMenu(p, productProvider, symbol)),
                      ],
                    ),
                    Text(
                      p.categoryName ?? p.sku,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(fontSize: 10.5, color: _muted(context)),
                    ),
                    Text(
                      Formatters.currency(p.sellingPrice, symbol: symbol),
                      style: const TextStyle(
                          fontSize: 17,
                          fontWeight: FontWeight.w900,
                          color: AppColors.primary,
                          letterSpacing: -0.3),
                    ),
                  ],
                ),
              ),
            ),
          ),
        );
      },
    );
  }

  Widget _buildCardList(
      BuildContext context, ProductProvider productProvider, String symbol) {
    final products = productProvider.products;
    final latestId = _findLatestProductId(products);
    final isAdmin = Provider.of<AuthProvider>(context, listen: false).isAdmin;
    final still = MediaQuery.disableAnimationsOf(context);
    Widget entrance(int i, Widget child) {
      if (still || i > 11) return child;
      return TweenAnimationBuilder<double>(
        tween: Tween(begin: 0, end: 1),
        duration: Duration(milliseconds: 380 + i * 45),
        curve: Curves.easeOutCubic,
        child: child,
        builder: (_, v, c) => Opacity(
          opacity: v,
          child: Transform.translate(offset: Offset(0, 24 * (1 - v)), child: c),
        ),
      );
    }

    return ListView.separated(
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      padding: const EdgeInsets.only(bottom: 90),
      itemCount: products.length,
      separatorBuilder: (_, __) =>
          Divider(height: 1, color: Colors.grey.withValues(alpha: 0.16)),
      itemBuilder: (context, i) {
        final p = products[i];
        final isNew = p.id != null && p.id == latestId;
        final selected = productProvider.selectedProductIds.contains(p.id);
        final stock = _stockInfo(p);
        final margin = _marginPercent(p);

        void toggle() {
          if (p.id != null) productProvider.toggleProductSelection(p.id!);
        }

        return entrance(
          i,
          Material(
            color: selected
                ? AppColors.primary.withValues(alpha: 0.09)
                : Colors.transparent,
            child: InkWell(
              onTap: () => _showProductDetails(context, p, symbol),
              onLongPress: toggle,
              child: Padding(
                padding:
                    const EdgeInsets.symmetric(vertical: 10, horizontal: 2),
                child: Row(
                  children: [
                    GestureDetector(
                      onTap: toggle,
                      child: Stack(
                        alignment: Alignment.center,
                        children: [
                          _productAvatar(p.imagePath, 28, borderRadius: 12),
                          if (selected)
                            Container(
                              width: 56,
                              height: 56,
                              decoration: BoxDecoration(
                                  color:
                                      AppColors.primary.withValues(alpha: 0.75),
                                  borderRadius: BorderRadius.circular(12)),
                              child: const Icon(Icons.check_rounded,
                                  color: Colors.white),
                            ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Expanded(
                                child: Text(p.name,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: const TextStyle(
                                        fontSize: 14,
                                        fontWeight: FontWeight.w800)),
                              ),
                              if (isNew) ...[
                                const SizedBox(width: 6),
                                Container(
                                  padding: const EdgeInsets.symmetric(
                                      horizontal: 7, vertical: 2),
                                  decoration: BoxDecoration(
                                    gradient: const LinearGradient(colors: [
                                      Color(0xFFFF3B30),
                                      Color(0xFFFF9500)
                                    ]),
                                    borderRadius: BorderRadius.circular(12),
                                  ),
                                  child: const Text('NEW 🔥',
                                      style: TextStyle(
                                          color: Colors.white,
                                          fontSize: 9.5,
                                          fontWeight: FontWeight.w900)),
                                ),
                              ],
                            ],
                          ),
                          const SizedBox(height: 1),
                          Text(
                            [
                              p.sku,
                              if (p.brand != null) p.brand!,
                              p.categoryName ?? 'General'
                            ].join('  '),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                                fontSize: 10.5, color: _muted(context)),
                          ),
                          const SizedBox(height: 4),
                          Wrap(
                            spacing: 6,
                            children: [
                              Container(
                                padding: const EdgeInsets.symmetric(
                                    horizontal: 8, vertical: 2),
                                decoration: BoxDecoration(
                                    color: stock.bg,
                                    borderRadius: BorderRadius.circular(20)),
                                child: Text(
                                  '${stock.label} ${Formatters.number(p.currentStock)} ${p.unit}',
                                  style: TextStyle(
                                      fontSize: 10.5,
                                      fontWeight: FontWeight.w800,
                                      color: stock.fg),
                                ),
                              ),
                              if (isAdmin)
                                Text('${margin.toStringAsFixed(0)}% margin',
                                    style: TextStyle(
                                        fontSize: 10.5,
                                        fontWeight: FontWeight.w700,
                                        color: margin >= 0
                                            ? AppColors.success
                                            : AppColors.danger)),
                              if (p.status != 'active')
                                const Text('Inactive',
                                    style: TextStyle(
                                        fontSize: 10.5,
                                        fontWeight: FontWeight.w800,
                                        color: AppColors.danger)),
                            ],
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 6),
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.end,
                      children: [
                        Text(
                            Formatters.currency(p.sellingPrice, symbol: symbol),
                            style: const TextStyle(
                                fontSize: 16,
                                fontWeight: FontWeight.w900,
                                color: AppColors.primary)),
                        if (isAdmin)
                          Text(
                              'Cost ${Formatters.currency(p.purchasePrice, symbol: symbol)}',
                              style: TextStyle(
                                  fontSize: 10, color: _muted(context))),
                      ],
                    ),
                    _buildPopupMenu(p, productProvider, symbol),
                  ],
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}

// ═════════════════════════════════════════════════════════════════════════════
//  QUICK STOCK ADJUSTMENT DIALOG
// ═════════════════════════════════════════════════════════════════════════════

class _QuickStockAdjustDialog extends StatefulWidget {
  final ProductModel product;

  const _QuickStockAdjustDialog({required this.product});

  @override
  State<_QuickStockAdjustDialog> createState() =>
      _QuickStockAdjustDialogState();
}

class _QuickStockAdjustDialogState extends State<_QuickStockAdjustDialog> {
  final _formKey = GlobalKey<FormState>();
  final _qtyController = TextEditingController();
  final _notesController = TextEditingController();

  String _mode = 'Stock In'; // 'Stock In', 'Stock Out', 'Set Exact'
  String _reason = 'Manual Receiving';
  bool _isSaving = false;

  @override
  void dispose() {
    _qtyController.dispose();
    _notesController.dispose();
    super.dispose();
  }

  List<String> get _reasons => switch (_mode) {
        'Stock In' => [
            'Manual Receiving',
            'Customer Return',
            'Opening Correction'
          ],
        'Stock Out' => ['Damaged', 'Expired', 'Internal Use', 'Lost / Theft'],
        _ => ['Physical Stock Audit', 'Count Reconciliation'],
      };

  double? get _projectedStock {
    final val = double.tryParse(_qtyController.text.trim());
    if (val == null || val < 0) return null;
    if (_mode == 'Stock In') return widget.product.currentStock + val;
    if (_mode == 'Stock Out') return widget.product.currentStock - val;
    return val;
  }

  Future<void> _submit() async {
    if (!_formKey.currentState!.validate() || _isSaving) return;
    final val = double.tryParse(_qtyController.text.trim());
    if (val == null) return;

    setState(() => _isSaving = true);
    final invProvider = Provider.of<InventoryProvider>(context, listen: false);
    final prodProvider = Provider.of<ProductProvider>(context, listen: false);
    final userId =
        Provider.of<AuthProvider>(context, listen: false).currentUser?.id ?? 1;
    final notes = _notesController.text.trim().isNotEmpty
        ? _notesController.text.trim()
        : null;

    bool ok = false;
    if (_mode == 'Stock In') {
      ok = await invProvider.addStockIn(
        productId: widget.product.id!,
        quantity: val,
        reason: _reason,
        notes: notes,
        userId: userId,
      );
    } else if (_mode == 'Stock Out') {
      ok = await invProvider.addStockOut(
        productId: widget.product.id!,
        quantity: val,
        reason: _reason,
        notes: notes,
        userId: userId,
      );
    } else {
      ok = await invProvider.addStockAdjustment(
        productId: widget.product.id!,
        adjustedQuantity: val,
        reason: _reason,
        notes: notes,
        userId: userId,
      );
    }

    if (ok) {
      await prodProvider.loadProducts();
    }

    if (!mounted) return;
    setState(() => _isSaving = false);

    if (ok) {
      Navigator.pop(context);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Stock updated for ${widget.product.name}'),
          backgroundColor: AppColors.success,
        ),
      );
    } else {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(invProvider.errorMessage ?? 'Failed to update stock'),
          backgroundColor: AppColors.danger,
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = widget.product;
    final projected = _projectedStock;

    return AlertDialog(
      title: Text('Adjust Stock • ${p.name}',
          maxLines: 1, overflow: TextOverflow.ellipsis),
      content: SizedBox(
        width: 420,
        child: Form(
          key: _formKey,
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: AppColors.primary.withValues(alpha: 0.08),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Text('Current Stock',
                              style: TextStyle(
                                  fontSize: 11.5, color: Colors.grey)),
                          Text(
                            '${Formatters.number(p.currentStock)} ${p.unit}',
                            style: const TextStyle(
                                fontWeight: FontWeight.w800, fontSize: 16),
                          ),
                        ],
                      ),
                      if (projected != null)
                        Column(
                          crossAxisAlignment: CrossAxisAlignment.end,
                          children: [
                            const Text('After Update',
                                style: TextStyle(
                                    fontSize: 11.5, color: Colors.grey)),
                            Text(
                              '${Formatters.number(projected)} ${p.unit}',
                              style: TextStyle(
                                fontWeight: FontWeight.w800,
                                fontSize: 16,
                                color: projected < 0
                                    ? AppColors.danger
                                    : AppColors.success,
                              ),
                            ),
                          ],
                        ),
                    ],
                  ),
                ),
                const SizedBox(height: 14),
                SegmentedButton<String>(
                  segments: const [
                    ButtonSegment(
                        value: 'Stock In',
                        label: Text('Add (+)', style: TextStyle(fontSize: 12))),
                    ButtonSegment(
                        value: 'Stock Out',
                        label:
                            Text('Remove (-)', style: TextStyle(fontSize: 12))),
                    ButtonSegment(
                        value: 'Set Exact',
                        label:
                            Text('Set Exact', style: TextStyle(fontSize: 12))),
                  ],
                  selected: {_mode},
                  onSelectionChanged: (sel) {
                    setState(() {
                      _mode = sel.first;
                      _reason = _reasons.first;
                    });
                  },
                ),
                const SizedBox(height: 14),
                TextFormField(
                  controller: _qtyController,
                  keyboardType:
                      const TextInputType.numberWithOptions(decimal: true),
                  autofocus: true,
                  decoration: InputDecoration(
                    labelText: _mode == 'Set Exact'
                        ? 'New Total Stock (${p.unit}) *'
                        : 'Quantity (${p.unit}) *',
                    border: const OutlineInputBorder(),
                  ),
                  onChanged: (_) => setState(() {}),
                  validator: (v) {
                    final parsed = double.tryParse((v ?? '').trim());
                    if (parsed == null) return 'Enter a valid number';
                    if (_mode == 'Set Exact' && parsed < 0) {
                      return 'Stock cannot be negative';
                    }
                    if (_mode != 'Set Exact' && parsed <= 0) {
                      return 'Must be greater than 0';
                    }
                    if (_mode == 'Stock Out' && parsed > p.currentStock) {
                      return 'Exceeds current stock';
                    }
                    return null;
                  },
                ),
                const SizedBox(height: 12),
                DropdownButtonFormField<String>(
                  key: ValueKey('reason-$_mode-$_reason'),
                  initialValue:
                      _reasons.contains(_reason) ? _reason : _reasons.first,
                  decoration: const InputDecoration(
                      labelText: 'Reason', border: OutlineInputBorder()),
                  items: _reasons
                      .map((r) => DropdownMenuItem(value: r, child: Text(r)))
                      .toList(),
                  onChanged: (val) {
                    if (val != null) setState(() => _reason = val);
                  },
                ),
                const SizedBox(height: 12),
                TextFormField(
                  controller: _notesController,
                  decoration: const InputDecoration(
                      labelText: 'Notes (Optional)',
                      border: OutlineInputBorder()),
                ),
              ],
            ),
          ),
        ),
      ),
      actions: [
        TextButton(
            onPressed: _isSaving ? null : () => Navigator.pop(context),
            child: const Text('Cancel')),
        ElevatedButton(
          onPressed: _isSaving ? null : _submit,
          child: _isSaving
              ? const SizedBox(
                  width: 18,
                  height: 18,
                  child: CircularProgressIndicator(strokeWidth: 2))
              : const Text('Update Stock'),
        ),
      ],
    );
  }
}

// ═════════════════════════════════════════════════════════════════════════════
//  PRODUCT FORM DIALOG
// ═════════════════════════════════════════════════════════════════════════════

enum _LookupPhase { idle, loading, found, notFound, unavailable, invalid }

class _LookupUi {
  final _LookupPhase phase;
  final String message;
  final List<String> filled;
  final List<String> kept;
  final String? categoryNote;

  const _LookupUi({
    this.phase = _LookupPhase.idle,
    this.message = '',
    this.filled = const [],
    this.kept = const [],
    this.categoryNote,
  });
}

class ProductFormDialog extends StatefulWidget {
  final ProductModel? product;
  final bool autoLookupBarcode;

  const ProductFormDialog({
    super.key,
    this.product,
    this.autoLookupBarcode = false,
  });

  @override
  State<ProductFormDialog> createState() => _ProductFormDialogState();
}

class _ProductFormDialogState extends State<ProductFormDialog> {
  final _formKey = GlobalKey<FormState>();
  final FocusNode _nameFocus = FocusNode();

  late TextEditingController _nameController;
  late TextEditingController _skuController;
  late TextEditingController _barcodeController;
  late TextEditingController _hsnSacController;
  late TextEditingController _brandController;
  late TextEditingController _purchasePriceController;
  late TextEditingController _sellingPriceController;
  late TextEditingController _wholesalePriceController;
  late TextEditingController _gstRateController;
  late TextEditingController _stockController;
  late TextEditingController _minStockController;
  late TextEditingController _descController;
  late TextEditingController _customUnitController;

  bool _enableBoxConversion = false;
  late TextEditingController _pcsPerBoxController;
  late TextEditingController _boxPriceController;
  late TextEditingController _boxCountController;

  int? _selectedCategoryId;
  int? _selectedSubcategoryId;
  String _selectedUnit = 'pcs';
  String? _imagePath;
  String _selectedStatus = 'active';
  bool _categoryInitialized = false;
  bool _isLookingUpBarcode = false;
  bool _isSaving = false;

  // ── Barcode lookup state ──
  _LookupUi _lookup = const _LookupUi();
  bool _categoryTouched = false; // user picked the category themselves
  bool _unitTouched = false; // user picked the unit themselves
  final Map<String, String> _autoValues = {}; // what the last lookup wrote

  /// A duplicate arrives as a product without an id; only a real id is an edit.
  bool get _isEdit => widget.product?.id != null;

  final List<String> _unitOptions = [
    'pcs',
    'pkt',
    'box',
    'kg',
    'g',
    'L',
    'ml',
    'm',
    'doz',
    'pair',
    'btl',
    'ctn',
    'custom'
  ];

  @override
  void initState() {
    super.initState();
    final p = widget.product;
    _nameController = TextEditingController(text: p?.name ?? '');
    _skuController = TextEditingController(
      text: p?.sku ??
          'SKU-${DateTime.now().millisecondsSinceEpoch.toString().substring(7)}',
    );
    _barcodeController = TextEditingController(text: p?.barcode ?? '');
    _hsnSacController = TextEditingController(text: p?.hsnSac ?? '');
    _brandController = TextEditingController(text: p?.brand ?? '');
    _purchasePriceController = TextEditingController(
      text: (p != null && p.purchasePrice > 0)
          ? (p.purchasePrice % 1 == 0
              ? p.purchasePrice.toInt().toString()
              : p.purchasePrice.toString())
          : '',
    );
    _sellingPriceController = TextEditingController(
      text: (p != null && p.sellingPrice > 0)
          ? (p.sellingPrice % 1 == 0
              ? p.sellingPrice.toInt().toString()
              : p.sellingPrice.toString())
          : '',
    );
    _wholesalePriceController = TextEditingController(
      text: (p != null && p.wholesalePrice > 0)
          ? (p.wholesalePrice % 1 == 0
              ? p.wholesalePrice.toInt().toString()
              : p.wholesalePrice.toString())
          : '',
    );
    _gstRateController = TextEditingController(
      text: (p != null && p.gstRate > 0)
          ? (p.gstRate % 1 == 0
              ? p.gstRate.toInt().toString()
              : p.gstRate.toString())
          : '',
    );
    _stockController = TextEditingController(
      text: (p != null && p.currentStock > 0)
          ? (p.currentStock % 1 == 0
              ? p.currentStock.toInt().toString()
              : p.currentStock.toString())
          : '',
    );
    _minStockController = TextEditingController(
      text: (p != null && p.minStock > 0)
          ? (p.minStock % 1 == 0
              ? p.minStock.toInt().toString()
              : p.minStock.toString())
          : '5',
    );
    _descController = TextEditingController(text: p?.description ?? '');
    _customUnitController = TextEditingController();

    _pcsPerBoxController = TextEditingController();
    _boxPriceController = TextEditingController();
    _boxCountController = TextEditingController();

    _pcsPerBoxController.addListener(_recalculateBoxConversion);
    _boxPriceController.addListener(_recalculateBoxConversion);
    _boxCountController.addListener(_recalculateBoxConversion);

    _selectedCategoryId = p?.categoryId;
    _selectedSubcategoryId = p?.subcategoryId;
    _imagePath = p?.imagePath;
    _selectedStatus = p?.status ?? 'active';

    if (p?.unit != null && _unitOptions.contains(p!.unit)) {
      _selectedUnit = p.unit;
    } else if (p?.unit != null) {
      _selectedUnit = 'custom';
      _customUnitController.text = p!.unit;
    }

    _nameController.addListener(_autoDetectUnitFromName);

    if (widget.autoLookupBarcode && _barcodeController.text.trim().isNotEmpty) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) {
          _performOnlineBarcodeLookup(_barcodeController.text);
        }
      });
    }
  }

  void _recalculateBoxConversion() {
    if (!_enableBoxConversion) return;
    final pcsPerBox = double.tryParse(_pcsPerBoxController.text.trim()) ?? 0;
    final boxPrice = double.tryParse(_boxPriceController.text.trim()) ?? 0;
    final boxCount = double.tryParse(_boxCountController.text.trim()) ?? 0;

    if (pcsPerBox > 0) {
      if (boxPrice > 0) {
        final costPerPc = boxPrice / pcsPerBox;
        _purchasePriceController.text = costPerPc % 1 == 0
            ? costPerPc.toInt().toString()
            : costPerPc.toStringAsFixed(2);
      }
      if (!_isEdit && boxCount > 0) {
        final totalPcs = boxCount * pcsPerBox;
        _stockController.text = totalPcs % 1 == 0
            ? totalPcs.toInt().toString()
            : totalPcs.toStringAsFixed(2);
      }
    }
  }

  void _autoDetectUnitFromName() {
    if (_selectedUnit == 'custom' || _unitTouched) return;
    final text = _nameController.text.trim();
    if (text.isEmpty) return;

    final inferred = BarcodeLookupService.inferUnitFromText(
        text, null, _descController.text);
    if (_unitOptions.contains(inferred) && _selectedUnit != inferred) {
      setState(() => _selectedUnit = inferred);
    }
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!_categoryInitialized) {
      final categories =
          Provider.of<CategoryProvider>(context, listen: false).categories;
      if (categories.isNotEmpty) {
        _categoryInitialized = true;
        if (_selectedCategoryId != null) {
          final exists = categories.any((c) => c.id == _selectedCategoryId);
          if (!exists) {
            setState(() {
              _selectedCategoryId = categories.first.id;
              _selectedSubcategoryId = null;
            });
          }
        } else {
          setState(() {
            _selectedCategoryId = categories.first.id;
          });
        }
      }
    }
  }

  @override
  void dispose() {
    _nameController.removeListener(_autoDetectUnitFromName);
    _pcsPerBoxController.removeListener(_recalculateBoxConversion);
    _boxPriceController.removeListener(_recalculateBoxConversion);
    _boxCountController.removeListener(_recalculateBoxConversion);

    _nameFocus.dispose();
    _nameController.dispose();
    _skuController.dispose();
    _barcodeController.dispose();
    _hsnSacController.dispose();
    _brandController.dispose();
    _purchasePriceController.dispose();
    _sellingPriceController.dispose();
    _wholesalePriceController.dispose();
    _gstRateController.dispose();
    _stockController.dispose();
    _minStockController.dispose();
    _descController.dispose();
    _customUnitController.dispose();

    _pcsPerBoxController.dispose();
    _boxPriceController.dispose();
    _boxCountController.dispose();

    super.dispose();
  }

  Future<void> _pickImage() async {
    showModalBottomSheet(
      context: context,
      shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(20))),
      builder: (ctx) => SafeArea(
        child: Wrap(
          children: [
            ListTile(
              leading: const Icon(Icons.camera_alt, color: AppColors.primary),
              title: const Text('Take Photo (Camera)'),
              onTap: () async {
                Navigator.pop(ctx);
                final picker = ImagePicker();
                final pickedFile =
                    await picker.pickImage(source: ImageSource.camera);
                if (pickedFile != null && mounted) {
                  setState(() {
                    _imagePath = pickedFile.path;
                    _autoValues.remove('image');
                  });
                }
              },
            ),
            ListTile(
              leading:
                  const Icon(Icons.photo_library, color: AppColors.primary),
              title: const Text('Choose from Gallery'),
              onTap: () async {
                Navigator.pop(ctx);
                final picker = ImagePicker();
                final pickedFile =
                    await picker.pickImage(source: ImageSource.gallery);
                if (pickedFile != null && mounted) {
                  setState(() {
                    _imagePath = pickedFile.path;
                    _autoValues.remove('image');
                  });
                }
              },
            ),
          ],
        ),
      ),
    );
  }

  // ═══════════════════════════ barcode lookup ═══════════════════════════

  Future<void> _performOnlineBarcodeLookup(String barcode) async {
    if (_isLookingUpBarcode) return;

    final cleanCode = barcode.trim();
    if (cleanCode.isEmpty) {
      setState(() {
        _lookup = const _LookupUi(
          phase: _LookupPhase.invalid,
          message: 'Enter or scan a barcode first.',
        );
      });
      return;
    }

    setState(() {
      _isLookingUpBarcode = true;
      _lookup = const _LookupUi(
        phase: _LookupPhase.loading,
        message: 'Searching online product databases...',
      );
    });

    try {
      final productProvider =
          Provider.of<ProductProvider>(context, listen: false);
      final localProduct = await productProvider.getProductByBarcode(cleanCode);
      if (!mounted) return;

      if (localProduct != null &&
          (!_isEdit || localProduct.id != widget.product!.id)) {
        setState(() {
          _lookup = _LookupUi(
            phase: _LookupPhase.invalid,
            message:
                'This barcode already belongs to "${localProduct.name}" in your inventory.',
          );
        });
        return;
      }

      final result = await BarcodeLookupService.lookupBarcode(cleanCode);
      if (!mounted) return;

      if (result == null || !result.isValid) {
        setState(() {
          _lookup = const _LookupUi(
            phase: _LookupPhase.notFound,
            message:
                'Product details were not found online. You can enter them manually.',
          );
        });
        return;
      }

      await _applyLookupResult(result);
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _lookup = _LookupUi(
          phase: _LookupPhase.unavailable,
          message: 'Lookup failed: $e',
        );
      });
    } finally {
      if (mounted) {
        setState(() => _isLookingUpBarcode = false);
      }
    }
  }

  Future<void> _applyLookupResult(OnlineProductResult result) async {
    final filled = <String>[];
    final kept = <String>[];

    bool canAutofill(String key, String currentValue) {
      final previousAutoValue = _autoValues[key];
      return currentValue.trim().isEmpty ||
          (previousAutoValue != null &&
              currentValue.trim() == previousAutoValue);
    }

    void fillTextField({
      required String key,
      required TextEditingController controller,
      required String? value,
      required String label,
    }) {
      final cleaned = value?.trim();
      if (cleaned == null || cleaned.isEmpty) return;
      if (canAutofill(key, controller.text)) {
        controller.text = cleaned;
        _autoValues[key] = cleaned;
        filled.add(label);
      } else {
        kept.add(label);
      }
    }

    fillTextField(
        key: 'name',
        controller: _nameController,
        value: result.name,
        label: 'Name');
    fillTextField(
        key: 'brand',
        controller: _brandController,
        value: result.brand,
        label: 'Brand');
    fillTextField(
        key: 'description',
        controller: _descController,
        value: result.description,
        label: 'Description');

    String? categoryNote;
    if (!_isEdit &&
        !_categoryTouched &&
        (result.category?.trim().isNotEmpty ?? false)) {
      final categoryProvider =
          Provider.of<CategoryProvider>(context, listen: false);
      final categoryId =
          await categoryProvider.resolveOrCreateCategory(result.category);
      if (!mounted) return;

      final resolvedCategory = categoryProvider.categories
          .where((category) => category.id == categoryId)
          .firstOrNull;
      if (resolvedCategory != null) {
        setState(() {
          _selectedCategoryId = resolvedCategory.isSubcategory
              ? resolvedCategory.parentId
              : resolvedCategory.id;
          _selectedSubcategoryId =
              resolvedCategory.isSubcategory ? resolvedCategory.id : null;
        });
        categoryNote = 'Category set to ${resolvedCategory.name}.';
        filled.add('Category');
      }
    } else if (result.category?.trim().isNotEmpty ?? false) {
      kept.add('Category');
    }

    final suggestedUnit = result.unit ??
        BarcodeLookupService.inferUnitFromText(
            result.name, null, result.description);
    if (!_isEdit &&
        !_unitTouched &&
        _selectedUnit != 'custom' &&
        _unitOptions.contains(suggestedUnit)) {
      setState(() => _selectedUnit = suggestedUnit);
      filled.add('Unit');
    } else if (_unitOptions.contains(suggestedUnit)) {
      kept.add('Unit');
    }

    final imageUrl = result.imageUrl?.trim();
    if (imageUrl != null && imageUrl.isNotEmpty) {
      if (canAutofill('image', _imagePath ?? '')) {
        setState(() {
          _imagePath = imageUrl;
          _autoValues['image'] = imageUrl;
        });
        filled.add('Image');
      } else {
        kept.add('Image');
      }
    }

    if (!mounted) return;
    setState(() {
      _lookup = _LookupUi(
        phase: _LookupPhase.found,
        message: result.imageUrl?.trim().isNotEmpty ?? false
            ? 'Product details loaded from ${result.source}. Please review before saving.'
            : 'Product details loaded, but no catalog photo was available. Add one manually if needed.',
        filled: filled,
        kept: kept,
        categoryNote: categoryNote,
      );
    });
  }

  Widget _buildLookupBanner() {
    final ui = _lookup;
    if (ui.phase == _LookupPhase.idle) return const SizedBox.shrink();

    late final Color color;
    late final IconData icon;
    late final String title;
    switch (ui.phase) {
      case _LookupPhase.loading:
        color = AppColors.info;
        icon = Icons.search;
        title = 'Looking up product...';
        break;
      case _LookupPhase.found:
        color = AppColors.success;
        icon = Icons.check_circle;
        title = 'Product found';
        break;
      case _LookupPhase.notFound:
        color = AppColors.info;
        icon = Icons.edit_note_rounded;
        title = 'Not found online';
        break;
      case _LookupPhase.unavailable:
        color = AppColors.warning;
        icon = Icons.cloud_off_rounded;
        title = "Couldn't reach the databases";
        break;
      case _LookupPhase.invalid:
        color = AppColors.warning;
        icon = Icons.info_outline;
        title = 'Check the barcode';
        break;
      case _LookupPhase.idle:
        return const SizedBox.shrink();
    }

    return AnimatedSize(
      duration: const Duration(milliseconds: 250),
      alignment: Alignment.topCenter,
      child: Container(
        width: double.infinity,
        margin: const EdgeInsets.only(top: 12),
        padding: const EdgeInsets.fromLTRB(14, 12, 6, 12),
        decoration: BoxDecoration(
          color: color.withValues(alpha: 0.09),
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: color.withValues(alpha: 0.35)),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                ui.phase == _LookupPhase.loading
                    ? SizedBox(
                        width: 18,
                        height: 18,
                        child: CircularProgressIndicator(
                            strokeWidth: 2.2, color: color))
                    : Icon(icon, color: color, size: 20),
                const SizedBox(width: 10),
                Expanded(
                    child: Text(title,
                        style: TextStyle(
                            fontWeight: FontWeight.w800, color: color))),
                if (ui.phase != _LookupPhase.loading)
                  IconButton(
                    visualDensity: VisualDensity.compact,
                    icon: const Icon(Icons.close, size: 18),
                    tooltip: 'Dismiss',
                    onPressed: () =>
                        setState(() => _lookup = const _LookupUi()),
                  ),
              ],
            ),
            if (ui.phase == _LookupPhase.loading) ...[
              const SizedBox(height: 8),
              Padding(
                padding: const EdgeInsets.only(right: 8),
                child: ClipRRect(
                    borderRadius: BorderRadius.circular(4),
                    child: LinearProgressIndicator(minHeight: 3, color: color)),
              ),
            ],
            Padding(
              padding: const EdgeInsets.only(top: 4, right: 8),
              child: Text(ui.message, style: const TextStyle(fontSize: 12.5)),
            ),
            if (ui.filled.isNotEmpty) ...[
              const SizedBox(height: 8),
              Wrap(
                spacing: 6,
                runSpacing: 6,
                children: [
                  for (final f in ui.filled)
                    Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 8, vertical: 3),
                      decoration: BoxDecoration(
                          color: color.withValues(alpha: 0.14),
                          borderRadius: BorderRadius.circular(20)),
                      child: Text('✓ $f',
                          style: TextStyle(
                              fontSize: 11,
                              fontWeight: FontWeight.w700,
                              color: color)),
                    ),
                ],
              ),
            ],
            if (ui.kept.isNotEmpty)
              Padding(
                padding: const EdgeInsets.only(top: 6),
                child: Text(
                  'Kept your own values for: ${ui.kept.join(", ")}',
                  style: const TextStyle(fontSize: 11.5, color: Colors.grey),
                ),
              ),
            if (ui.categoryNote != null)
              Padding(
                padding: const EdgeInsets.only(top: 6),
                child: Text(ui.categoryNote!,
                    style: const TextStyle(
                        fontSize: 11.5, fontWeight: FontWeight.w600)),
              ),
            if (ui.phase == _LookupPhase.notFound ||
                ui.phase == _LookupPhase.unavailable ||
                ui.phase == _LookupPhase.found)
              Wrap(
                spacing: 4,
                children: [
                  if (ui.phase != _LookupPhase.found)
                    TextButton.icon(
                      icon: const Icon(Icons.keyboard_alt_outlined, size: 16),
                      label: const Text('Enter details manually'),
                      onPressed: () {
                        setState(() => _lookup = const _LookupUi());
                        _nameFocus.requestFocus();
                      },
                    ),
                  TextButton.icon(
                    icon: const Icon(Icons.refresh, size: 16),
                    label: Text(ui.phase == _LookupPhase.found
                        ? 'Search again'
                        : 'Try again'),
                    onPressed: () =>
                        _performOnlineBarcodeLookup(_barcodeController.text),
                  ),
                ],
              ),
          ],
        ),
      ),
    );
  }

  // ═══════════════════════════ save ═══════════════════════════

  Future<void> _saveProduct() async {
    if (_isSaving || !_formKey.currentState!.validate()) return;

    if (_selectedCategoryId == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
            content: Text('Please select a category'),
            backgroundColor: AppColors.danger),
      );
      return;
    }

    setState(() => _isSaving = true);

    final productProvider =
        Provider.of<ProductProvider>(context, listen: false);
    final categoryProvider =
        Provider.of<CategoryProvider>(context, listen: false);
    final isEdit = _isEdit;
    final now = DateTime.now().toIso8601String();

    final finalUnit = _selectedUnit == 'custom'
        ? _customUnitController.text.trim()
        : _selectedUnit;

    final selectedCat = categoryProvider.categories
        .where((c) => c.id == _selectedCategoryId)
        .firstOrNull;
    final int resolvedCategoryId;
    final int? resolvedSubcategoryId;
    if (selectedCat != null && selectedCat.isSubcategory) {
      resolvedCategoryId = selectedCat.parentId!;
      resolvedSubcategoryId = selectedCat.id;
    } else {
      resolvedCategoryId = _selectedCategoryId!;
      resolvedSubcategoryId = _selectedSubcategoryId;
    }

    final product = ProductModel(
      id: widget.product?.id,
      name: _nameController.text.trim(),
      sku: _skuController.text.trim(),
      barcode: _barcodeController.text.trim().isNotEmpty
          ? _barcodeController.text.trim()
          : BarcodeUtils.generateEan13WithCheckDigit(
              '890${DateTime.now().millisecondsSinceEpoch.toString().substring(4)}'),
      hsnSac: _hsnSacController.text.trim().isNotEmpty
          ? _hsnSacController.text.trim()
          : null,
      categoryId: resolvedCategoryId,
      subcategoryId: resolvedSubcategoryId,
      brand: _brandController.text.trim().isNotEmpty
          ? _brandController.text.trim()
          : null,
      purchasePrice: double.tryParse(_purchasePriceController.text) ?? 0.0,
      sellingPrice: double.tryParse(_sellingPriceController.text) ?? 0.0,
      wholesalePrice: double.tryParse(_wholesalePriceController.text) ?? 0.0,
      gstRate: double.tryParse(_gstRateController.text) ?? 0.0,
      currentStock: isEdit
          ? (widget.product?.currentStock ?? 0.0)
          : (double.tryParse(_stockController.text) ?? 0.0),
      minStock: double.tryParse(_minStockController.text) ?? 5.0,
      unit: finalUnit.isNotEmpty ? finalUnit : 'pcs',
      imagePath: _imagePath,
      status: _selectedStatus,
      description: _descController.text.trim(),
      createdAt: widget.product?.createdAt ?? now,
      updatedAt: now,
    );

    final bool success = isEdit
        ? await productProvider.updateProduct(product)
        : await productProvider.addProduct(product);

    if (!mounted) return;
    setState(() => _isSaving = false);

    if (success) {
      Navigator.pop(context);
      UiUtils.showTopMessage(
          context,
          isEdit
              ? 'Product updated successfully'
              : 'Product created successfully',
          isError: false);
    } else {
      final errMsg = productProvider.errorMessage ?? 'Failed to save product.';
      UiUtils.showTopMessage(context, errMsg, isError: true);
    }
  }

  // ═══════════════════════════ UI helpers ═══════════════════════════

  InputDecoration _deco({
    required String labelText,
    Widget? prefixIcon,
    Widget? suffixIcon,
    String? hintText,
    String? prefixText,
  }) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    OutlineInputBorder border(Color c, [double w = 1]) => OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: BorderSide(color: c, width: w));
    return InputDecoration(
      labelText: labelText,
      hintText: hintText,
      prefixIcon: prefixIcon,
      suffixIcon: suffixIcon,
      prefixText: prefixText,
      prefixStyle: const TextStyle(
          fontWeight: FontWeight.bold, color: AppColors.primary),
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
        border: Border.all(
            color:
                dark ? Colors.white10 : Colors.black.withValues(alpha: 0.07)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(icon, size: 16, color: AppColors.primary),
              const SizedBox(width: 8),
              Text(title,
                  style: const TextStyle(
                      fontSize: 11.5,
                      fontWeight: FontWeight.w800,
                      color: Colors.grey,
                      letterSpacing: 0.9)),
            ],
          ),
          const SizedBox(height: 12),
          child,
        ],
      ),
    );
  }

  Widget _buildImagePreview() {
    final path = _imagePath ?? '';
    final isNet = path.startsWith('http');
    final isFile = path.isNotEmpty && !isNet;

    Widget placeholder(String text) => Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            const Icon(Icons.add_a_photo_rounded,
                color: AppColors.primary, size: 28),
            const SizedBox(height: 4),
            Text(text,
                style: const TextStyle(
                    fontSize: 12.5,
                    color: AppColors.primary,
                    fontWeight: FontWeight.bold)),
          ],
        );

    Widget content;
    if (isNet) {
      content = Image.network(
        path,
        fit: BoxFit.cover,
        width: double.infinity,
        errorBuilder: (context, error, stackTrace) => const Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(Icons.broken_image, color: Colors.grey, size: 28),
            SizedBox(height: 4),
            Text('Failed to load image URL',
                style: TextStyle(fontSize: 11, color: Colors.grey)),
          ],
        ),
      );
    } else if (isFile) {
      content =
          Image.file(File(path), fit: BoxFit.cover, width: double.infinity);
    } else {
      content = placeholder(path.isEmpty
          ? 'Tap to Select Product Image'
          : 'Select Product Image');
    }

    return GestureDetector(
      onTap: _pickImage,
      child: Container(
        height: 120,
        width: double.infinity,
        decoration: BoxDecoration(
          color: AppColors.primary.withValues(alpha: 0.04),
          borderRadius: BorderRadius.circular(14),
          border: Border.all(
              color: AppColors.primary.withValues(alpha: 0.3), width: 1.5),
        ),
        child: Stack(
          fit: StackFit.expand,
          children: [
            ClipRRect(borderRadius: BorderRadius.circular(13), child: content),
            if (isNet || isFile)
              Positioned(
                top: 6,
                right: 6,
                child: Row(
                  children: [
                    if (isNet)
                      Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 8, vertical: 3),
                        decoration: BoxDecoration(
                            color: Colors.black54,
                            borderRadius: BorderRadius.circular(20)),
                        child: const Text('Online image',
                            style: TextStyle(
                                color: Colors.white,
                                fontSize: 10.5,
                                fontWeight: FontWeight.w700)),
                      ),
                    const SizedBox(width: 6),
                    InkWell(
                      onTap: () => setState(() {
                        _imagePath = null;
                        _autoValues.remove('image');
                      }),
                      child: Container(
                        padding: const EdgeInsets.all(5),
                        decoration: const BoxDecoration(
                            color: Colors.black54, shape: BoxShape.circle),
                        child: const Icon(Icons.close,
                            size: 14, color: Colors.white),
                      ),
                    ),
                  ],
                ),
              ),
          ],
        ),
      ),
    );
  }

  Widget _barcodeField() {
    return TextFormField(
      controller: _barcodeController,
      textInputAction: TextInputAction.search,
      onChanged: (_) => setState(() {}),
      decoration: _deco(
        labelText: 'Barcode',
        prefixIcon: const Icon(Icons.barcode_reader, color: AppColors.primary),
        suffixIcon: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (_barcodeController.text.isNotEmpty)
              IconButton(
                icon: const Icon(Icons.clear, size: 18, color: Colors.grey),
                tooltip: 'Clear Barcode',
                onPressed: () {
                  setState(() => _barcodeController.clear());
                },
              ),
            if (_isLookingUpBarcode)
              const Padding(
                padding: EdgeInsets.symmetric(horizontal: 6),
                child: SizedBox(
                    width: 16,
                    height: 16,
                    child: CircularProgressIndicator(strokeWidth: 2)),
              )
            else
              IconButton(
                icon:
                    const Icon(Icons.cloud_download, color: AppColors.primary),
                tooltip: 'Auto-fill online from barcode',
                onPressed: () =>
                    _performOnlineBarcodeLookup(_barcodeController.text),
              ),
            IconButton(
              icon: const Icon(Icons.camera_alt_rounded,
                  color: AppColors.primary),
              tooltip: 'Scan Barcode with Camera',
              onPressed: () async {
                final scannedBarcode = await Navigator.push<String>(
                  context,
                  MaterialPageRoute(
                      builder: (_) =>
                          const BarcodeScannerScreen(mode: 'add_product')),
                );
                if (!mounted ||
                    scannedBarcode == null ||
                    scannedBarcode.trim().isEmpty) {
                  return;
                }
                setState(() => _barcodeController.text = scannedBarcode.trim());
                _performOnlineBarcodeLookup(scannedBarcode.trim());
              },
            ),
            const SizedBox(width: 4),
          ],
        ),
      ),
      onFieldSubmitted: (val) => _performOnlineBarcodeLookup(val),
    );
  }

  Widget _categoryDropdown(List<CategoryModel> categories, int? effectiveId) {
    return DropdownButtonFormField<int>(
      key: ValueKey('category-$effectiveId-${categories.length}'),
      initialValue: effectiveId,
      decoration: _deco(
        labelText: 'Category *',
        prefixIcon:
            const Icon(Icons.category_outlined, color: AppColors.primary),
        suffixIcon: IconButton(
          icon: const Icon(Icons.add_circle, color: AppColors.primary),
          tooltip: 'Add new category',
          onPressed: () async {
            await showDialog(
                context: context,
                barrierDismissible: false,
                builder: (_) => const _QuickAddCategoryDialog());
            if (!mounted) return;
            final categoryProvider =
                Provider.of<CategoryProvider>(context, listen: false);
            await categoryProvider.loadCategories();
          },
        ),
      ),
      items: categories
          .where((c) => c.id != null)
          .map((c) => DropdownMenuItem<int>(
                value: c.id!,
                child: Text(c.isSubcategory ? '  ↳ ${c.name}' : c.name,
                    overflow: TextOverflow.ellipsis),
              ))
          .toList(),
      onChanged: (val) => setState(() {
        _categoryTouched = true;
        _selectedCategoryId = val;
        _selectedSubcategoryId = null;
      }),
      validator: (v) => v == null ? 'Please select a category' : null,
      isExpanded: true,
    );
  }

  Widget _subcategoryDropdown(
      List<CategoryModel> subcategories, int? effectiveId) {
    return DropdownButtonFormField<int?>(
      key: ValueKey('subcategory-$effectiveId-$_selectedCategoryId'),
      initialValue: effectiveId,
      decoration: _deco(
        labelText: 'Subcategory (Optional)',
        prefixIcon:
            const Icon(Icons.account_tree_outlined, color: AppColors.primary),
      ),
      items: [
        const DropdownMenuItem<int?>(value: null, child: Text('None')),
        ...subcategories.where((c) => c.id != null).map(
            (c) => DropdownMenuItem<int?>(value: c.id, child: Text(c.name))),
      ],
      onChanged: (val) => setState(() {
        _categoryTouched = true;
        _selectedSubcategoryId = val;
      }),
      isExpanded: true,
    );
  }

  // ═══════════════════════════ build ═══════════════════════════

  @override
  Widget build(BuildContext context) {
    final categoryProvider = Provider.of<CategoryProvider>(context);
    final symbol = Provider.of<SettingsProvider>(context).currencySymbol;
    final categories = categoryProvider.categories;

    final subcategories = _selectedCategoryId != null
        ? categories
            .where((c) => c.isSubcategory && c.parentId == _selectedCategoryId)
            .toList()
        : const <CategoryModel>[];

    if (categories.isNotEmpty && !_categoryInitialized) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        _categoryInitialized = true;
        if (_selectedCategoryId == null) {
          setState(() => _selectedCategoryId = categories.first.id);
        } else {
          final exists = categories.any((c) => c.id == _selectedCategoryId);
          if (!exists) {
            setState(() {
              _selectedCategoryId = categories.first.id;
              _selectedSubcategoryId = null;
            });
          }
        }
      });
    }

    final effectiveCategoryId =
        categories.any((c) => c.id == _selectedCategoryId)
            ? _selectedCategoryId
            : null;
    final effectiveSubcategoryId =
        subcategories.any((c) => c.id != null && c.id == _selectedSubcategoryId)
            ? _selectedSubcategoryId
            : null;

    final mediaQuery = MediaQuery.of(context);
    final isMobile = mediaQuery.size.width < 540;

    return Dialog(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
      insetPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 24),
      clipBehavior: Clip.antiAlias,
      child: Container(
        width: 700,
        constraints: BoxConstraints(maxHeight: mediaQuery.size.height * 0.9),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            // ── Header ──
            Container(
              padding: const EdgeInsets.fromLTRB(20, 14, 8, 14),
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  colors: [
                    AppColors.primary,
                    Color.lerp(AppColors.primary, const Color(0xFF0F172A), 0.5)!
                  ],
                ),
              ),
              child: Row(
                children: [
                  Container(
                    padding: const EdgeInsets.all(9),
                    decoration: BoxDecoration(
                        color: Colors.white.withValues(alpha: 0.18),
                        borderRadius: BorderRadius.circular(12)),
                    child: const Icon(Icons.inventory_2_rounded,
                        color: Colors.white, size: 22),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          _isEdit ? 'Edit Product Details' : 'Add New Product',
                          style: const TextStyle(
                              fontSize: 18,
                              fontWeight: FontWeight.w800,
                              color: Colors.white),
                        ),
                        Text(
                          'Scan a barcode to auto-fill details',
                          style: TextStyle(
                              fontSize: 11.5,
                              color: Colors.white.withValues(alpha: 0.8)),
                        ),
                      ],
                    ),
                  ),
                  IconButton(
                      icon: const Icon(Icons.close, color: Colors.white),
                      onPressed: () => Navigator.pop(context)),
                ],
              ),
            ),

            // ── Scrollable body ──
            Expanded(
              child: SingleChildScrollView(
                padding: EdgeInsets.only(
                    left: 18,
                    right: 18,
                    top: 16,
                    bottom: mediaQuery.viewInsets.bottom + 20),
                child: Form(
                  key: _formKey,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      _buildImagePreview(),
                      const SizedBox(height: 14),
                      _section(
                        Icons.push_pin_outlined,
                        'BASIC PRODUCT DETAILS',
                        Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Padding(
                              padding: const EdgeInsets.only(bottom: 12),
                              child: TextFormField(
                                controller: _nameController,
                                focusNode: _nameFocus,
                                decoration: _deco(
                                  labelText: 'Product Name *',
                                  prefixIcon: const Icon(
                                      Icons.shopping_bag_outlined,
                                      color: AppColors.primary),
                                  hintText: 'e.g., Basmati Rice 5kg',
                                ),
                                validator: (v) => v == null || v.trim().isEmpty
                                    ? 'Enter product name'
                                    : null,
                              ),
                            ),
                            _fields([
                              TextFormField(
                                controller: _skuController,
                                decoration: _deco(
                                  labelText: 'SKU *',
                                  prefixIcon: const Icon(Icons.qr_code,
                                      color: AppColors.primary),
                                  suffixIcon: IconButton(
                                    icon: const Icon(Icons.auto_awesome,
                                        size: 18, color: AppColors.primary),
                                    tooltip: 'Generate SKU',
                                    onPressed: () {
                                      setState(() {
                                        _skuController.text =
                                            'SKU-${DateTime.now().millisecondsSinceEpoch.toString().substring(7)}';
                                      });
                                    },
                                  ),
                                ),
                                validator: (v) => v == null || v.trim().isEmpty
                                    ? 'Enter SKU'
                                    : null,
                              ),
                              _barcodeField(),
                            ], cols: isMobile ? 1 : 2),
                            _buildLookupBanner(),
                            const SizedBox(height: 12),
                            _fields([
                              TextFormField(
                                controller: _brandController,
                                decoration: _deco(
                                  labelText: 'Brand / Manufacturer',
                                  prefixIcon: const Icon(
                                      Icons.branding_watermark_outlined,
                                      color: AppColors.primary),
                                  hintText: 'e.g., Nestle, Samsung, Local',
                                ),
                              ),
                              TextFormField(
                                controller: _hsnSacController,
                                decoration: _deco(
                                  labelText: 'HSN / SAC Code (Optional)',
                                  prefixIcon: const Icon(Icons.tag_outlined,
                                      color: AppColors.primary),
                                  hintText: 'e.g., 1006',
                                ),
                              ),
                            ], cols: isMobile ? 1 : 2),
                          ],
                        ),
                      ),
                      _section(
                        Icons.folder_open_outlined,
                        'CATEGORY SELECTION',
                        _fields([
                          _categoryDropdown(categories, effectiveCategoryId),
                          if (subcategories.isNotEmpty)
                            _subcategoryDropdown(
                                subcategories, effectiveSubcategoryId),
                        ], cols: isMobile ? 1 : 2),
                      ),
                      _section(
                        Icons.payments_outlined,
                        'PRICING & TAX',
                        Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            _fields([
                              if (Provider.of<AuthProvider>(context,
                                      listen: false)
                                  .isAdmin)
                                TextFormField(
                                  controller: _purchasePriceController,
                                  keyboardType:
                                      const TextInputType.numberWithOptions(
                                          decimal: true),
                                  decoration: _deco(
                                    labelText: 'Purchase / Cost Price *',
                                    prefixText: '$symbol ',
                                    prefixIcon: const Icon(Icons.south_west,
                                        color: Colors.blue, size: 18),
                                  ),
                                  validator: (v) =>
                                      v == null || double.tryParse(v) == null
                                          ? 'Required'
                                          : null,
                                ),
                              TextFormField(
                                controller: _sellingPriceController,
                                keyboardType:
                                    const TextInputType.numberWithOptions(
                                        decimal: true),
                                decoration: _deco(
                                  labelText: 'Retail Selling Price *',
                                  prefixText: '$symbol ',
                                  prefixIcon: const Icon(Icons.north_east,
                                      color: AppColors.success, size: 18),
                                ),
                                validator: (v) =>
                                    v == null || double.tryParse(v) == null
                                        ? 'Required'
                                        : null,
                              ),
                              TextFormField(
                                controller: _wholesalePriceController,
                                keyboardType:
                                    const TextInputType.numberWithOptions(
                                        decimal: true),
                                decoration: _deco(
                                  labelText: 'Wholesale Price',
                                  prefixText: '$symbol ',
                                  prefixIcon: const Icon(
                                      Icons.storefront_outlined,
                                      size: 18),
                                ),
                              ),
                              TextFormField(
                                controller: _gstRateController,
                                keyboardType:
                                    const TextInputType.numberWithOptions(
                                        decimal: true),
                                decoration: _deco(
                                    labelText: 'GST % Rate',
                                    prefixIcon:
                                        const Icon(Icons.percent, size: 18)),
                              ),
                            ], cols: isMobile ? 1 : 2),
                            Padding(
                              padding: const EdgeInsets.only(bottom: 12),
                              child: Wrap(
                                spacing: 6,
                                runSpacing: 6,
                                crossAxisAlignment: WrapCrossAlignment.center,
                                children: [
                                  const Text('Quick GST:',
                                      style: TextStyle(
                                          fontSize: 11.5,
                                          color: Colors.grey,
                                          fontWeight: FontWeight.w600)),
                                  for (final rate in [0, 5, 12, 18, 28])
                                    ActionChip(
                                      visualDensity: VisualDensity.compact,
                                      label: Text('$rate%',
                                          style: const TextStyle(fontSize: 11)),
                                      onPressed: () => setState(() =>
                                          _gstRateController.text = '$rate'),
                                    ),
                                ],
                              ),
                            ),
                            if (Provider.of<AuthProvider>(context,
                                    listen: false)
                                .isAdmin)
                              _buildBoxCalculator(isMobile, symbol),
                            if (Provider.of<AuthProvider>(context,
                                    listen: false)
                                .isAdmin)
                              const SizedBox(height: 12),
                            if (Provider.of<AuthProvider>(context,
                                    listen: false)
                                .isAdmin)
                              _buildProfitIndicator(symbol),
                            const SizedBox(height: 12),
                          ],
                        ),
                      ),
                      _section(
                        Icons.inventory_2_outlined,
                        'INVENTORY & MEASUREMENT',
                        _fields([
                          TextFormField(
                            controller: _stockController,
                            keyboardType: const TextInputType.numberWithOptions(
                                decimal: true),
                            enabled: !_isEdit,
                            decoration: _deco(
                              labelText: _isEdit
                                  ? 'Current Stock (Read-only)'
                                  : 'Opening Stock *',
                              prefixIcon: const Icon(Icons.inventory_2_outlined,
                                  color: AppColors.primary, size: 18),
                            ),
                            validator: (v) => _isEdit
                                ? null
                                : (v == null || double.tryParse(v) == null
                                    ? 'Required'
                                    : null),
                          ),
                          TextFormField(
                            controller: _minStockController,
                            keyboardType: const TextInputType.numberWithOptions(
                                decimal: true),
                            decoration: _deco(
                              labelText: 'Min Stock Alert *',
                              prefixIcon: const Icon(
                                  Icons.warning_amber_outlined,
                                  color: AppColors.warning,
                                  size: 18),
                            ),
                            validator: (v) =>
                                v == null || double.tryParse(v) == null
                                    ? 'Required'
                                    : null,
                          ),
                          DropdownButtonFormField<String>(
                            key: ValueKey('unit-$_selectedUnit'),
                            initialValue: _selectedUnit,
                            decoration: _deco(labelText: 'Unit'),
                            items: _unitOptions
                                .map((u) => DropdownMenuItem(
                                    value: u, child: Text(u.toUpperCase())))
                                .toList(),
                            onChanged: (val) {
                              if (val != null) {
                                setState(() {
                                  _unitTouched = true;
                                  _selectedUnit = val;
                                });
                              }
                            },
                          ),
                          if (_selectedUnit == 'custom')
                            TextFormField(
                                controller: _customUnitController,
                                decoration: _deco(labelText: 'Custom Unit')),
                          DropdownButtonFormField<String>(
                            key: ValueKey('status-$_selectedStatus'),
                            initialValue: _selectedStatus,
                            decoration: _deco(labelText: 'Status'),
                            items: const [
                              DropdownMenuItem(
                                  value: 'active', child: Text('Active')),
                              DropdownMenuItem(
                                  value: 'inactive', child: Text('Inactive')),
                            ],
                            onChanged: (val) {
                              if (val != null) {
                                setState(() => _selectedStatus = val);
                              }
                            },
                          ),
                        ], cols: isMobile ? 2 : 3),
                      ),
                      _section(
                        Icons.notes_rounded,
                        'DESCRIPTION',
                        Padding(
                          padding: const EdgeInsets.only(bottom: 12),
                          child: TextFormField(
                            controller: _descController,
                            maxLines: 2,
                            decoration: _deco(
                              labelText: 'Description (Optional)',
                              prefixIcon: const Icon(Icons.description_outlined,
                                  color: AppColors.primary),
                            ),
                          ),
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
                      padding: const EdgeInsets.symmetric(
                          horizontal: 20, vertical: 12),
                      shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(10)),
                    ),
                    onPressed: _isSaving ? null : () => Navigator.pop(context),
                    child: const Text('Cancel'),
                  ),
                  const SizedBox(width: 12),
                  ElevatedButton.icon(
                    style: ElevatedButton.styleFrom(
                      backgroundColor: AppColors.primary,
                      foregroundColor: Colors.white,
                      padding: const EdgeInsets.symmetric(
                          horizontal: 24, vertical: 12),
                      shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(10)),
                    ),
                    icon: _isSaving
                        ? const SizedBox(
                            width: 18,
                            height: 18,
                            child: CircularProgressIndicator(
                                strokeWidth: 2, color: Colors.white),
                          )
                        : Icon(_isEdit ? Icons.save : Icons.add),
                    label: Text(
                      _isSaving
                          ? 'Saving...'
                          : (_isEdit ? 'Save Changes' : 'Create Product'),
                      style: const TextStyle(fontWeight: FontWeight.bold),
                    ),
                    onPressed: _isSaving ? null : _saveProduct,
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  // ───────────────────────────── box calculator ─────────────────────────────

  Widget _buildBoxCalculator(bool isMobile, String symbol) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: Colors.blue.withValues(alpha: 0.05),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: Colors.blue.withValues(alpha: 0.25)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(Icons.all_inbox_rounded, color: Colors.blue, size: 20),
              const SizedBox(width: 8),
              const Expanded(
                child: Text(
                  'Box / Pack Calculator (Buy Box, Sell Loose)',
                  style: TextStyle(
                      fontWeight: FontWeight.bold,
                      fontSize: 13,
                      color: Colors.blue),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              Switch(
                value: _enableBoxConversion,
                activeThumbColor: Colors.blue,
                onChanged: (val) {
                  setState(() {
                    _enableBoxConversion = val;
                    if (val) _recalculateBoxConversion();
                  });
                },
              ),
            ],
          ),
          if (_enableBoxConversion) ...[
            const SizedBox(height: 6),
            const Text(
              'Auto-calculates Cost Price per piece & Total Stock from Box purchase:',
              style: TextStyle(fontSize: 11, color: Colors.grey),
            ),
            const SizedBox(height: 10),
            _fields([
              TextFormField(
                controller: _pcsPerBoxController,
                keyboardType: TextInputType.number,
                decoration: _deco(
                    labelText: isMobile ? 'Pcs in Box *' : 'Pcs in 1 Box *',
                    hintText: 'e.g., 12'),
              ),
              TextFormField(
                controller: _boxPriceController,
                keyboardType:
                    const TextInputType.numberWithOptions(decimal: true),
                decoration: _deco(
                  labelText: isMobile ? 'Box Cost *' : '1 Box Cost *',
                  hintText: 'e.g., 120',
                  prefixText: '$symbol ',
                ),
              ),
              TextFormField(
                controller: _boxCountController,
                keyboardType:
                    const TextInputType.numberWithOptions(decimal: true),
                decoration: _deco(
                    labelText: isMobile ? 'Boxes Count (Qty)' : 'Boxes Count',
                    hintText: 'e.g., 2'),
              ),
            ], cols: isMobile ? 2 : 3),
            AnimatedBuilder(
              animation: Listenable.merge([
                _pcsPerBoxController,
                _boxPriceController,
                _boxCountController,
                _sellingPriceController
              ]),
              builder: (context, _) {
                final pcsPerBox =
                    double.tryParse(_pcsPerBoxController.text.trim()) ?? 0;
                final boxPrice =
                    double.tryParse(_boxPriceController.text.trim()) ?? 0;
                final boxCount =
                    double.tryParse(_boxCountController.text.trim()) ?? 0;
                final sellPerPc =
                    double.tryParse(_sellingPriceController.text.trim()) ?? 0;

                if (pcsPerBox <= 0) {
                  return const Text(
                    'Enter Pcs per Box (e.g. 12) to calculate unit cost & stock.',
                    style: TextStyle(
                        fontSize: 11,
                        fontStyle: FontStyle.italic,
                        color: Colors.grey),
                  );
                }

                final costPerPc = boxPrice > 0 ? boxPrice / pcsPerBox : 0.0;
                final totalPcs = boxCount * pcsPerBox;
                final profitPerBox =
                    sellPerPc > 0 ? (pcsPerBox * sellPerPc) - boxPrice : 0.0;

                return Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: Theme.of(context).cardColor,
                    borderRadius: BorderRadius.circular(8),
                    border:
                        Border.all(color: Colors.blue.withValues(alpha: 0.3)),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        '✓ Auto Cost Price / Pc: ${Formatters.currency(costPerPc, symbol: symbol)} / piece',
                        style: const TextStyle(
                            fontWeight: FontWeight.bold,
                            fontSize: 12,
                            color: Colors.blue),
                      ),
                      if (totalPcs > 0) ...[
                        const SizedBox(height: 2),
                        Text(
                          '✓ Auto Current Stock: ${Formatters.number(totalPcs)} Pcs (${Formatters.number(boxCount)} Boxes × $pcsPerBox Pcs)',
                          style: const TextStyle(
                              fontWeight: FontWeight.bold,
                              fontSize: 12,
                              color: AppColors.success),
                        ),
                      ],
                      if (profitPerBox > 0) ...[
                        const SizedBox(height: 2),
                        Text(
                          '✓ Profit per Full Box: ${Formatters.currency(profitPerBox, symbol: symbol)} / box',
                          style: const TextStyle(
                              fontSize: 11,
                              fontWeight: FontWeight.bold,
                              color: AppColors.success),
                        ),
                      ],
                    ],
                  ),
                );
              },
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildProfitIndicator(String symbol) {
    return AnimatedBuilder(
      animation:
          Listenable.merge([_purchasePriceController, _sellingPriceController]),
      builder: (context, _) {
        final sell = double.tryParse(_sellingPriceController.text) ?? 0.0;
        final profit =
            sell - (double.tryParse(_purchasePriceController.text) ?? 0.0);
        final margin = sell > 0 ? (profit / sell) * 100 : 0.0;
        final c = profit >= 0 ? AppColors.success : AppColors.danger;
        return Container(
          width: double.infinity,
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
          decoration: BoxDecoration(
            color: c.withValues(alpha: 0.1),
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: c.withValues(alpha: 0.3)),
          ),
          child: Wrap(
            alignment: WrapAlignment.spaceBetween,
            spacing: 12,
            runSpacing: 4,
            children: [
              Text(
                'Est. Profit: ${Formatters.currency(profit, symbol: symbol)}',
                style: TextStyle(
                    fontWeight: FontWeight.bold, fontSize: 13, color: c),
              ),
              Text(
                'Profit Margin: ${margin.toStringAsFixed(1)}%',
                style: TextStyle(
                    fontWeight: FontWeight.bold, fontSize: 13, color: c),
              ),
            ],
          ),
        );
      },
    );
  }
}

// ── Quick-Add Category Dialog (accessible from Product Form) ────────────────
class _QuickAddCategoryDialog extends StatefulWidget {
  const _QuickAddCategoryDialog();

  @override
  State<_QuickAddCategoryDialog> createState() =>
      _QuickAddCategoryDialogState();
}

class _QuickAddCategoryDialogState extends State<_QuickAddCategoryDialog> {
  final _formKey = GlobalKey<FormState>();
  final _nameController = TextEditingController();
  final _descController = TextEditingController();
  int? _selectedParentId;

  @override
  void dispose() {
    _nameController.dispose();
    _descController.dispose();
    super.dispose();
  }

  void _save() async {
    if (!_formKey.currentState!.validate()) return;
    final provider = Provider.of<CategoryProvider>(context, listen: false);
    final now = DateTime.now().toIso8601String();
    final cat = CategoryModel(
      name: _nameController.text.trim(),
      description: _descController.text.trim().isNotEmpty
          ? _descController.text.trim()
          : null,
      parentId: _selectedParentId,
      iconName: 'category',
      createdAt: now,
      updatedAt: now,
    );
    final success = await provider.addCategory(cat);
    if (!mounted) return;
    if (success) {
      Navigator.pop(context);
    } else {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
            content: Text(provider.errorMessage ?? 'Failed to add category'),
            backgroundColor: AppColors.danger),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final parentCategories =
        Provider.of<CategoryProvider>(context).parentCategories;

    return AlertDialog(
      title: const Text('Quick Add Category'),
      content: SizedBox(
        width: 360,
        child: Form(
          key: _formKey,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextFormField(
                controller: _nameController,
                decoration: const InputDecoration(labelText: 'Category Name *'),
                autofocus: true,
                validator: (v) =>
                    v == null || v.trim().isEmpty ? 'Enter name' : null,
              ),
              const SizedBox(height: 12),
              DropdownButtonFormField<int?>(
                initialValue: _selectedParentId,
                decoration: const InputDecoration(
                    labelText: 'Parent Category (Optional)'),
                items: [
                  const DropdownMenuItem<int?>(
                      value: null, child: Text('None (Root Category)')),
                  ...parentCategories.map((c) =>
                      DropdownMenuItem<int?>(value: c.id, child: Text(c.name))),
                ],
                onChanged: (val) => setState(() => _selectedParentId = val),
              ),
              const SizedBox(height: 12),
              TextFormField(
                controller: _descController,
                decoration: const InputDecoration(labelText: 'Description'),
              ),
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Cancel')),
        ElevatedButton(onPressed: _save, child: const Text('Add Category')),
      ],
    );
  }
}
