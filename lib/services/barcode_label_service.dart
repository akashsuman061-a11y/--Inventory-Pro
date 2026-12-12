import 'dart:typed_data';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import '../models/product_model.dart';

class BarcodeLabelOptions {
  final String storeName;
  final String currencySymbol;
  final bool showWholesalePrice;
  final bool showGst;
  final int copies;
  final String labelSize;

  BarcodeLabelOptions({
    required this.storeName,
    required this.currencySymbol,
    this.showWholesalePrice = false,
    this.showGst = true,
    this.copies = 1,
    this.labelSize = 'medium_3x2',
  });
}

class BarcodeLabelService {
  static Future<Uint8List> generateProductLabelsPdf({
    required ProductModel product,
    required BarcodeLabelOptions options,
  }) async {
    final pdf = pw.Document();

    final String barcodeCode = (product.barcode != null && product.barcode!.trim().isNotEmpty)
        ? product.barcode!.trim()
        : product.sku.trim();

    pw.Barcode barcodeFormat;
    if (barcodeCode.length == 13 && RegExp(r'^\d{13}$').hasMatch(barcodeCode)) {
      barcodeFormat = pw.Barcode.ean13();
    } else if (barcodeCode.length == 8 && RegExp(r'^\d{8}$').hasMatch(barcodeCode)) {
      barcodeFormat = pw.Barcode.ean8();
    } else {
      barcodeFormat = pw.Barcode.code128();
    }

    final safeCurrencySymbol =
        options.currencySymbol == '₹' ? 'Rs. ' : options.currencySymbol;

    final pw.Widget labelCard = pw.Container(
      padding: const pw.EdgeInsets.all(6),
      decoration: pw.BoxDecoration(
        border: pw.Border.all(color: PdfColors.grey400, width: 0.5),
        borderRadius: pw.BorderRadius.circular(4),
      ),
      child: pw.Column(
        mainAxisAlignment: pw.MainAxisAlignment.center,
        crossAxisAlignment: pw.CrossAxisAlignment.center,
        children: [
          pw.Text(
            options.storeName,
            style: pw.TextStyle(fontSize: 9, fontWeight: pw.FontWeight.bold, color: PdfColors.indigo900),
          ),
          pw.SizedBox(height: 2),
          pw.Text(
            product.name,
            maxLines: 1,
            style: pw.TextStyle(fontSize: 10, fontWeight: pw.FontWeight.bold),
          ),
          pw.SizedBox(height: 4),
          pw.SizedBox(
            height: 32,
            child: pw.BarcodeWidget(
              barcode: barcodeFormat,
              data: barcodeCode,
              drawText: true,
            ),
          ),
          pw.SizedBox(height: 4),
          pw.Row(
            mainAxisAlignment: pw.MainAxisAlignment.spaceAround,
            children: [
              pw.Text(
                'Price: $safeCurrencySymbol${product.sellingPrice.toStringAsFixed(2)}',
                style: pw.TextStyle(fontSize: 10, fontWeight: pw.FontWeight.bold, color: PdfColors.green800),
              ),
              if (options.showWholesalePrice && product.wholesalePrice > 0)
                pw.Text(
                  'Wholesale: $safeCurrencySymbol${product.wholesalePrice.toStringAsFixed(2)}',
                  style: const pw.TextStyle(fontSize: 8, color: PdfColors.grey700),
                ),
            ],
          ),
          if (options.showGst && product.gstRate > 0)
            pw.Text(
              'Incl. ${product.gstRate}% GST',
              style: const pw.TextStyle(fontSize: 7, color: PdfColors.grey600),
            ),
        ],
      ),
    );

    if (options.labelSize == 'thermal_roll') {
      pdf.addPage(
        pw.Page(
          pageFormat: const PdfPageFormat(58 * PdfPageFormat.mm, 40 * PdfPageFormat.mm, marginAll: 2 * PdfPageFormat.mm),
          build: (pw.Context context) => labelCard,
        ),
      );
    } else {
      final List<pw.Widget> allLabels = List.generate(options.copies, (_) => labelCard);

      pdf.addPage(
        pw.MultiPage(
          pageFormat: PdfPageFormat.a4,
          margin: const pw.EdgeInsets.all(12),
          build: (pw.Context context) {
            return [
              pw.GridView(
                crossAxisCount: 3,
                childAspectRatio: 0.7,
                crossAxisSpacing: 8,
                mainAxisSpacing: 8,
                children: allLabels,
              ),
            ];
          },
        ),
      );
    }

    return await pdf.save();
  }
}
