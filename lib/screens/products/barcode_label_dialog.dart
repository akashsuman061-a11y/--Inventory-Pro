import 'package:flutter/material.dart';
import 'package:printing/printing.dart';
import 'package:provider/provider.dart';
import '../../core/constants/app_colors.dart';
import '../../models/product_model.dart';
import '../../providers/settings_provider.dart';
import '../../services/barcode_label_service.dart';

class BarcodeLabelDialog extends StatefulWidget {
  final ProductModel product;

  const BarcodeLabelDialog({super.key, required this.product});

  @override
  State<BarcodeLabelDialog> createState() => _BarcodeLabelDialogState();
}

class _BarcodeLabelDialogState extends State<BarcodeLabelDialog> {
  int _copies = 12;
  bool _showWholesalePrice = false;
  bool _showGst = true;
  String _labelSize = 'a4_sheet';
  bool _busy = false;
  late final TextEditingController _copiesController =
  TextEditingController(text: '$_copies');

  @override
  void dispose() {
    _copiesController.dispose();
    super.dispose();
  }

  void _setCopies(int value) {
    final v = value.clamp(1, 999);
    setState(() => _copies = v);
    _copiesController.text = '$v';
    _copiesController.selection = TextSelection.collapsed(offset: '$v'.length);
  }

  BarcodeLabelOptions _options(SettingsProvider s) => BarcodeLabelOptions(
    storeName: s.businessName,
    currencySymbol: s.currencySymbol,
    showWholesalePrice: _showWholesalePrice,
    showGst: _showGst,
    copies: _copies,
    labelSize: _labelSize,
  );

