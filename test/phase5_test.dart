import 'package:flutter_test/flutter_test.dart';
import 'package:ims/core/database/database_helper.dart';
import 'package:ims/core/utils/barcode_utils.dart';
import 'package:ims/models/product_model.dart';
import 'package:ims/services/barcode_label_service.dart';
import 'package:ims/services/product_service.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

void main() {
  setUpAll(() {
    TestWidgetsFlutterBinding.ensureInitialized();
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
  });

  group('Phase 5 Advanced Barcode System & Label Generation Test Suite', () {
    final productService = ProductService();

    test('1. EAN-13 Check Digit Validation & Generation', () {
      final isValid = BarcodeUtils.validateEan13CheckDigit('8901234567890');
      expect(isValid, isTrue);

      final isInvalid = BarcodeUtils.validateEan13CheckDigit('8901234567899');
      expect(isInvalid, isFalse);

      final ean13Full = BarcodeUtils.generateEan13WithCheckDigit('890123456789');
      expect(ean13Full, equals('8901234567890'));
      expect(BarcodeUtils.validateEan13CheckDigit(ean13Full), isTrue);
    });

    test('2. Code128 Barcode Generation', () {
      final code128 = BarcodeUtils.generateCode128('890');
      expect(code128.startsWith('890'), isTrue);
      expect(code128.length, equals(10));
    });

    test('3. SQLite Product Barcode Lookup', () async {
      final db = await DatabaseHelper.instance.database;
      expect(db.isOpen, isTrue);

      final now = DateTime.now().toIso8601String();
      final testBarcode = '890${DateTime.now().millisecondsSinceEpoch}';

      final prodId = await productService.insertProduct(ProductModel(
        name: 'Barcode Search Test Item',
        sku: 'SKU-BC-${DateTime.now().millisecondsSinceEpoch}',
        barcode: testBarcode,
        categoryId: 1,
        purchasePrice: 50.0,
        sellingPrice: 100.0,
        wholesalePrice: 80.0,
        gstRate: 18.0,
        currentStock: 25,
        minStock: 5,
        createdAt: now,
        updatedAt: now,
      ));
      expect(prodId, greaterThan(0));

      final matchedProduct = await productService.getProductByBarcode(testBarcode);
      expect(matchedProduct, isNotNull);
      expect(matchedProduct!.name, equals('Barcode Search Test Item'));
      expect(matchedProduct.wholesalePrice, equals(80.0));
    });

    test('4. PDF Barcode Label Generation', () async {
      final product = ProductModel(
        id: 101,
        name: 'Label Printing Item',
        sku: 'SKU-PRINT-01',
        barcode: '8901234567890',
        categoryId: 1,
        purchasePrice: 100.0,
        sellingPrice: 150.0,
        wholesalePrice: 130.0,
        gstRate: 12.0,
        currentStock: 50,
        minStock: 5,
        createdAt: DateTime.now().toIso8601String(),
        updatedAt: DateTime.now().toIso8601String(),
      );

      final options = BarcodeLabelOptions(
        storeName: 'StockMaster Store',
        currencySymbol: '\$',
        showWholesalePrice: true,
        showGst: true,
        copies: 6,
        labelSize: 'a4_sheet',
      );

      final pdfBytes = await BarcodeLabelService.generateProductLabelsPdf(
        product: product,
        options: options,
      );

      expect(pdfBytes, isNotNull);
      expect(pdfBytes.length, greaterThan(0));
    });
  });
}
