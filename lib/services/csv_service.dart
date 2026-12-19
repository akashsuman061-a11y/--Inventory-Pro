import 'package:csv/csv.dart';

import '../core/utils/barcode_utils.dart';
import '../models/product_model.dart';
import 'product_service.dart';

class CsvImportResult {
  final List<ProductModel> validProducts;
  final List<String> errors;

  CsvImportResult({
    required this.validProducts,
    required this.errors,
  });

  bool get hasErrors => errors.isNotEmpty;
  bool get hasValidData => validProducts.isNotEmpty;
}

class CsvService {
  final ProductService _productService = ProductService();

  String exportProductsToCsv(List<ProductModel> products) {
    final List<List<dynamic>> rows = [];

    rows.add([
      'Name',
      'SKU',
      'Barcode',
      'Category',
      'Subcategory',
      'Brand',
      'Purchase Price',
      'Selling Price',
      'Wholesale Price',
      'GST Rate (%)',
      'Opening Stock',
      'Min Stock',
      'Unit',
      'Status',
      'Description',
      'Image URL'
    ]);

    for (var p in products) {
      rows.add([
        p.name,
        p.sku,
        p.barcode ?? '',
        p.categoryName ?? 'General',
        p.subcategoryName ?? '',
        p.brand ?? '',
        p.purchasePrice,
        p.sellingPrice,
        p.wholesalePrice,
        p.gstRate,
        p.currentStock,
        p.minStock,
        p.unit,
        p.status,
        p.description ?? '',
        p.imagePath ?? ''
      ]);
    }

    return const ListToCsvConverter().convert(rows);
  }

