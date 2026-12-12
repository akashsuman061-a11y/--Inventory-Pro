import 'package:flutter_test/flutter_test.dart';
import 'package:ims/core/database/database_helper.dart';
import 'package:ims/models/batch_model.dart';
import 'package:ims/models/product_model.dart';
import 'package:ims/services/batch_service.dart';
import 'package:ims/services/product_service.dart';
import 'package:ims/services/stock_service.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

void main() {
  setUpAll(() {
    TestWidgetsFlutterBinding.ensureInitialized();
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
  });

  group('Phase 6 Advanced Inventory & Expiry Management Test Suite', () {
    final stockService = StockService();
    final productService = ProductService();
    final batchService = BatchService();

    test('1. Stock In Workflow & Batch Creation', () async {
      final db = await DatabaseHelper.instance.database;
      expect(db.isOpen, isTrue);

      final now = DateTime.now().toIso8601String();
      final prodId = await productService.insertProduct(ProductModel(
        name: 'Stock In Test Juice',
        sku: 'JUICE-${DateTime.now().millisecondsSinceEpoch}',
        categoryId: 1,
        purchasePrice: 20.0,
        sellingPrice: 30.0,
        currentStock: 10,
        minStock: 5,
        createdAt: now,
        updatedAt: now,
      ));
      expect(prodId, greaterThan(0));

      final success = await stockService.addStockIn(
        productId: prodId,
        batchNumber: 'BATCH-J01',
        expiryDate: '2027-12-31',
        quantity: 50.0,
        purchaseCost: 20.0,
        reason: 'Manual Receiving',
        notes: 'Initial Shipment Inbound',
        userId: 1,
      );
      expect(success, isTrue);

      final updatedProd = await productService.getProductById(prodId);
      expect(updatedProd!.currentStock, equals(60.0));
      expect(updatedProd.batches.isNotEmpty, isTrue);
    });

    test('2. Stock Out Workflow & Stock Validation', () async {
      final now = DateTime.now().toIso8601String();
      final prodId = await productService.insertProduct(ProductModel(
        name: 'Stock Out Test Item',
        sku: 'OUT-${DateTime.now().millisecondsSinceEpoch}',
        categoryId: 1,
        purchasePrice: 10.0,
        sellingPrice: 20.0,
        currentStock: 30,
        minStock: 5,
        createdAt: now,
        updatedAt: now,
      ));

      final success = await stockService.addStockOut(
        productId: prodId,
        quantity: 10.0,
        reason: 'Damaged',
        notes: 'Packaging Broken in Transit',
        userId: 1,
      );
      expect(success, isTrue);

      final updatedProd = await productService.getProductById(prodId);
      expect(updatedProd!.currentStock, equals(20.0));

      expect(
        () => stockService.addStockOut(
          productId: prodId,
          quantity: 100.0,
          reason: 'Manual Issue',
          userId: 1,
        ),
        throwsA(isA<Exception>()),
      );
    });

    test('3. Physical Stock Adjustment Audit Trail', () async {
      final now = DateTime.now().toIso8601String();
      final prodId = await productService.insertProduct(ProductModel(
        name: 'Adjustment Test Item',
        sku: 'ADJ-${DateTime.now().millisecondsSinceEpoch}',
        categoryId: 1,
        purchasePrice: 15.0,
        sellingPrice: 25.0,
        currentStock: 15,
        minStock: 5,
        createdAt: now,
        updatedAt: now,
      ));

      final success = await stockService.addStockAdjustment(
        productId: prodId,
        adjustedQuantity: 12.0,
        reason: 'Physical Stock Count',
        notes: 'Stock count discrepancy resolved',
        userId: 1,
      );
      expect(success, isTrue);

      final updatedProd = await productService.getProductById(prodId);
      expect(updatedProd!.currentStock, equals(12.0));

      final movements = await stockService.getStockTransactions(productId: prodId);
      expect(movements.isNotEmpty, isTrue);
      expect(movements.first.previousBalance, equals(15.0));
      expect(movements.first.newBalance, equals(12.0));
    });

    test('4. FEFO Stock Deduction & Expired Batch Exclusion', () async {
      final now = DateTime.now().toIso8601String();
      final prodId = await productService.insertProduct(ProductModel(
        name: 'FEFO Test Medicine',
        sku: 'MED-${DateTime.now().millisecondsSinceEpoch}',
        categoryId: 1,
        purchasePrice: 50.0,
        sellingPrice: 100.0,
        currentStock: 40,
        minStock: 5,
        createdAt: now,
        updatedAt: now,
      ));

      await batchService.createBatch(BatchModel(
        productId: prodId,
        batchNumber: 'EXPIRED-BATCH-01',
        expiryDate: '2020-01-01',
        purchasePrice: 50.0,
        wholesalePrice: 80.0,
        retailPrice: 100.0,
        availableQuantity: 10.0,
        createdAt: now,
        updatedAt: now,
      ));

      await batchService.createBatch(BatchModel(
        productId: prodId,
        batchNumber: 'VALID-BATCH-02',
        expiryDate: '2028-12-31',
        purchasePrice: 50.0,
        wholesalePrice: 80.0,
        retailPrice: 100.0,
        availableQuantity: 20.0,
        createdAt: now,
        updatedAt: now,
      ));

      final eligibleBatches = await batchService.getEligibleBatchesForSale(prodId);
      expect(eligibleBatches.any((b) => b.batchNumber == 'EXPIRED-BATCH-01'), isFalse);
      expect(eligibleBatches.any((b) => b.batchNumber == 'VALID-BATCH-02'), isTrue);

      await batchService.deductFefoStock(prodId, 5.0);

      final validBatch = (await batchService.getBatchesForProduct(prodId)).firstWhere((b) => b.batchNumber == 'VALID-BATCH-02');
      expect(validBatch.availableQuantity, equals(15.0));
    });

    test('5. Low Stock Reorder Suggestions Calculation', () async {
      final now = DateTime.now().toIso8601String();
      await productService.insertProduct(ProductModel(
        name: 'Low Stock Soap',
        sku: 'SOAP-${DateTime.now().millisecondsSinceEpoch}',
        categoryId: 1,
        purchasePrice: 10.0,
        sellingPrice: 20.0,
        currentStock: 2,
        minStock: 10,
        createdAt: now,
        updatedAt: now,
      ));

      final suggestions = await stockService.getLowStockReorderSuggestions();
      expect(suggestions.isNotEmpty, isTrue);

      final item = suggestions.firstWhere((s) => s.productName == 'Low Stock Soap');
      expect(item.suggestedReorderQty, equals(18.0));
    });
  });
}
