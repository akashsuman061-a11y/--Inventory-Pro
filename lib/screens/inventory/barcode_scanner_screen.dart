import 'dart:io';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:mobile_scanner/mobile_scanner.dart';
import 'package:provider/provider.dart';
import '../../core/constants/app_colors.dart';
import '../../core/utils/formatters.dart';
import '../../models/category_model.dart';
import '../../models/product_model.dart';
import '../../providers/auth_provider.dart';
import '../../providers/category_provider.dart';
import '../../providers/inventory_provider.dart';
import '../../providers/product_provider.dart';
import '../../providers/sale_provider.dart';
import '../../providers/settings_provider.dart';
import '../../services/barcode_lookup_service.dart';
import '../products/products_screen.dart';

class ScanHistoryItem {
  final String barcode;
  final String? productName;
  final DateTime timestamp;
  final bool found;
  final String mode;

  ScanHistoryItem({
    required this.barcode,
    this.productName,
    required this.timestamp,
    required this.found,
    this.mode = 'general',
  });
}

/// What the scanner overlay is currently showing (purely visual).
enum _ScanPhase { idle, detected, searching, success, notFound }

const Color _kSuccess = Color(0xFF22C55E);
const Color _kWarn = Color(0xFFF59E0B);
const Color _kSearch = Color(0xFF818CF8);

class BarcodeScannerScreen extends StatefulWidget {
  final String mode; // 'general', 'pos', 'purchase', 'inventory', 'add_product'

  const BarcodeScannerScreen({super.key, this.mode = 'general'});

  @override
  State<BarcodeScannerScreen> createState() => _BarcodeScannerScreenState();
}

class _BarcodeScannerScreenState extends State<BarcodeScannerScreen> with TickerProviderStateMixin {
  late final MobileScannerController _controller;
  late final AnimationController _animationController; // laser sweep
  late final AnimationController _detect; // flash + frame snap on detection
  late final AnimationController _result; // check / "!" badge
  final TextEditingController _manualSearchController = TextEditingController();

  bool _isProcessingScan = false;
  bool _isPaused = false;
  bool _isTorchOn = false;
  String? _lastScannedBarcode;

  // Same code held in front of the camera counts only once.
  String? _seenCode;
  DateTime _seenAt = DateTime(0);
  static const _repeatGap = Duration(seconds: 2);
  final List<ScanHistoryItem> _scanHistory = [];

  // visual state
  _ScanPhase _phase = _ScanPhase.idle;
  double _zoom = 0.0;

  @override
  void initState() {
    super.initState();
    _controller = MobileScannerController(
      facing: CameraFacing.back,
      torchEnabled: false,
      detectionSpeed: DetectionSpeed.normal,
    );

    _animationController = AnimationController(
      vsync: this,
      duration: const Duration(seconds: 2),
    )..repeat(reverse: true);

    _detect = AnimationController(vsync: this, duration: const Duration(milliseconds: 420));
    _result = AnimationController(vsync: this, duration: const Duration(milliseconds: 1000));
  }

  @override
  void dispose() {
    _animationController.dispose();
    _detect.dispose();
    _result.dispose();
    _manualSearchController.dispose();
    _controller.dispose();
    super.dispose();
  }

  void _resetScanState() {
    if (!mounted) return;
    setState(() {
      _isProcessingScan = false;
      _phase = _ScanPhase.idle;
    });
  }

  /// Plays the Paytm-style result animation, then waits for it to be seen.
  Future<void> _playResult(_ScanPhase phase) async {
    if (!mounted) return;
    setState(() => _phase = phase);
    _result.forward(from: 0);
    if (phase == _ScanPhase.success) {
      HapticFeedback.heavyImpact();
      SystemSound.play(SystemSoundType.click);
    } else {
      HapticFeedback.vibrate();
    }
    await Future<void>.delayed(const Duration(milliseconds: 780));
  }

  int _resolveCategoryId(BuildContext context, String? externalCategory) {
    final categories = Provider.of<CategoryProvider>(context, listen: false).categories;
    if (categories.isEmpty) return 1;

    final normalized = (externalCategory ?? '').trim().toLowerCase();
    if (normalized.isNotEmpty) {
      for (final CategoryModel cat in categories) {
        final catName = cat.name.trim().toLowerCase();
        if (catName == normalized || normalized.contains(catName) || catName.contains(normalized)) {
          return cat.id ?? 1;
        }
      }
    }

    return categories.first.id ?? 1;
  }