  Future<CsvImportResult> parseAndValidateProductCsv(String csvContent) async {
    final List<List<dynamic>> rawRows = const CsvToListConverter(eol: '\n').convert(csvContent);
    final List<String> errors = [];
    final List<ProductModel> validProducts = [];
    final Set<String> seenSkusInFile = {};
    final Set<String> seenBarcodesInFile = {};

    if (rawRows.isEmpty || rawRows.length < 2) {
      return CsvImportResult(
        validProducts: [],
        errors: ['CSV file is empty or missing data rows.'],
      );
    }

    final existingProducts = await _productService.getAllProducts();
    final existingSkus = existingProducts.map((p) => p.sku.trim().toLowerCase()).toSet();
    final existingBarcodes = existingProducts
        .where((p) => p.barcode != null && p.barcode!.trim().isNotEmpty)
        .map((p) => p.barcode!.trim().toLowerCase())
        .toSet();

    final headerRow = rawRows[0].map((e) => e.toString().trim().toLowerCase()).toList();
    int stockColIdx = headerRow.indexWhere((h) => h.contains('opening stock') || h.contains('current stock') || h == 'stock');
    if (stockColIdx == -1) stockColIdx = 10;

    int imgColIdx = headerRow.indexWhere((h) => h.contains('image') || h.contains('img') || h.contains('photo') || h.contains('picture'));
    if (imgColIdx == -1 && headerRow.length > 15) {
      imgColIdx = 15;
    }

    final now = DateTime.now().toIso8601String();

    for (int i = 1; i < rawRows.length; i++) {
      final row = rawRows[i];
      if (row.isEmpty || (row.length == 1 && row[0].toString().trim().isEmpty)) continue;

      final rowNum = i + 1;

      if (row.length < 7) {
        errors.add('Row $rowNum: Incomplete column data (Expected at least 7 columns).');
        continue;
      }

      final name = row[0].toString().trim();
      final sku = row[1].toString().trim();
      final barcode = row.length > 2 ? row[2].toString().trim() : '';
      final category = row.length > 3 ? row[3].toString().trim() : 'General';
      final brand = row.length > 5 ? row[5].toString().trim() : '';

      final purchasePrice = double.tryParse(row.length > 6 ? row[6].toString().trim() : '0');
      final sellingPrice = double.tryParse(row.length > 7 ? row[7].toString().trim() : '0');
      final wholesalePrice = double.tryParse(row.length > 8 ? row[8].toString().trim() : '0') ?? (sellingPrice != null ? sellingPrice * 0.9 : 0.0);
      final gstRate = double.tryParse(row.length > 9 ? row[9].toString().trim() : '0') ?? 0.0;
      final currentStock = double.tryParse(row.length > stockColIdx ? row[stockColIdx].toString().trim() : '0');
      final minStock = double.tryParse(row.length > stockColIdx + 1 ? row[stockColIdx + 1].toString().trim() : '5') ?? 5.0;
      final unit = row.length > stockColIdx + 2 ? row[stockColIdx + 2].toString().trim() : 'pcs';
      final status = row.length > stockColIdx + 3 ? row[stockColIdx + 3].toString().trim() : 'active';
      final description = row.length > stockColIdx + 4 ? row[stockColIdx + 4].toString().trim() : '';

      String? imagePath;
      if (imgColIdx != -1 && row.length > imgColIdx) {
        final val = row[imgColIdx].toString().trim();
        if (val.isNotEmpty) imagePath = val;
      }
      if (imagePath == null || imagePath.isEmpty) {
        // Smart fallback: search cell values for any URL or image path string
        for (var cell in row) {
          final s = cell.toString().trim();
          if (s.startsWith('http://') || s.startsWith('https://') || s.endsWith('.png') || s.endsWith('.jpg') || s.endsWith('.jpeg') || s.endsWith('.webp')) {
            imagePath = s;
            break;
          }
        }
      }

      if (name.isEmpty) {
        errors.add('Row $rowNum: Product Name is required.');
        continue;
      }

      if (sku.isEmpty) {
        errors.add('Row $rowNum: SKU is required.');
        continue;
      }

      if (purchasePrice == null) {
        errors.add('Row $rowNum: Invalid Purchase Price "${row[6]}".');
        continue;
      }

      if (sellingPrice == null) {
        errors.add('Row $rowNum: Invalid Selling Price "${row[7]}".');
        continue;
      }

      if (currentStock == null) {
        errors.add('Row $rowNum: Invalid Current Stock "${row[10]}".');
        continue;
      }

      final skuLower = sku.toLowerCase();
      if (seenSkusInFile.contains(skuLower)) {
        errors.add('Row $rowNum: Duplicate SKU "$sku" found within CSV file.');
        continue;
      }
      if (existingSkus.contains(skuLower)) {
        errors.add('Row $rowNum: SKU "$sku" already exists in database.');
        continue;
      }

      String finalBarcode = barcode.isNotEmpty ? barcode.trim() : '';
      if (finalBarcode.isEmpty) {
        final seed = '890${(DateTime.now().millisecondsSinceEpoch + i * 37).toString().substring(4, 13)}';
        finalBarcode = BarcodeUtils.generateEan13WithCheckDigit(seed);
      } else {
        final barcodeLower = finalBarcode.toLowerCase();
        if (seenBarcodesInFile.contains(barcodeLower)) {
          errors.add('Row $rowNum: Duplicate Barcode "$finalBarcode" found within CSV file.');
          continue;
        }
        if (existingBarcodes.contains(barcodeLower)) {
          errors.add('Row $rowNum: Barcode "$finalBarcode" already exists in database.');
          continue;
        }
        seenBarcodesInFile.add(barcodeLower);
      }

      seenSkusInFile.add(skuLower);

      validProducts.add(ProductModel(
        name: name,
        sku: sku,
        barcode: finalBarcode,
        categoryId: 1,
        categoryName: category.isNotEmpty ? category : 'General',
        brand: brand.isNotEmpty ? brand : null,
        imagePath: (imagePath != null && imagePath.trim().isNotEmpty) ? imagePath.trim() : null,
        purchasePrice: purchasePrice,
        sellingPrice: sellingPrice,
        wholesalePrice: wholesalePrice,
        gstRate: gstRate,
        currentStock: currentStock,
        minStock: minStock,
        unit: unit.isNotEmpty ? unit : 'pcs',
        status: status.toLowerCase() == 'inactive' ? 'inactive' : 'active',
        description: description,
        createdAt: now,
        updatedAt: now,
      ));
    }

    return CsvImportResult(
      validProducts: validProducts,
      errors: errors,
    );
  }
}
