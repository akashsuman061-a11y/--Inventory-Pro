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

  @override
  Widget build(BuildContext context) {
    final settings = Provider.of<SettingsProvider>(context);
    final String storeName = settings.businessName;
    final String currencySymbol = settings.currencySymbol;

    final options = BarcodeLabelOptions(
      storeName: storeName,
      currencySymbol: currencySymbol,
      showWholesalePrice: _showWholesalePrice,
      showGst: _showGst,
      copies: _copies,
      labelSize: _labelSize,
    );

    final mediaQuery = MediaQuery.of(context);
    final isMobile = mediaQuery.size.width < 700;

    Widget buildConfigControls() {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              const Text(
                'Barcode Label Configurator',
                style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
              ),
              IconButton(
                icon: const Icon(Icons.close),
                onPressed: () => Navigator.pop(context),
              ),
            ],
          ),
          const Divider(height: 12),
          Container(
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(
              color: AppColors.primary.withValues(alpha: 0.05),
              borderRadius: BorderRadius.circular(8),
              border: Border.all(color: AppColors.primary.withValues(alpha: 0.2)),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Product: ${widget.product.name}',
                  style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 13),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
                const SizedBox(height: 2),
                Text(
                  'SKU: ${widget.product.sku} | BC: ${widget.product.barcode ?? "N/A"}',
                  style: const TextStyle(fontSize: 11, color: Colors.grey),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ],
            ),
          ),
          const SizedBox(height: 12),
          DropdownButtonFormField<String>(
            initialValue: _labelSize,
            decoration: InputDecoration(
              labelText: 'Label Sheet Format',
              filled: true,
              fillColor: Theme.of(context).brightness == Brightness.dark
                  ? Colors.grey.shade900
                  : Colors.grey.shade50,
              contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
              border: OutlineInputBorder(borderRadius: BorderRadius.circular(8)),
            ),
            items: const [
              DropdownMenuItem(value: 'a4_sheet', child: Text('A4 Matrix Sheet (Grid)')),
              DropdownMenuItem(value: 'thermal_roll', child: Text('Single Thermal Label Roll')),
            ],
            onChanged: (val) {
              if (val != null) setState(() => _labelSize = val);
            },
          ),
          const SizedBox(height: 10),
          TextFormField(
            initialValue: _copies.toString(),
            keyboardType: TextInputType.number,
            decoration: InputDecoration(
              labelText: 'Number of Label Copies',
              filled: true,
              fillColor: Theme.of(context).brightness == Brightness.dark
                  ? Colors.grey.shade900
                  : Colors.grey.shade50,
              contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
              border: OutlineInputBorder(borderRadius: BorderRadius.circular(8)),
            ),
            onChanged: (val) {
              final parsed = int.tryParse(val);
              if (parsed != null && parsed > 0) {
                setState(() => _copies = parsed);
              }
            },
          ),
          const SizedBox(height: 8),
          SwitchListTile(
            dense: true,
            contentPadding: EdgeInsets.zero,
            title: const Text('Show Wholesale Price', style: TextStyle(fontSize: 13)),
            value: _showWholesalePrice,
            onChanged: (val) => setState(() => _showWholesalePrice = val),
          ),
          SwitchListTile(
            dense: true,
            contentPadding: EdgeInsets.zero,
            title: const Text('Display GST Rate', style: TextStyle(fontSize: 13)),
            value: _showGst,
            onChanged: (val) => setState(() => _showGst = val),
          ),
          const SizedBox(height: 14),
          SizedBox(
            width: double.infinity,
            child: ElevatedButton.icon(
              style: ElevatedButton.styleFrom(
                backgroundColor: AppColors.primary,
                padding: const EdgeInsets.symmetric(vertical: 12),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
              ),
              icon: const Icon(Icons.print),
              label: const Text('Print Labels Now', style: TextStyle(fontWeight: FontWeight.bold)),
              onPressed: () async {
                final pdfBytes = await BarcodeLabelService.generateProductLabelsPdf(
                  product: widget.product,
                  options: options,
                );
                await Printing.layoutPdf(onLayout: (_) => pdfBytes);
              },
            ),
          ),
        ],
      );
    }

    Widget buildPdfPreviewWidget() {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text('Label PDF Preview', style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
          const SizedBox(height: 8),
          Expanded(
            child: ClipRRect(
              borderRadius: BorderRadius.circular(8),
              child: PdfPreview(
                build: (format) => BarcodeLabelService.generateProductLabelsPdf(
                  product: widget.product,
                  options: options,
                ),
                allowPrinting: true,
                allowSharing: true,
                canChangeOrientation: false,
                canChangePageFormat: false,
              ),
            ),
          ),
        ],
      );
    }

    return Dialog(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      insetPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 16),
      child: Container(
        width: isMobile ? mediaQuery.size.width * 0.95 : 850,
        height: isMobile ? mediaQuery.size.height * 0.88 : 620,
        padding: const EdgeInsets.all(16.0),
        child: isMobile
            ? Column(
                children: [
                  Expanded(
                    child: SingleChildScrollView(
                      child: buildConfigControls(),
                    ),
                  ),
                  const Divider(height: 16),
                  const Text('PDF Preview', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 14)),
                  const SizedBox(height: 6),
                  SizedBox(
                    height: 220,
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(8),
                      child: PdfPreview(
                        build: (format) => BarcodeLabelService.generateProductLabelsPdf(
                          product: widget.product,
                          options: options,
                        ),
                        allowPrinting: true,
                        allowSharing: true,
                        canChangeOrientation: false,
                        canChangePageFormat: false,
                      ),
                    ),
                  ),
                ],
              )
            : Row(
                children: [
                  SizedBox(
                    width: 290,
                    child: SingleChildScrollView(
                      child: buildConfigControls(),
                    ),
                  ),
                  const VerticalDivider(width: 24),
                  Expanded(
                    child: buildPdfPreviewWidget(),
                  ),
                ],
              ),
      ),
    );
  }
}