  Future<void> _handleBarcodeLookup(String rawCode) async {
    final String code = rawCode.trim();
    if (code.isEmpty) return;
    if (_isProcessingScan) return;

    setState(() {
      _isProcessingScan = true;
      _lastScannedBarcode = code;
      _phase = _ScanPhase.detected;
    });

    // "Got it" feedback: flash + frame snap + haptic + click.
    _detect.forward(from: 0);
    HapticFeedback.mediumImpact();
    SystemSound.play(SystemSoundType.click);

    debugPrint(
      '[MobileScanner] Processing Barcode Lookup: "$code" (Mode: ${widget.mode})',
    );

    if (widget.mode == 'add_product') {
      await _playResult(_ScanPhase.success);
      if (mounted) {
        Navigator.pop(context, code);
      }
      return;
    }

    try {
      if (mounted) setState(() => _phase = _ScanPhase.searching);

      final productProvider = Provider.of<ProductProvider>(context, listen: false);
      final product = await productProvider.getProductByBarcode(code);
      if (!mounted) return;

      if (product != null) {
        setState(() {
          _scanHistory.insert(
            0,
            ScanHistoryItem(
              barcode: code,
              productName: product.name,
              timestamp: DateTime.now(),
              found: true,
              mode: widget.mode,
            ),
          );
        });

        await _playResult(_ScanPhase.success);
        if (!mounted) return;

        if (widget.mode == 'pos') {
          final saleProvider = Provider.of<SaleProvider>(context, listen: false);
          final messenger = ScaffoldMessenger.of(context);
          if (product.isOutOfStock) {
            messenger.showSnackBar(
              SnackBar(
                content: Text(
                  'Out of Stock: "${product.name}" is unavailable!',
                ),
                backgroundColor: AppColors.danger,
              ),
            );
          } else {
            saleProvider.addToCart(product);
            messenger.showSnackBar(
              SnackBar(
                content: Text('Added "${product.name}" to POS cart!'),
                backgroundColor: AppColors.success,
                duration: const Duration(seconds: 1),
              ),
            );
          }
          _resetScanState();
        } else {
          await _showProductFoundSheet(product);
          _resetScanState();
        }
        return;
      }

      final messenger = ScaffoldMessenger.of(context);
      messenger.showSnackBar(
        SnackBar(
          content: Text('Searching online databases for $code...'),
          duration: const Duration(seconds: 1),
        ),
      );

      final onlineResult = await BarcodeLookupService.lookupBarcode(code);
      if (!mounted) return;

      if (onlineResult != null && onlineResult.isValid) {
        setState(() {
          _scanHistory.insert(
            0,
            ScanHistoryItem(
              barcode: code,
              productName: onlineResult.name,
              timestamp: DateTime.now(),
              found: true,
              mode: widget.mode,
            ),
          );
        });
        await _playResult(_ScanPhase.success);
        if (!mounted) return;
        await _showOnlineProductFoundDialog(onlineResult);
      } else {
        setState(() {
          _scanHistory.insert(
            0,
            ScanHistoryItem(
              barcode: code,
              productName: null,
              timestamp: DateTime.now(),
              found: false,
              mode: widget.mode,
            ),
          );
        });
        await _playResult(_ScanPhase.notFound);
        if (!mounted) return;
        await _showProductNotFoundDialog(code);
      }
    } catch (e) {
      debugPrint('[MobileScanner] Lookup error for "$code": $e');
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Could not process barcode "$code". Try again.'),
            backgroundColor: AppColors.danger,
          ),
        );
      }
    } finally {
      if (mounted) {
        Future<void>.delayed(const Duration(milliseconds: 600), () {
          if (mounted) {
            setState(() {
              _isProcessingScan = false;
              _phase = _ScanPhase.idle;
            });
          }
        });
      }
    }
  }

  void _onDetectBarcode(BarcodeCapture capture) {
    if (_isPaused) return;

    final barcodes = capture.barcodes;
    if (barcodes.isEmpty) return;

    for (final barcode in barcodes) {
      final String? rawCode = barcode.rawValue ?? barcode.displayValue;
      if (rawCode != null && rawCode.trim().isNotEmpty) {
        final code = rawCode.trim();
        final now = DateTime.now();
        final repeat = code == _seenCode && now.difference(_seenAt) < _repeatGap;
        _seenCode = code;
        _seenAt = now;
        // Ignore scans while a dialog or sheet is covering the scanner.
        final covered = !(ModalRoute.of(context)?.isCurrent ?? true);
        if (!repeat && !covered && !_isProcessingScan) _handleBarcodeLookup(code);
        break;
      }
    }
  }

  // ───────────────────────────── shared UI helpers ─────────────────────────────

  Widget _buildProductAvatar(ProductModel product) {
    final imagePath = product.imagePath;
    if (imagePath != null && imagePath.isNotEmpty) {
      if (imagePath.startsWith('http://') || imagePath.startsWith('https://')) {
        return ClipRRect(
          borderRadius: BorderRadius.circular(12),
          child: Image.network(
            imagePath,
            fit: BoxFit.cover,
            errorBuilder: (_, __, ___) => const Icon(
              Icons.inventory_2,
              color: AppColors.primary,
              size: 30,
            ),
          ),
        );
      }
      final file = File(imagePath);
      if (file.existsSync()) {
        return ClipRRect(
          borderRadius: BorderRadius.circular(12),
          child: Image.file(
            file,
            fit: BoxFit.cover,
            errorBuilder: (_, __, ___) => const Icon(
              Icons.inventory_2,
              color: AppColors.primary,
              size: 30,
            ),
          ),
        );
      }
    }
    return const Icon(Icons.inventory_2, color: AppColors.primary, size: 30);
  }

  Widget _infoTile(String label, String value, {Color? color}) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: (color ?? AppColors.primary).withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: (color ?? AppColors.primary).withValues(alpha: 0.2)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(label, style: const TextStyle(fontSize: 11, color: Colors.grey)),
          const SizedBox(height: 2),
          Text(
            value,
            style: TextStyle(fontSize: 14.5, fontWeight: FontWeight.w800, color: color),
            overflow: TextOverflow.ellipsis,
          ),
        ],
      ),
    );
  }

  Widget _dialogHeader(IconData icon, String title, Color color) {
    return Row(
      children: [
        Container(
          padding: const EdgeInsets.all(9),
          decoration: BoxDecoration(color: color.withValues(alpha: 0.13), borderRadius: BorderRadius.circular(12)),
          child: Icon(icon, color: color, size: 22),
        ),
        const SizedBox(width: 12),
        Expanded(child: Text(title, style: const TextStyle(fontWeight: FontWeight.w800))),
      ],
    );
  }

  // ───────────────────────────── result sheets / dialogs ─────────────────────────────

  Future<void> _showProductFoundSheet(ProductModel product) async {
    final symbol = Provider.of<SettingsProvider>(context, listen: false).currencySymbol;
    final stockColor = product.isOutOfStock ? AppColors.danger : (product.isLowStock ? AppColors.warning : AppColors.success);

    await showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (ctx) {
        return SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(22, 0, 22, 22),
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                    decoration: BoxDecoration(color: _kSuccess.withValues(alpha: 0.12), borderRadius: BorderRadius.circular(20)),
                    child: const Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(Icons.check_circle_rounded, color: _kSuccess, size: 16),
                        SizedBox(width: 6),
                        Text('Product found in your inventory', style: TextStyle(color: _kSuccess, fontWeight: FontWeight.w800, fontSize: 12)),
                      ],
                    ),
                  ),
                  const SizedBox(height: 14),
                  Row(
                    children: [
                      Container(
                        width: 66,
                        height: 66,
                        decoration: BoxDecoration(
                          color: AppColors.primary.withValues(alpha: 0.1),
                          borderRadius: BorderRadius.circular(16),
                        ),
                        child: _buildProductAvatar(product),
                      ),
                      const SizedBox(width: 16),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              product.name,
                              style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800),
                            ),
                            Text(
                              'Category: ${product.categoryName ?? "General"}',
                              style: const TextStyle(color: Colors.grey, fontSize: 13),
                            ),
                            if (product.brand != null && product.brand!.isNotEmpty)
                              Text(
                                'Brand: ${product.brand}',
                                style: const TextStyle(color: AppColors.primary, fontWeight: FontWeight.bold, fontSize: 12),
                              ),
                          ],
                        ),
                      ),
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                        decoration: BoxDecoration(color: stockColor.withValues(alpha: 0.13), borderRadius: BorderRadius.circular(20)),
                        child: Text(
                          '${Formatters.number(product.currentStock)} ${product.unit}',
                          style: TextStyle(color: stockColor, fontWeight: FontWeight.w800, fontSize: 12.5),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 18),
                  Row(
                    children: [
                      Expanded(child: _infoTile('Scanned Barcode', product.barcode ?? 'N/A')),
                      const SizedBox(width: 10),
                      Expanded(child: _infoTile('SKU', product.sku)),
                    ],
                  ),
                  const SizedBox(height: 10),
                  Row(
                    children: [
                      Expanded(child: _infoTile('Selling Price', Formatters.currency(product.sellingPrice, symbol: symbol), color: AppColors.success)),
                      const SizedBox(width: 10),
                      Expanded(child: _infoTile('Wholesale Price', Formatters.currency(product.wholesalePrice, symbol: symbol))),
                      const SizedBox(width: 10),
                      Expanded(child: _infoTile('Available Stock', '${Formatters.number(product.currentStock)} ${product.unit}', color: stockColor)),
                    ],
                  ),
                  const SizedBox(height: 20),
                  Row(
                    children: [
                      Expanded(
                        child: ElevatedButton.icon(
                          style: ElevatedButton.styleFrom(
                            padding: const EdgeInsets.symmetric(vertical: 14),
                            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                          ),
                          icon: const Icon(Icons.shopping_cart),
                          label: const Text('Add to POS Cart'),
                          onPressed: () {
                            Navigator.pop(ctx);
                            if (!mounted) return;
                            Provider.of<SaleProvider>(
                              context,
                              listen: false,
                            ).addToCart(product);
                            ScaffoldMessenger.of(context).showSnackBar(
                              SnackBar(
                                content: Text(
                                  'Added "${product.name}" to POS cart!',
                                ),
                                backgroundColor: AppColors.success,
                              ),
                            );
                          },
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: OutlinedButton.icon(
                          style: OutlinedButton.styleFrom(
                            padding: const EdgeInsets.symmetric(vertical: 14),
                            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                          ),
                          icon: const Icon(Icons.swap_vert),
                          label: const Text('Adjust Stock'),
                          onPressed: () {
                            Navigator.pop(ctx);
                            if (!mounted) return;
                            _showStockAdjustmentDialog(product);
                          },
                        ),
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
  }

  void _showStockAdjustmentDialog(ProductModel product) {
    final qtyController = TextEditingController(text: '1');
    String type = 'Stock In';

    showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (context, setDialogState) => AlertDialog(
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
          title: _dialogHeader(Icons.swap_vert_rounded, 'Adjust Stock: ${product.name}', AppColors.primary),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              SizedBox(
                width: double.infinity,
                child: SegmentedButton<String>(
                  showSelectedIcon: false,
                  segments: const [
                    ButtonSegment(value: 'Stock In', icon: Icon(Icons.add_circle_outline, size: 18), label: Text('Stock In (+)')),
                    ButtonSegment(value: 'Stock Out', icon: Icon(Icons.remove_circle_outline, size: 18), label: Text('Stock Out (-)')),
                  ],
                  selected: {type},
                  onSelectionChanged: (s) => setDialogState(() => type = s.first),
                ),
              ),
              const SizedBox(height: 14),
              TextField(
                controller: qtyController,
                keyboardType: const TextInputType.numberWithOptions(decimal: true),
                decoration: InputDecoration(
                  labelText: 'Quantity',
                  prefixIcon: const Icon(Icons.numbers),
                  border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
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
                final qty = double.tryParse(qtyController.text.trim());
                final messenger = ScaffoldMessenger.of(context);
                if (qty == null || qty <= 0) {
                  messenger.showSnackBar(
                    const SnackBar(
                      content: Text('Please enter a valid quantity greater than 0'),
                      backgroundColor: AppColors.danger,
                    ),
                  );
                  return;
                }

                final auth = Provider.of<AuthProvider>(context, listen: false);
                final invProvider = Provider.of<InventoryProvider>(context, listen: false);
                final productProvider = Provider.of<ProductProvider>(context, listen: false);

                final success = await invProvider.addAdjustment(
                  productId: product.id!,
                  type: type,
                  quantity: qty,
                  notes: 'Scanned via Barcode Scanner',
                  userId: auth.currentUser?.id ?? 1,
                );

                if (!ctx.mounted) return;
                if (success) {
                  await productProvider.loadProducts();
                  if (ctx.mounted) Navigator.pop(ctx);
                  messenger.showSnackBar(
                    const SnackBar(
                      content: Text('Stock adjusted successfully'),
                      backgroundColor: AppColors.success,
                    ),
                  );
                } else {
                  messenger.showSnackBar(
                    SnackBar(
                      content: Text(
                        invProvider.errorMessage ?? 'Failed to adjust stock',
                      ),
                      backgroundColor: AppColors.danger,
                    ),
                  );
                }
              },
              child: const Text('Save Adjustment'),
            ),
          ],
        ),
      ),
    ).whenComplete(() => qtyController.dispose());
  }

  Future<void> _showOnlineProductFoundDialog(OnlineProductResult result) async {
    await showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(22)),
        title: _dialogHeader(Icons.cloud_done_rounded, 'Product Found Online', _kSuccess),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (result.imageUrl != null && result.imageUrl!.isNotEmpty)
                Center(
                  child: Container(
                    height: 96,
                    width: 96,
                    margin: const EdgeInsets.only(bottom: 14),
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(16),
                      color: Colors.grey.shade100,
                    ),
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(16),
                      child: Image.network(
                        result.imageUrl!,
                        fit: BoxFit.cover,
                        errorBuilder: (_, __, ___) => const Icon(
                          Icons.image_not_supported,
                          color: Colors.grey,
                        ),
                      ),
                    ),
                  ),
                ),
              Text(
                result.name ?? 'Unknown Product',
                style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 17),
              ),
              const SizedBox(height: 4),
              if (result.brand != null && result.brand!.isNotEmpty)
                Text(
                  'Brand: ${result.brand}',
                  style: const TextStyle(
                    color: AppColors.primary,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              Text(
                'Category: ${result.category ?? "General"}',
                style: const TextStyle(color: Colors.grey, fontSize: 13),
              ),
              const SizedBox(height: 10),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                decoration: BoxDecoration(color: AppColors.primary.withValues(alpha: 0.08), borderRadius: BorderRadius.circular(20)),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Icon(Icons.storage_rounded, size: 13, color: AppColors.primary),
                    const SizedBox(width: 6),
                    Text('Source: ${result.source}', style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w700, color: AppColors.primary)),
                  ],
                ),
              ),
              const SizedBox(height: 14),
              const Text(
                'Would you like to register this product in StockMaster Pro with auto-filled details?',
                style: TextStyle(fontSize: 13),
              ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Cancel'),
          ),
          ElevatedButton.icon(
            icon: const Icon(Icons.add),
            label: const Text('Register & Auto-Fill'),
            onPressed: () async {
              final categoryProvider = Provider.of<CategoryProvider>(context, listen: false);
              final mappedCategoryId = await categoryProvider.resolveOrCreateCategory(result.category);
              if (!ctx.mounted) return;
              Navigator.pop(ctx);
              if (!mounted) return;
              showDialog(
                context: context,
                barrierDismissible: false,
                builder: (dialogContext) => ProductFormDialog(
                  product: ProductModel(
                    name: result.name ?? '',
                    sku: 'SKU-${DateTime.now().millisecondsSinceEpoch.toString().substring(7)}',
                    barcode: result.barcode,
                    brand: result.brand,
                    description: result.description,
                    unit: result.unit ?? 'pcs',
                    imagePath: result.imageUrl,
                    categoryId: mappedCategoryId,
                    purchasePrice: 0.0,
                    sellingPrice: 0.0,
                    currentStock: 0,
                    minStock: 5,
                    createdAt: DateTime.now().toIso8601String(),
                    updatedAt: DateTime.now().toIso8601String(),
                  ),
                ),
              );
            },
          ),
        ],
      ),
    );
  }

  Future<void> _showProductNotFoundDialog(String barcode) async {
    await showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(22)),
        title: _dialogHeader(Icons.search_off_rounded, 'Product Not Found', _kWarn),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: AppColors.warningBg,
                borderRadius: BorderRadius.circular(12),
              ),
              child: Row(
                children: [
                  const Icon(Icons.qr_code, color: AppColors.warning),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      'Scanned Barcode: $barcode',
                      style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 15),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 12),
            const Text(
              'No matching product was found in your local SQLite database or online lookup. Would you like to register a new product with this barcode?',
              style: TextStyle(color: Colors.grey, fontSize: 13),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Cancel'),
          ),
          ElevatedButton.icon(
            icon: const Icon(Icons.add),
            label: const Text('Register New Product'),
            onPressed: () {
              final defaultCategoryId = _resolveCategoryId(context, null);
              Navigator.pop(ctx);
              if (!mounted) return;
              showDialog(
                context: context,
                barrierDismissible: false,
                builder: (dialogContext) => ProductFormDialog(
                  product: ProductModel(
                    name: '',
                    sku: 'SKU-${DateTime.now().millisecondsSinceEpoch.toString().substring(7)}',
                    barcode: barcode,
                    categoryId: defaultCategoryId,
                    purchasePrice: 0.0,
                    sellingPrice: 0.0,
                    currentStock: 0,
                    minStock: 5,
                    createdAt: DateTime.now().toIso8601String(),
                    updatedAt: DateTime.now().toIso8601String(),
                  ),
                ),
              );
            },
          ),
        ],
      ),
    );
  }

  void _showHistorySheet() {
    showModalBottomSheet(
      context: context,
      showDragHandle: true,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(24))),
      builder: (ctx) => SizedBox(
        height: MediaQuery.of(ctx).size.height * 0.6,
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 0, 12, 8),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  const Text(
                    'Scan History Log',
                    style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800),
                  ),
                  TextButton.icon(
                    icon: const Icon(Icons.delete_sweep_outlined, size: 18),
                    onPressed: () {
                      setState(() => _scanHistory.clear());
                      Navigator.pop(ctx);
                    },
                    label: const Text('Clear'),
                  ),
                ],
              ),
            ),
            const Divider(height: 1),
            Expanded(
              child: _scanHistory.isEmpty
                  ? const Center(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(Icons.history_toggle_off, size: 44, color: Colors.grey),
                    SizedBox(height: 8),
                    Text('No scan history recorded in this session.'),
                  ],
                ),
              )
                  : ListView.separated(
                itemCount: _scanHistory.length,
                separatorBuilder: (context, index) => const Divider(height: 1),
                itemBuilder: (context, index) {
                  final item = _scanHistory[index];
                  final c = item.found ? AppColors.success : AppColors.warning;
                  return ListTile(
                    leading: Container(
                      padding: const EdgeInsets.all(8),
                      decoration: BoxDecoration(color: c.withValues(alpha: 0.13), shape: BoxShape.circle),
                      child: Icon(item.found ? Icons.check_circle : Icons.error_outline, color: c, size: 20),
                    ),
                    title: Text(item.productName ?? 'Product Not Found', style: const TextStyle(fontWeight: FontWeight.w700)),
                    subtitle: Text('Barcode: ${item.barcode} | Mode: ${item.mode}'),
                    trailing: Text(
                      Formatters.dateTime(item.timestamp),
                      style: const TextStyle(fontSize: 11, color: Colors.grey),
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

  Future<void> _showQuickSelectProductSheet() async {
    final productProvider = Provider.of<ProductProvider>(context, listen: false);
    await productProvider.loadProducts();
    if (!mounted) return;

    String query = '';
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(24))),
      builder: (ctx) => StatefulBuilder(
        builder: (context, setSheetState) {
          final all = productProvider.products;
          final q = query.trim().toLowerCase();
          final shown = q.isEmpty
              ? all
              : all.where((p) => p.name.toLowerCase().contains(q) || p.sku.toLowerCase().contains(q) || (p.barcode ?? '').contains(q)).toList();

          return Padding(
            padding: EdgeInsets.only(bottom: MediaQuery.of(ctx).viewInsets.bottom),
            child: SizedBox(
              height: MediaQuery.of(ctx).size.height * 0.7,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text('Select Product (Scanner Simulation)', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800)),
                    const SizedBox(height: 10),
                    TextField(
                      decoration: InputDecoration(
                        hintText: 'Search name, SKU or barcode...',
                        prefixIcon: const Icon(Icons.search),
                        isDense: true,
                        border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
                      ),
                      onChanged: (v) => setSheetState(() => query = v),
                    ),
                    const SizedBox(height: 8),
                    Expanded(
                      child: shown.isEmpty
                          ? const Center(child: Text('No products available.'))
                          : ListView.builder(
                        itemCount: shown.length,
                        itemBuilder: (context, index) {
                          final p = shown[index];
                          return ListTile(
                            leading: SizedBox(width: 44, height: 44, child: _buildProductAvatar(p)),
                            title: Text(p.name, style: const TextStyle(fontWeight: FontWeight.bold)),
                            subtitle: Text('SKU: ${p.sku} | Stock: ${Formatters.number(p.currentStock)}'),
                            trailing: const Icon(Icons.chevron_right),
                            onTap: () {
                              Navigator.pop(ctx);
                              final code = (p.barcode != null && p.barcode!.trim().isNotEmpty) ? p.barcode! : p.sku;
                              _handleBarcodeLookup(code);
                            },
                          );
                        },
                      ),
                    ),
                  ],
                ),
              ),
            ),
          );
        },
      ),
    );
  }

  Future<void> _toggleTorch() async {
    try {
      await _controller.toggleTorch();
      if (mounted) {
        setState(() => _isTorchOn = !_isTorchOn);
      }
    } catch (e) {
      debugPrint('[MobileScanner] Torch toggle failed: $e');
    }
  }

  Future<void> _setZoom(double v) async {
    setState(() => _zoom = v);
    try {
      await _controller.setZoomScale(v);
    } catch (e) {
      debugPrint('[MobileScanner] Zoom failed: $e');
    }
  }

  // ───────────────────────────── scanner visuals ─────────────────────────────

  String get _modeLabel => switch (widget.mode) {
    'pos' => 'POS Billing',
    'purchase' => 'Purchase',
    'inventory' => 'Inventory',
    'add_product' => 'Add Product',
    _ => 'General',
  };

  Color get _frameColor {
    if (_isPaused) return Colors.white54;
    switch (_phase) {
      case _ScanPhase.idle:
        return Colors.white;
      case _ScanPhase.detected:
      case _ScanPhase.searching:
        return _kSearch;
      case _ScanPhase.success:
        return _kSuccess;
      case _ScanPhase.notFound:
        return _kWarn;
    }
  }

  String get _hint {
    if (_isPaused) return 'Scanner paused - tap play to resume';
    switch (_phase) {
      case _ScanPhase.idle:
        return 'Point camera at product barcode or QR code';
      case _ScanPhase.detected:
        return 'Got it!';
      case _ScanPhase.searching:
        return 'Looking up product...';
      case _ScanPhase.success:
        return 'Scan successful';
      case _ScanPhase.notFound:
        return 'Product not found';
    }
  }

  Widget _glass({required Widget child, EdgeInsets padding = const EdgeInsets.symmetric(horizontal: 14, vertical: 10), double radius = 18}) {
    return Container(
      padding: padding,
      decoration: BoxDecoration(
        color: Colors.black.withValues(alpha: 0.55),
        borderRadius: BorderRadius.circular(radius),
        border: Border.all(color: Colors.white.withValues(alpha: 0.12)),
      ),
      child: child,
    );
  }

  Widget _buildLastScanChip() {
    if (_lastScannedBarcode == null) return const SizedBox.shrink();
    final last = _scanHistory.isNotEmpty && _scanHistory.first.barcode == _lastScannedBarcode ? _scanHistory.first : null;
    final found = last?.found;
    final color = found == null ? _kSearch : (found ? _kSuccess : _kWarn);
    return Padding(
      padding: const EdgeInsets.only(top: 8),
      child: _glass(
        padding: const EdgeInsets.fromLTRB(12, 8, 8, 8),
        radius: 16,
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(found == null ? Icons.qr_code : (found ? Icons.check_circle : Icons.error_outline), color: color, size: 20),
            const SizedBox(width: 8),
            Flexible(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    'Barcode: $_lastScannedBarcode',
                    style: const TextStyle(color: Colors.white70, fontSize: 11, fontFamily: 'monospace'),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    last?.productName != null ? 'Product: ${last!.productName}' : 'Status: Searching database...',
                    style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 13),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ],
              ),
            ),
            IconButton(
              visualDensity: VisualDensity.compact,
              icon: const Icon(Icons.close, color: Colors.white70, size: 18),
              onPressed: () => setState(() => _lastScannedBarcode = null),
            ),
          ],
        ),
      ),
    );
  }

  Widget _roundButton(IconData icon, String label, VoidCallback onTap, {bool active = false}) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        IconButton.filled(
          tooltip: label,
          iconSize: 26,
          padding: const EdgeInsets.all(13),
          style: IconButton.styleFrom(
            backgroundColor: active ? const Color(0xFFFDE047) : Colors.white.withValues(alpha: 0.14),
            foregroundColor: active ? Colors.black : Colors.white,
          ),
          icon: Icon(icon),
          onPressed: onTap,
        ),
        Text(label, style: const TextStyle(color: Colors.white70, fontSize: 11)),
      ],
    );
  }

  Widget _buildDock(BuildContext context) {
    final bottomInset = MediaQuery.of(context).viewInsets.bottom;
    return Positioned(
      left: 14,
      right: 14,
      bottom: math.max(bottomInset, 0) + 14,
      child: SafeArea(
        top: false,
        child: _glass(
          radius: 22,
          padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (bottomInset == 0) ...[
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                  children: [
                    _roundButton(_isTorchOn ? Icons.flash_on : Icons.flash_off, 'Torch', _toggleTorch, active: _isTorchOn),
                    _roundButton(_isPaused ? Icons.play_arrow_rounded : Icons.pause_rounded, _isPaused ? 'Resume' : 'Pause',
                            () => setState(() => _isPaused = !_isPaused), active: _isPaused),
                    _roundButton(Icons.cameraswitch_rounded, 'Flip', () => _controller.switchCamera()),
                  ],
                ),
                const SizedBox(height: 8),
              ],
              Row(
                children: [
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                    decoration: BoxDecoration(color: AppColors.primary.withValues(alpha: 0.85), borderRadius: BorderRadius.circular(20)),
                    child: Text(_modeLabel.toUpperCase(), style: const TextStyle(color: Colors.white, fontSize: 10.5, fontWeight: FontWeight.w800, letterSpacing: 0.8)),
                  ),
                  const SizedBox(width: 10),
                  const Icon(Icons.zoom_out, color: Colors.white70, size: 18),
                  Expanded(
                    child: SliderTheme(
                      data: SliderTheme.of(context).copyWith(
                        trackHeight: 3,
                        activeTrackColor: Colors.white,
                        inactiveTrackColor: Colors.white24,
                        thumbColor: Colors.white,
                        overlayShape: SliderComponentShape.noOverlay,
                      ),
                      child: Slider(value: _zoom, onChanged: _setZoom),
                    ),
                  ),
                  const Icon(Icons.zoom_in, color: Colors.white70, size: 18),
                ],
              ),
              const SizedBox(height: 6),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 12),
                decoration: BoxDecoration(color: Colors.white.withValues(alpha: 0.10), borderRadius: BorderRadius.circular(14)),
                child: Row(
                  children: [
                    const Icon(Icons.keyboard_alt_outlined, color: Colors.white70, size: 20),
                    const SizedBox(width: 8),
                    Expanded(
                      child: TextField(
                        controller: _manualSearchController,
                        style: const TextStyle(color: Colors.white),
                        cursorColor: Colors.white,
                        decoration: const InputDecoration(
                          hintText: 'Manual Barcode Entry / Paste Code...',
                          hintStyle: TextStyle(color: Colors.white54, fontSize: 13.5),
                          border: InputBorder.none,
                          enabledBorder: InputBorder.none,
                          focusedBorder: InputBorder.none,
                          filled: false,
                        ),
                        onSubmitted: (val) => _handleBarcodeLookup(val),
                      ),
                    ),
                    IconButton(
                      icon: const Icon(Icons.arrow_forward_rounded, color: Colors.white),
                      onPressed: () => _handleBarcodeLookup(_manualSearchController.text),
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

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.black,
      extendBodyBehindAppBar: true,
      resizeToAvoidBottomInset: false,
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        elevation: 0,
        scrolledUnderElevation: 0,
        foregroundColor: Colors.white,
        iconTheme: const IconThemeData(color: Colors.white),
        flexibleSpace: Container(
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: [Colors.black.withValues(alpha: 0.75), Colors.transparent],
            ),
          ),
        ),
        title: Text('Scan Barcode', style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700, color: Colors.white)),
        actions: [
          IconButton(
            icon: const Icon(Icons.list_alt),
            tooltip: 'Select Product Manually',
            onPressed: _showQuickSelectProductSheet,
          ),
          IconButton(
            icon: Badge(
              label: Text('${_scanHistory.length}'),
              isLabelVisible: _scanHistory.isNotEmpty,
              child: const Icon(Icons.history),
            ),
            tooltip: 'Scan History',
            onPressed: _showHistorySheet,
          ),
        ],
      ),
      body: LayoutBuilder(builder: (context, c) {
        final w = c.maxWidth;
        final h = c.maxHeight;
        final fw = math.min(math.min(w * 0.78, 320.0), h * 0.38);
        final fh = fw * 0.82;
        final center = Offset(w / 2, h * 0.36);
        final hole = Rect.fromCenter(center: center, width: fw, height: fh);

        return Stack(
          children: [
            MobileScanner(
              controller: _controller,
              onDetect: _onDetectBarcode,
              errorBuilder: (context, error, child) {
                return Container(
                  color: const Color(0xFF0B1020),
                  child: Center(
                    child: Padding(
                      padding: const EdgeInsets.all(24.0),
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          const Icon(Icons.no_photography, size: 64, color: AppColors.danger),
                          const SizedBox(height: 16),
                          const Text(
                            'Camera Unavailable or Permission Denied',
                            style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold, color: Colors.white),
                            textAlign: TextAlign.center,
                          ),
                          const SizedBox(height: 8),
                          const Text(
                            'Use the manual barcode search field below to lookup or generate barcodes.',
                            style: TextStyle(color: Colors.white60, fontSize: 13),
                            textAlign: TextAlign.center,
                          ),
                        ],
                      ),
                    ),
                  ),
                );
              },
            ),

            // Dark scrim with a clear "window" around the scan frame
            Positioned.fill(
              child: IgnorePointer(
                child: CustomPaint(painter: _ScrimPainter(hole: hole, radius: 22, color: Colors.black.withValues(alpha: 0.58))),
              ),
            ),

            // Frame: corners, laser, spinner, result badge
            Positioned.fromRect(
              rect: hole,
              child: IgnorePointer(
                child: AnimatedBuilder(
                  animation: Listenable.merge([_animationController, _detect, _result]),
                  builder: (context, _) {
                    final snap = 1 - 0.07 * math.sin(math.pi * _detect.value);
                    final color = _frameColor;
                    final showLaser = !_isPaused && (_phase == _ScanPhase.idle || _phase == _ScanPhase.searching);

                    return Transform.scale(
                      scale: _phase == _ScanPhase.detected || _detect.isAnimating ? snap : 1.0,
                      child: Stack(
                        clipBehavior: Clip.none,
                        children: [
                          Positioned.fill(child: CustomPaint(painter: _CornersPainter(color: color, length: 40, radius: 22, stroke: 5))),
                          if (showLaser) ..._laser(fh, fw, color),
                          if (_isPaused)
                            const Center(child: Icon(Icons.pause_circle_filled_rounded, color: Colors.white70, size: 64)),
                          if (_phase == _ScanPhase.searching)
                            Center(
                              child: _glass(
                                radius: 30,
                                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
                                child: const Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2.4, color: Colors.white)),
                                    SizedBox(width: 10),
                                    Text('Searching...', style: TextStyle(color: Colors.white, fontWeight: FontWeight.w700)),
                                  ],
                                ),
                              ),
                            ),
                          if (_phase == _ScanPhase.success || _phase == _ScanPhase.notFound)
                            Positioned.fill(
                              child: OverflowBox(
                                maxWidth: 260,
                                maxHeight: 260,
                                child: CustomPaint(
                                  size: const Size(260, 260),
                                  painter: _BadgePainter(progress: _result.value, success: _phase == _ScanPhase.success),
                                ),
                              ),
                            ),
                        ],
                      ),
                    );
                  },
                ),
              ),
            ),

            // White flash on detection
            Positioned.fill(
              child: IgnorePointer(
                child: AnimatedBuilder(
                  animation: _detect,
                  builder: (context, _) {
                    final t = _detect.value;
                    final o = _detect.isAnimating ? 0.35 * math.pow(1 - t, 2).toDouble() : 0.0;
                    return Container(color: Colors.white.withValues(alpha: o));
                  },
                ),
              ),
            ),

            // Hint text under the frame
            Positioned(
              left: 24,
              right: 24,
              top: hole.bottom + 18,
              child: IgnorePointer(
                child: AnimatedSwitcher(
                  duration: const Duration(milliseconds: 250),
                  child: Text(
                    _hint,
                    key: ValueKey('$_hint$_isPaused'),
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      color: _phase == _ScanPhase.success ? _kSuccess : (_phase == _ScanPhase.notFound ? _kWarn : Colors.white),
                      fontWeight: FontWeight.w700,
                      fontSize: 14,
                      shadows: const [Shadow(blurRadius: 6, color: Colors.black)],
                    ),
                  ),
                ),
              ),
            ),

            // Last scanned chip (below the app bar)
            Positioned(
              top: MediaQuery.of(context).padding.top + kToolbarHeight + 4,
              left: 16,
              right: 16,
              child: Align(alignment: Alignment.topCenter, child: _buildLastScanChip()),
            ),

            _buildDock(context),
          ],
        );
      }),
    );
  }

  /// Laser sweep: a bright line with a soft trailing glow.
  List<Widget> _laser(double frameH, double frameW, Color color) {
    final t = Curves.easeInOut.transform(_animationController.value);
    final y = t * (frameH - 6);
    final goingDown = _animationController.status == AnimationStatus.forward;
    const glow = 54.0;
    return [
      Positioned(
        top: goingDown ? y - glow + 3 : y,
        left: 12,
        right: 12,
        height: glow,
        child: DecoratedBox(
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: goingDown ? Alignment.topCenter : Alignment.bottomCenter,
              end: goingDown ? Alignment.bottomCenter : Alignment.topCenter,
              colors: [color.withValues(alpha: 0.0), color.withValues(alpha: 0.28)],
            ),
          ),
        ),
      ),
      Positioned(
        top: y,
        left: 10,
        right: 10,
        child: Container(
          height: 3,
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(3),
            gradient: LinearGradient(colors: [color.withValues(alpha: 0), color, color.withValues(alpha: 0)]),
            boxShadow: [BoxShadow(color: color.withValues(alpha: 0.9), blurRadius: 10, spreadRadius: 1)],
          ),
        ),
      ),
    ];
  }
}

