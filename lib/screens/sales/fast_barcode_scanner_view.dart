import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:mobile_scanner/mobile_scanner.dart';
import 'package:provider/provider.dart';
import '../../core/constants/app_colors.dart';
import '../../core/utils/formatters.dart';
import '../../models/product_model.dart';
import '../../providers/product_provider.dart';
import '../../providers/sale_provider.dart';
import '../../providers/settings_provider.dart';
import 'checkout_dialog.dart';

class FastBarcodeScannerView extends StatefulWidget {
  const FastBarcodeScannerView({super.key});

  @override
  State<FastBarcodeScannerView> createState() => _FastBarcodeScannerViewState();
}

class _FastBarcodeScannerViewState extends State<FastBarcodeScannerView>
    with SingleTickerProviderStateMixin {
  late final MobileScannerController _camera;
  late final AnimationController _laser;
  final _input = TextEditingController();
  final _inputFocus = FocusNode();

  bool _cameraEnabled = true;
  bool _torch = false;
  String _lastCode = '';
  String _lastName = '';
  bool _lastFound = true;
  DateTime _lastTime = DateTime.now().subtract(const Duration(seconds: 10));

  @override
  void initState() {
    super.initState();
    _camera = MobileScannerController(
      detectionSpeed: DetectionSpeed.normal,
      facing: CameraFacing.back,
      torchEnabled: false,
    );
    _laser = AnimationController(vsync: this, duration: const Duration(milliseconds: 1600))
      ..repeat(reverse: true);
  }

  @override
  void dispose() {
    _laser.dispose();
    _camera.dispose();
    _input.dispose();
    _inputFocus.dispose();
    super.dispose();
  }

  void _processCode(String rawCode, {bool fromCamera = false}) {
    final code = rawCode.trim();
    if (code.isEmpty) return;

    final now = DateTime.now();
    final wait = fromCamera ? 1500 : 600;
    if (code == _lastCode && now.difference(_lastTime).inMilliseconds < wait) {
      // Camera: while the same item stays in frame, do not add it again
      if (fromCamera) _lastTime = now;
      return;
    }
    _lastTime = now;

    final match = context.read<ProductProvider>().products.where((p) {
      if (p.isDeleted) return false;
      return p.barcode?.trim().toLowerCase() == code.toLowerCase() ||
          p.sku.trim().toLowerCase() == code.toLowerCase() ||
          p.id.toString() == code;
    }).firstOrNull;

    if (match != null) {
      context.read<SaleProvider>().addToCart(match, qty: 1.0);
      HapticFeedback.mediumImpact();
    } else {
      HapticFeedback.vibrate();
    }

    setState(() {
      _lastCode = code;
      _lastFound = match != null;
      _lastName = match?.name ?? 'Product nahi mila';
    });

    if (!fromCamera) {
      _input.clear();
      _inputFocus.requestFocus();
    }
  }

  String _qty(num q) => q % 1 == 0 ? q.toInt().toString() : q.toString();

  void _editQty(ProductModel product, double current) {
    final controller = TextEditingController(text: _qty(current));
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (ctx) {
        void save() {
          final q = double.tryParse(controller.text.trim());
          if (q != null && q > 0) {
            context.read<SaleProvider>().updateCartQuantity(product.id!, q);
          }
          Navigator.pop(ctx);
        }

        return Padding(
          padding: EdgeInsets.fromLTRB(20, 0, 20, MediaQuery.viewInsetsOf(ctx).bottom + 20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(product.name, style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800)),
              const SizedBox(height: 14),
              TextField(
                controller: controller,
                autofocus: true,
                textAlign: TextAlign.center,
                keyboardType: const TextInputType.numberWithOptions(decimal: true),
                style: const TextStyle(fontSize: 32, fontWeight: FontWeight.w900),
                decoration: InputDecoration(suffixText: product.unit, border: InputBorder.none),
                onSubmitted: (_) => save(),
              ),
              const SizedBox(height: 14),
              FilledButton(onPressed: save, child: const Text('Quantity update karein')),
            ],
          ),
        );
      },
    );
  }

  Widget _thumb(String? imagePath, double size) {
    const fallback = Icon(Icons.inventory_2_rounded, color: AppColors.primary);
    final path = imagePath?.trim() ?? '';
    Widget child = fallback;
    if (path.startsWith('http')) {
      child = Image.network(path, fit: BoxFit.cover, errorBuilder: (_, __, ___) => fallback);
    } else if (path.isNotEmpty && File(path).existsSync()) {
      child = Image.file(File(path), fit: BoxFit.cover);
    }
    return ClipRRect(
      borderRadius: BorderRadius.circular(14),
      child: Container(
        width: size,
        height: size,
        color: AppColors.primary.withValues(alpha: 0.1),
        child: child,
      ),
    );
  }

  Widget _glassButton(IconData icon, VoidCallback onTap, {bool active = false}) {
    return IconButton(
      onPressed: onTap,
      icon: Icon(icon, size: 20, color: active ? Colors.black : Colors.white),
      style: IconButton.styleFrom(backgroundColor: active ? Colors.amber : Colors.black45),
    );
  }

  Widget _scanner() {
    final tone = _lastFound ? AppColors.success : AppColors.warning;
    final still = MediaQuery.disableAnimationsOf(context);

    return Container(
      height: 310,
      clipBehavior: Clip.antiAlias,
      decoration: const BoxDecoration(
        color: Colors.black,
        borderRadius: BorderRadius.vertical(bottom: Radius.circular(36)),
      ),
      child: Stack(
        fit: StackFit.expand,
        children: [
          if (_cameraEnabled) ...[
            MobileScanner(
              controller: _camera,
              onDetect: (capture) {
                for (final barcode in capture.barcodes) {
                  final value = barcode.rawValue;
                  if (value != null && value.isNotEmpty) {
                    _processCode(value, fromCamera: true);
                  }
                }
              },
            ),
            Center(
              child: SizedBox(
                width: 200,
                height: 90,
                child: CustomPaint(
                  painter: _CornerPainter(_lastCode.isEmpty ? Colors.white : tone),
                  child: still
                      ? null
                      : AnimatedBuilder(
                    animation: _laser,
                    builder: (_, __) => Align(
                      alignment: Alignment(0, _laser.value * 1.6 - 0.8),
                      child: Container(
                        height: 2,
                        margin: const EdgeInsets.symmetric(horizontal: 14),
                        decoration: const BoxDecoration(
                          color: AppColors.success,
                          boxShadow: [BoxShadow(color: AppColors.success, blurRadius: 12, spreadRadius: 1)],
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ] else ...[
            Container(
              color: const Color(0xFF0F172A),
              child: Center(
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Icon(Icons.videocam_off_rounded, size: 44, color: Colors.white.withValues(alpha: 0.6)),
                    const SizedBox(height: 8),
                    const Text(
                      'Camera Scanner Off',
                      style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 14),
                    ),
                    const SizedBox(height: 4),
                    const Text(
                      'Tap camera icon above to turn on live scanner',
                      style: TextStyle(color: Colors.white60, fontSize: 11),
                    ),
                    const SizedBox(height: 10),
                    ElevatedButton.icon(
                      style: ElevatedButton.styleFrom(
                        backgroundColor: AppColors.primary,
                        foregroundColor: Colors.white,
                        visualDensity: VisualDensity.compact,
                      ),
                      icon: const Icon(Icons.videocam_rounded, size: 16),
                      label: const Text('Turn On Camera'),
                      onPressed: () {
                        setState(() {
                          _cameraEnabled = true;
                          _camera.start();
                        });
                      },
                    ),
                  ],
                ),
              ),
            ),
          ],
          Positioned(
            top: 8,
            right: 8,
            child: Row(
              children: [
                _glassButton(_cameraEnabled ? Icons.videocam : Icons.videocam_off, () {
                  setState(() {
                    _cameraEnabled = !_cameraEnabled;
                    if (_cameraEnabled) {
                      _camera.start();
                    } else {
                      _camera.stop();
                    }
                  });
                }, active: _cameraEnabled),
                const SizedBox(width: 6),
                _glassButton(_torch ? Icons.flash_on : Icons.flash_off, () {
                  if (_cameraEnabled) {
                    _camera.toggleTorch();
                    setState(() => _torch = !_torch);
                  }
                }, active: _torch),
                const SizedBox(width: 6),
                _glassButton(Icons.cameraswitch_rounded, () {
                  if (_cameraEnabled) {
                    _camera.switchCamera();
                  }
                }),
              ],
            ),
          ),
          if (_lastCode.isNotEmpty)
            Positioned(
              left: 10,
              right: 10,
              bottom: 10,
              child: AnimatedSwitcher(
                duration: const Duration(milliseconds: 250),
                child: Container(
                  key: ValueKey('$_lastCode$_lastTime'),
                  padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                  decoration: BoxDecoration(color: tone, borderRadius: BorderRadius.circular(18)),
                  child: Row(
                    children: [
                      Icon(_lastFound ? Icons.check_circle : Icons.error, color: Colors.white, size: 20),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          '$_lastName  ($_lastCode)',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w700, fontSize: 13),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }

  List<Widget> _catalogRows(List<ProductModel> products, String symbol) {
    if (products.isEmpty) {
      return [const Padding(padding: EdgeInsets.all(24), child: Center(child: Text('No products yet. Add a product first.')))];
    }
    return [
      for (final p in products.take(60))
        ListTile(
          dense: true,
          contentPadding: EdgeInsets.zero,
          leading: _thumb(p.imagePath, 44),
          title: Text(p.name, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 13.5)),
          subtitle: Text('Stock ${p.currentStock} ${p.unit}', style: const TextStyle(fontSize: 11)),
          trailing: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(Formatters.currency(p.sellingPrice, symbol: symbol), style: const TextStyle(fontWeight: FontWeight.w900, color: AppColors.primary)),
              const SizedBox(width: 8),
              const Icon(Icons.add_circle_rounded, color: AppColors.primary),
            ],
          ),
          onTap: () {
            HapticFeedback.selectionClick();
            context.read<SaleProvider>().addToCart(p, qty: 1.0);
          },
        ),
    ];
  }

  Widget _cartRow(SaleProvider sale, dynamic item, String symbol) {
    final p = item.product as ProductModel;
    final scheme = Theme.of(context).colorScheme;
    return Dismissible(
      key: ValueKey(p.id),
      direction: DismissDirection.endToStart,
      onDismissed: (_) => sale.removeFromCart(p.id!),
      background: const Align(alignment: Alignment.centerRight, child: Padding(padding: EdgeInsets.only(right: 8), child: Icon(Icons.delete_rounded, color: AppColors.danger))),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 7),
        child: Row(
          children: [
            _thumb(p.imagePath, 48),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(p.name, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 13.5)),
                  Text('${Formatters.currency(item.netUnitPrice, symbol: symbol)} each', style: const TextStyle(fontSize: 11, color: Colors.grey)),
                ],
              ),
            ),
            Container(
              decoration: BoxDecoration(color: scheme.surfaceContainerHighest, borderRadius: BorderRadius.circular(30)),
              child: Row(
                children: [
                  IconButton(
                    visualDensity: VisualDensity.compact,
                    icon: Icon(item.quantity > 1 ? Icons.remove : Icons.delete_outline, size: 18),
                    onPressed: () => item.quantity > 1 ? sale.updateCartQuantity(p.id!, item.quantity - 1) : sale.removeFromCart(p.id!),
                  ),
                  InkWell(
                    onTap: () => _editQty(p, item.quantity),
                    child: Padding(padding: const EdgeInsets.all(6), child: Text(_qty(item.quantity), style: const TextStyle(fontWeight: FontWeight.w900))),
                  ),
                  IconButton(
                    visualDensity: VisualDensity.compact,
                    icon: const Icon(Icons.add, size: 18),
                    onPressed: () => sale.updateCartQuantity(p.id!, item.quantity + 1),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final sale = context.watch<SaleProvider>();
    final products = context.watch<ProductProvider>().products.where((p) => !p.isDeleted).toList();
    final symbol = context.watch<SettingsProvider>().currencySymbol;
    final scheme = Theme.of(context).colorScheme;
    final cart = sale.cartItems;
    final totalQty = cart.fold<double>(0, (sum, i) => sum + i.quantity);

    return Scaffold(
      body: Stack(
        children: [
          Positioned(top: 0, left: 0, right: 0, child: _scanner()),
          DraggableScrollableSheet(
            initialChildSize: 0.56,
            minChildSize: 0.3,
            maxChildSize: 0.94,
            snap: true,
            builder: (context, controller) => Container(
              decoration: BoxDecoration(
                color: scheme.surface,
                borderRadius: const BorderRadius.vertical(top: Radius.circular(32)),
                boxShadow: [BoxShadow(color: Colors.black.withValues(alpha: 0.18), blurRadius: 24)],
              ),
              child: ListView(
                controller: controller,
                padding: const EdgeInsets.fromLTRB(16, 10, 16, 110),
                children: [
                  Center(child: Container(width: 38, height: 4, decoration: BoxDecoration(color: Colors.grey.withValues(alpha: 0.5), borderRadius: BorderRadius.circular(4)))),
                  const SizedBox(height: 12),
                  TextField(
                    controller: _input,
                    focusNode: _inputFocus,
                    textInputAction: TextInputAction.done,
                    onSubmitted: _processCode,
                    decoration: InputDecoration(
                      hintText: 'Scan or type a barcode / SKU',
                      prefixIcon: const Icon(Icons.qr_code_scanner_rounded),
                      suffixIcon: IconButton(icon: const Icon(Icons.arrow_upward_rounded, color: AppColors.primary), onPressed: () => _processCode(_input.text)),
                      filled: true,
                      isDense: true,
                      border: OutlineInputBorder(borderRadius: BorderRadius.circular(30), borderSide: BorderSide.none),
                    ),
                  ),
                  const SizedBox(height: 14),
                  Text(
                    cart.isEmpty ? 'Quick catalog' : 'Cart, ${cart.length} item${cart.length == 1 ? '' : 's'}',
                    style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w800, letterSpacing: 1.1, color: Colors.grey),
                  ),
                  const SizedBox(height: 4),
                  if (cart.isEmpty) ..._catalogRows(products, symbol) else for (final item in cart) _cartRow(sale, item, symbol),
                ],
              ),
            ),
          ),
          Positioned(
            left: 14,
            right: 14,
            bottom: 0,
            child: SafeArea(
              top: false,
              child: Padding(
                padding: const EdgeInsets.only(bottom: 10),
                child: FilledButton(
                  style: FilledButton.styleFrom(
                    backgroundColor: AppColors.primary,
                    foregroundColor: Colors.white,
                    minimumSize: const Size.fromHeight(66),
                    padding: const EdgeInsets.symmetric(horizontal: 22),
                    shape: const StadiumBorder(),
                    elevation: 8,
                  ),
                  onPressed: cart.isEmpty ? null : () => showDialog(context: context, barrierDismissible: false, builder: (_) => const CheckoutDialog()),
                  child: Row(
                    children: [
                      Expanded(
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text('${cart.length} item${cart.length == 1 ? '' : 's'}, ${_qty(totalQty)} pcs', style: const TextStyle(fontSize: 11)),
                            Text(Formatters.currency(sale.grandTotal, symbol: symbol), style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w900, fontFeatures: [FontFeature.tabularFigures()])),
                          ],
                        ),
                      ),
                      const Text('Checkout', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800)),
                      const SizedBox(width: 6),
                      const Icon(Icons.arrow_forward_rounded),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Four corner brackets around the scan area
class _CornerPainter extends CustomPainter {
  _CornerPainter(this.color);
  final Color color;

  @override
  void paint(Canvas canvas, Size s) {
    final paint = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 4
      ..strokeCap = StrokeCap.round;
    const l = 26.0;
    for (final x in [0.0, s.width]) {
      for (final y in [0.0, s.height]) {
        final dx = x == 0 ? l : -l;
        final dy = y == 0 ? l : -l;
        canvas.drawPath(
          Path()
            ..moveTo(x + dx, y)
            ..lineTo(x, y)
            ..lineTo(x, y + dy),
          paint,
        );
      }
    }
  }

  @override
  bool shouldRepaint(_CornerPainter old) => old.color != color;
}