  Future<void> _run(SettingsProvider s, {required bool share}) async {
    setState(() => _busy = true);
    try {
      final bytes = await BarcodeLabelService.generateProductLabelsPdf(
        product: widget.product,
        options: _options(s),
      );
      if (share) {
        await Printing.sharePdf(bytes: bytes, filename: '${widget.product.sku}_labels.pdf');
      } else {
        await Printing.layoutPdf(onLayout: (_) => bytes);
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Widget _formatCard(String value, String title, String sub, IconData icon) {
    final selected = _labelSize == value;
    return Expanded(
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 220),
        curve: Curves.easeOutCubic,
        decoration: BoxDecoration(
          color: selected ? AppColors.primary : AppColors.primary.withValues(alpha: 0.07),
          borderRadius: BorderRadius.circular(18),
        ),
        child: InkWell(
          borderRadius: BorderRadius.circular(18),
          onTap: () => setState(() => _labelSize = value),
          child: Padding(
            padding: const EdgeInsets.all(12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Icon(icon, size: 22, color: selected ? Colors.white : AppColors.primary),
                const SizedBox(height: 8),
                Text(title, style: TextStyle(fontSize: 13, fontWeight: FontWeight.w800, color: selected ? Colors.white : null)),
                Text(sub, style: TextStyle(fontSize: 10.5, color: selected ? Colors.white70 : Colors.grey)),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _toggle(String label, IconData icon, bool value, ValueChanged<bool> onChanged) {
    return FilterChip(
      avatar: Icon(icon, size: 16, color: value ? Colors.white : AppColors.primary),
      label: Text(label),
      selected: value,
      showCheckmark: false,
      shape: const StadiumBorder(),
      selectedColor: AppColors.primary,
      labelStyle: TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: value ? Colors.white : null),
      onSelected: onChanged,
    );
  }

  Widget _label(String text) => Padding(
    padding: const EdgeInsets.only(top: 16, bottom: 8),
    child: Text(text.toUpperCase(), style: const TextStyle(fontSize: 10.5, fontWeight: FontWeight.w800, letterSpacing: 1.2, color: Colors.grey)),
  );

  Widget _controls() {
    final p = widget.product;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // Product strip
        Row(
          children: [
            Container(
              width: 46,
              height: 46,
              decoration: BoxDecoration(
                gradient: const LinearGradient(colors: [AppColors.primary, Color(0xFF8B5CF6)]),
                borderRadius: BorderRadius.circular(14),
              ),
              child: const Icon(Icons.qr_code_2_rounded, color: Colors.white, size: 28),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(p.name, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w900)),
                  Text('SKU ${p.sku}   ${p.barcode ?? "No barcode"}', maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 11, color: Colors.grey, fontFeatures: [FontFeature.tabularFigures()])),
                ],
              ),
            ),
            IconButton(icon: const Icon(Icons.close_rounded), onPressed: () => Navigator.pop(context)),
          ],
        ),
        _label('Label format'),
        Row(
          children: [
            _formatCard('a4_sheet', 'A4 Sheet', 'Grid of labels', Icons.grid_view_rounded),
            const SizedBox(width: 10),
            _formatCard('thermal_roll', 'Thermal Roll', 'One per label', Icons.receipt_rounded),
          ],
        ),
        _label('Copies'),
        Row(
          children: [
            Container(
              decoration: BoxDecoration(color: AppColors.primary.withValues(alpha: 0.07), borderRadius: BorderRadius.circular(30)),
              child: Row(
                children: [
                  IconButton(icon: const Icon(Icons.remove_rounded), onPressed: () => _setCopies(_copies - 1)),
                  SizedBox(
                    width: 52,
                    child: TextField(
                      controller: _copiesController,
                      textAlign: TextAlign.center,
                      keyboardType: TextInputType.number,
                      style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w900),
                      decoration: const InputDecoration(border: InputBorder.none, isDense: true, filled: false),
                      onChanged: (v) {
                        final n = int.tryParse(v);
                        if (n != null && n > 0) setState(() => _copies = n);
                      },
                    ),
                  ),
                  IconButton(icon: const Icon(Icons.add_rounded), onPressed: () => _setCopies(_copies + 1)),
                ],
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: Row(
                  children: [
                    for (final n in const [1, 12, 24, 48])
                      Padding(
                        padding: const EdgeInsets.only(right: 6),
                        child: ChoiceChip(
                          label: Text('$n'),
                          selected: _copies == n,
                          showCheckmark: false,
                          shape: const StadiumBorder(),
                          onSelected: (_) => _setCopies(n),
                        ),
                      ),
                  ],
                ),
              ),
            ),
          ],
        ),
        _label('Show on label'),
        Wrap(
          spacing: 8,
          runSpacing: 4,
          children: [
            _toggle('Wholesale price', Icons.sell_rounded, _showWholesalePrice, (v) => setState(() => _showWholesalePrice = v)),
            _toggle('GST rate', Icons.percent_rounded, _showGst, (v) => setState(() => _showGst = v)),
          ],
        ),
      ],
    );
  }

  Widget _preview(SettingsProvider s) {
    return ClipRRect(
      borderRadius: BorderRadius.circular(22),
      child: Container(
        color: AppColors.primary.withValues(alpha: 0.06),
        child: PdfPreview(
          key: ValueKey('$_labelSize$_copies$_showGst$_showWholesalePrice'),
          build: (format) => BarcodeLabelService.generateProductLabelsPdf(
            product: widget.product,
            options: _options(s),
          ),
          useActions: false,
          canChangeOrientation: false,
          canChangePageFormat: false,
          canDebug: false,
          scrollViewDecoration: const BoxDecoration(color: Colors.transparent),
        ),
      ),
    );
  }

  Widget _actionBar(SettingsProvider s) {
    return Row(
      children: [
        IconButton.filledTonal(
          onPressed: _busy ? null : () => _run(s, share: true),
          icon: const Icon(Icons.ios_share_rounded),
          tooltip: 'Share PDF',
        ),
        const SizedBox(width: 10),
        Expanded(
          child: FilledButton.icon(
            style: FilledButton.styleFrom(
              backgroundColor: AppColors.primary,
              minimumSize: const Size.fromHeight(52),
              shape: const StadiumBorder(),
            ),
            onPressed: _busy ? null : () => _run(s, share: false),
            icon: _busy
                ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                : const Icon(Icons.print_rounded),
            label: Text('Print $_copies label${_copies == 1 ? '' : 's'}', style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 15)),
          ),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final s = Provider.of<SettingsProvider>(context);
    final size = MediaQuery.sizeOf(context);
    final isMobile = size.width < 700;
    final still = MediaQuery.disableAnimationsOf(context);

    final body = isMobile
        ? Column(
      children: [
        SizedBox(height: 210, child: _preview(s)),
        const SizedBox(height: 4),
        Expanded(child: SingleChildScrollView(child: _controls())),
        _actionBar(s),
      ],
    )
        : Row(
      children: [
        SizedBox(
          width: 330,
          child: Column(
            children: [
              Expanded(child: SingleChildScrollView(child: _controls())),
              const SizedBox(height: 10),
              _actionBar(s),
            ],
          ),
        ),
        const SizedBox(width: 20),
        Expanded(child: _preview(s)),
      ],
    );

    final dialog = Dialog(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(30)),
      insetPadding: const EdgeInsets.symmetric(horizontal: 10, vertical: 16),
      child: Container(
        width: isMobile ? size.width * 0.96 : 900,
        height: isMobile ? size.height * 0.9 : 640,
        padding: const EdgeInsets.all(18),
        child: body,
      ),
    );

    if (still) return dialog;
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: 0, end: 1),
      duration: const Duration(milliseconds: 380),
      curve: Curves.easeOutBack,
      child: dialog,
      builder: (_, v, c) => Opacity(
        opacity: v.clamp(0.0, 1.0),
        child: Transform.scale(scale: 0.92 + 0.08 * v, child: c),
      ),
    );
  }
}