// ═════════════════════════════════════════════════════════════════════════════
//  PAINTERS
// ═════════════════════════════════════════════════════════════════════════════

/// Dims everything except a rounded "window" around the scan frame.
class _ScrimPainter extends CustomPainter {
  final Rect hole;
  final double radius;
  final Color color;
  const _ScrimPainter({required this.hole, required this.radius, required this.color});

  @override
  void paint(Canvas canvas, Size size) {
    final full = Path()..addRect(Offset.zero & size);
    final window = Path()..addRRect(RRect.fromRectAndRadius(hole, Radius.circular(radius)));
    canvas.drawPath(Path.combine(PathOperation.difference, full, window), Paint()..color = color);
  }

  @override
  bool shouldRepaint(covariant _ScrimPainter old) => old.hole != hole || old.color != color;
}

/// The four rounded corner brackets of the scan frame.
class _CornersPainter extends CustomPainter {
  final Color color;
  final double length;
  final double radius;
  final double stroke;
  const _CornersPainter({required this.color, required this.length, required this.radius, required this.stroke});

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;
    final r = radius;
    final l = length;

    final path = Path()
    // top-left
      ..moveTo(0, l)
      ..lineTo(0, r)
      ..arcToPoint(Offset(r, 0), radius: Radius.circular(r))
      ..lineTo(l, 0)
    // top-right
      ..moveTo(w - l, 0)
      ..lineTo(w - r, 0)
      ..arcToPoint(Offset(w, r), radius: Radius.circular(r))
      ..lineTo(w, l)
    // bottom-right
      ..moveTo(w, h - l)
      ..lineTo(w, h - r)
      ..arcToPoint(Offset(w - r, h), radius: Radius.circular(r))
      ..lineTo(w - l, h)
    // bottom-left
      ..moveTo(l, h)
      ..lineTo(r, h)
      ..arcToPoint(Offset(0, h - r), radius: Radius.circular(r))
      ..lineTo(0, h - l);

