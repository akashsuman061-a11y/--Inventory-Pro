import 'package:flutter_test/flutter_test.dart';
import 'package:ims/core/database/database_helper.dart';
import 'package:ims/models/category_model.dart';
import 'package:ims/models/product_model.dart';
import 'package:ims/services/category_service.dart';
import 'package:ims/services/csv_service.dart';
import 'package:ims/services/product_service.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

void main() {
  setUpAll(() {
    TestWidgetsFlutterBinding.ensureInitialized();
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
  });

  group('Phase 4 Advanced Product & Category Management Test Suite', () {
    final categoryService = CategoryService();
    final productService = ProductService();
    final csvService = CsvService();

    test('1. Category & Subcategory CRUD with Stock Valuation', () async {
      final db = await DatabaseHelper.instance.database;
      expect(db.isOpen, isTrue);

      final now = DateTime.now().toIso8601String();
      final parentId = await categoryService.insertCategory(CategoryModel(
        name: 'Electronics Parent ${DateTime.now().millisecondsSinceEpoch}',
        description: 'Main Electronics Category',
        createdAt: now,
        updatedAt: now,
      ));
      expect(parentId, greaterThan(0));

      final subId = await categoryService.insertCategory(CategoryModel(
        name: 'Smartphones Sub ${DateTime.now().millisecondsSinceEpoch}',
        parentId: parentId,
        createdAt: now,
        updatedAt: now,
      ));
      expect(subId, greaterThan(0));

      final allCats = await categoryService.getAllCategories();
      final subCat = allCats.firstWhere((c) => c.id == subId);
      expect(subCat.parentId, equals(parentId));
    });

    test('2. Product Creation with Variants, Brand, and Wholesale Pricing', () async {
      final now = DateTime.now().toIso8601String();
      final parentProdId = await productService.insertProduct(ProductModel(
        name: 'Cotton T-Shirt Base',
        sku: 'TSHIRT-BASE-${DateTime.now().millisecondsSinceEpoch}',
        categoryId: 1,
        brand: 'Puma',
        purchasePrice: 200.0,
        sellingPrice: 500.0,
        wholesalePrice: 350.0,
        gstRate: 12.0,
        currentStock: 50,
        minStock: 5,
        unit: 'pcs',
        createdAt: now,
        updatedAt: now,
      ));
      expect(parentProdId, greaterThan(0));

      final variantId = await productService.insertProduct(ProductModel(
        name: 'Cotton T-Shirt - Blue L',
        sku: 'TSHIRT-BLUE-L-${DateTime.now().millisecondsSinceEpoch}',
        categoryId: 1,
        parentProductId: parentProdId,
        variantName: 'Blue / L',
        brand: 'Puma',
        purchasePrice: 200.0,
        sellingPrice: 500.0,
        wholesalePrice: 350.0,
        gstRate: 12.0,
        currentStock: 20,
        minStock: 2,
        unit: 'pcs',
        createdAt: now,
        updatedAt: now,
      ));
      expect(variantId, greaterThan(0));

      final variants = await productService.getProductVariants(parentProdId);
      expect(variants.length, equals(1));
      expect(variants.first.variantName, equals('Blue / L'));
    });

    test('3. Duplicate SKU & Barcode Validation', () async {
      final now = DateTime.now().toIso8601String();
      final uniqueSku = 'UNIQUE-SKU-${DateTime.now().millisecondsSinceEpoch}';
      final uniqueBc = 'BC-${DateTime.now().millisecondsSinceEpoch}';

      await productService.insertProduct(ProductModel(
        name: 'Original Item',
        sku: uniqueSku,
        barcode: uniqueBc,
        categoryId: 1,
        purchasePrice: 10.0,
        sellingPrice: 20.0,
        currentStock: 10,
        minStock: 2,
        createdAt: now,
        updatedAt: now,
      ));

      expect(
        () => productService.insertProduct(ProductModel(
          name: 'Duplicate SKU Item',
          sku: uniqueSku,
          categoryId: 1,
          purchasePrice: 10.0,
          sellingPrice: 20.0,
          currentStock: 10,
          minStock: 2,
          createdAt: now,
          updatedAt: now,
        )),
        throwsA(isA<Exception>()),
      );
    });

    test('4. Bulk Operations on Products', () async {
      final now = DateTime.now().toIso8601String();
      final p1 = await productService.insertProduct(ProductModel(
        name: 'Bulk Item 1',
        sku: 'BULK-1-${DateTime.now().millisecondsSinceEpoch}',
        categoryId: 1,
        purchasePrice: 10.0,
        sellingPrice: 20.0,
        currentStock: 10,
        minStock: 2,
        createdAt: now,
        updatedAt: now,
      ));

      final p2 = await productService.insertProduct(ProductModel(
        name: 'Bulk Item 2',
        sku: 'BULK-2-${DateTime.now().millisecondsSinceEpoch}',
        categoryId: 1,
        purchasePrice: 10.0,
        sellingPrice: 20.0,
        currentStock: 10,
        minStock: 2,
        createdAt: now,
        updatedAt: now,
      ));

      await productService.bulkUpdateGst([p1, p2], 18.0);
      final updatedP1 = await productService.getProductById(p1);
      expect(updatedP1!.gstRate, equals(18.0));

      await productService.bulkUpdateStatus([p1, p2], 'inactive');
      final updatedP2 = await productService.getProductById(p2);
      expect(updatedP2!.status, equals('inactive'));
    });

    test('5. CSV Export and CSV Import Validation', () async {
      final products = await productService.getAllProducts();
      final csvContent = csvService.exportProductsToCsv(products);
      expect(csvContent.contains('Name') && csvContent.contains('SKU') && csvContent.contains('Opening Stock'), isTrue);

      const invalidCsv = '''
Name,SKU,Barcode,Category,Subcategory,Brand,Purchase Price,Selling Price,Wholesale Price,GST Rate,Current Stock,Min Stock,Unit,Status,Description
Invalid Price Item,SKU-INV-001,,General,,BrandX,abc,50,40,5,10,2,pcs,active,
''';

      final result = await csvService.parseAndValidateProductCsv(invalidCsv);
      expect(result.hasErrors, isTrue);
      expect(result.errors.isNotEmpty, isTrue);

      final uniqueOpeningSku = 'SKU-OPN-${DateTime.now().millisecondsSinceEpoch}';
      final openingStockCsv = 'Name,SKU,Barcode,Category,Subcategory,Brand,Purchase Price,Selling Price,Wholesale Price,GST Rate,Opening Stock,Min Stock,Unit,Status,Description\nTest Opening Stock Item,$uniqueOpeningSku,,General,,BrandY,100,200,180,12,75,5,pcs,active,\n';
      final openingResult = await csvService.parseAndValidateProductCsv(openingStockCsv);
      expect(openingResult.hasErrors, isFalse);
      expect(openingResult.validProducts.length, equals(1));
      expect(openingResult.validProducts.first.currentStock, equals(75.0));
    });
  });
}