    final glow = Paint()
      ..color = color.withValues(alpha: 0.55)
      ..style = PaintingStyle.stroke
      ..strokeWidth = stroke + 3
      ..strokeCap = StrokeCap.round
      ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 6);
    final line = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = stroke
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;

    canvas.drawPath(path, glow);
    canvas.drawPath(path, line);
  }

  @override
  bool shouldRepaint(covariant _CornersPainter old) => old.color != color;
}

/// Paytm-style result badge: a circle that pops in, a check mark (or "!") that
/// draws itself, ripples, and sparkles.
class _BadgePainter extends CustomPainter {
  final double progress; // 0..1
  final bool success;
  const _BadgePainter({required this.progress, required this.success});

  @override
  void paint(Canvas canvas, Size size) {
    final t = progress;
    final center = Offset(size.width / 2, size.height / 2);
    final base = success ? _kSuccess : _kWarn;

    // Ripples
    for (var k = 0; k < 2; k++) {
      final rt = ((t - 0.15 - k * 0.16) / 0.6).clamp(0.0, 1.0);
      if (rt <= 0 || rt >= 1) continue;
      canvas.drawCircle(
        center,
        44 + rt * 78,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 3
          ..color = base.withValues(alpha: (1 - rt) * 0.55),
      );
    }

    // Circle (elastic pop)
    final pop = Curves.elasticOut.transform(const Interval(0.0, 0.5).transform(t));
    final radius = 44 * pop;
    if (radius > 0) {
      final rect = Rect.fromCircle(center: center, radius: radius);
      canvas.drawCircle(center, radius + 4, Paint()..color = base.withValues(alpha: 0.45)..maskFilter = const MaskFilter.blur(BlurStyle.normal, 14));
      canvas.drawCircle(
        center,
        radius,
        Paint()..shader = LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight, colors: [base, Color.lerp(base, Colors.black, 0.25)!]).createShader(rect),
      );
    }

    // Symbol
    final sp = Curves.easeOut.transform(const Interval(0.32, 0.72).transform(t));
    final stroke = Paint()
      ..color = Colors.white
      ..style = PaintingStyle.stroke
      ..strokeWidth = 7
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;

    if (success) {
      final p1 = center + const Offset(-18, 2);
      final p2 = center + const Offset(-6, 14);
      final p3 = center + const Offset(19, -12);
      final path = Path()..moveTo(p1.dx, p1.dy);
      if (sp <= 0.4) {
        final f = sp / 0.4;
        final q = Offset.lerp(p1, p2, f)!;
        path.lineTo(q.dx, q.dy);
      } else {
        path.lineTo(p2.dx, p2.dy);
        final f = (sp - 0.4) / 0.6;
        final q = Offset.lerp(p2, p3, f)!;
        path.lineTo(q.dx, q.dy);
      }
      if (sp > 0) canvas.drawPath(path, stroke);
    } else {
      final top = center + const Offset(0, -20);
      final mid = center + const Offset(0, 5);
      final q = Offset.lerp(top, mid, (sp / 0.7).clamp(0.0, 1.0))!;
      if (sp > 0) canvas.drawLine(top, q, stroke);
      if (sp > 0.7) {
        canvas.drawCircle(center + const Offset(0, 19), 4.2 * ((sp - 0.7) / 0.3).clamp(0.0, 1.0), Paint()..color = Colors.white);
      }
    }

    // Sparkles (success only)
    if (success) {
      final pt = Curves.easeOut.transform(const Interval(0.25, 0.92).transform(t));
      if (pt > 0 && pt < 1) {
        const n = 12;
        for (var i = 0; i < n; i++) {
          final a = i * 2 * math.pi / n + 0.3;
          final d = 58 + 44 * pt + (i.isEven ? 8 : 0);
          final pos = center + Offset(math.cos(a), math.sin(a)) * d;
          final r = (i.isEven ? 4.0 : 2.8) * (1 - pt);
          canvas.drawCircle(pos, r, Paint()..color = (i % 3 == 0 ? Colors.white : const Color(0xFF86EFAC)).withValues(alpha: 1 - pt));
        }
      }
    }
  }

  @override
  bool shouldRepaint(covariant _BadgePainter old) => old.progress != progress || old.success != success;
}