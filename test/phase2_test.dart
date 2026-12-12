import 'package:flutter_test/flutter_test.dart';
import 'package:ims/core/database/database_helper.dart';
import 'package:ims/models/batch_model.dart';
import 'package:ims/models/customer_model.dart';
import 'package:ims/models/payment_transaction_model.dart';
import 'package:ims/models/product_model.dart';
import 'package:ims/models/sale_model.dart';
import 'package:ims/models/supplier_model.dart';
import 'package:ims/services/batch_service.dart';
import 'package:ims/services/cash_book_service.dart';
import 'package:ims/services/customer_ledger_service.dart';
import 'package:ims/services/customer_service.dart';
import 'package:ims/services/product_service.dart';
import 'package:ims/services/sale_service.dart';
import 'package:ims/services/supplier_ledger_service.dart';
import 'package:ims/services/supplier_service.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

void main() {
  setUpAll(() {
    TestWidgetsFlutterBinding.ensureInitialized();
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
  });

  group('Phase 2 Database & Models Test Suite', () {
    final productService = ProductService();
    final batchService = BatchService();
    final saleService = SaleService();
    final customerLedgerService = CustomerLedgerService();
    final supplierLedgerService = SupplierLedgerService();
    final cashBookService = CashBookService();

    test('1. Database Creation & Phase 2 Tables Verification', () async {
      final db = await DatabaseHelper.instance.database;
      expect(db.isOpen, isTrue);

      final tables = await db.rawQuery("SELECT name FROM sqlite_master WHERE type='table'");
      final tableNames = tables.map((t) => t['name'] as String).toList();

      expect(tableNames.contains('product_batches'), isTrue);
      expect(tableNames.contains('payment_transactions'), isTrue);
      expect(tableNames.contains('customer_ledger'), isTrue);
      expect(tableNames.contains('supplier_ledger'), isTrue);
      expect(tableNames.contains('cash_book'), isTrue);
    });

    test('2. Create Product with Wholesale Price & Batches', () async {
      final now = DateTime.now().toIso8601String();
      final product = ProductModel(
        name: 'Test Milk Pack',
        sku: 'MILK-${DateTime.now().millisecondsSinceEpoch}',
        barcode: '890${DateTime.now().millisecondsSinceEpoch}',
        categoryId: 1,
        purchasePrice: 40.0,
        sellingPrice: 50.0,
        wholesalePrice: 45.0,
        gstRate: 5.0,
        brand: 'DairyBest',
        currentStock: 100,
        minStock: 10,
        createdAt: now,
        updatedAt: now,
      );

      final prodId = await productService.insertProduct(product);
      expect(prodId, greaterThan(0));

      final fetched = await productService.getProductById(prodId);
      expect(fetched, isNotNull);
      expect(fetched!.wholesalePrice, equals(45.0));
      expect(fetched.gstRate, equals(5.0));
      expect(fetched.brand, equals('DairyBest'));
    });

    test('3. Create Batches and FIFO Stock Deduction', () async {
      final now = DateTime.now().toIso8601String();

      final prodId = await productService.insertProduct(ProductModel(
        name: 'FIFO Test Item',
        sku: 'FIFO-${DateTime.now().millisecondsSinceEpoch}',
        categoryId: 1,
        purchasePrice: 10.0,
        sellingPrice: 15.0,
        currentStock: 30,
        minStock: 2,
        createdAt: now,
        updatedAt: now,
      ));

      final batch1 = BatchModel(
        productId: prodId,
        batchNumber: 'BATCH-001',
        expiryDate: '2026-12-31',
        purchasePrice: 10.0,
        wholesalePrice: 12.0,
        retailPrice: 15.0,
        availableQuantity: 10.0,
        createdAt: now,
        updatedAt: now,
      );

      final batch2 = BatchModel(
        productId: prodId,
        batchNumber: 'BATCH-002',
        expiryDate: '2027-06-30',
        purchasePrice: 10.0,
        wholesalePrice: 12.0,
        retailPrice: 15.0,
        availableQuantity: 20.0,
        createdAt: now,
        updatedAt: now,
      );

      final b1Id = await batchService.createBatch(batch1);
      await batchService.createBatch(batch2);

      final batches = await batchService.getBatchesForProduct(prodId);
      expect(batches.length, equals(2));

      await batchService.deductFifoStock(prodId, 12.0);

      final db = await DatabaseHelper.instance.database;
      final b1Map = await db.query('product_batches', where: 'id = ?', whereArgs: [b1Id]);
      final b1 = BatchModel.fromMap(b1Map.first);
      expect(b1.availableQuantity, equals(0.0));
      expect(b1.status, equals('depleted'));
    });

    test('4. Split Payment Sale & Cash Book Recording', () async {
      final now = DateTime.now().toIso8601String();
      final invNumber = await saleService.generateNextInvoiceNumber();

      final saleItem = SaleItemModel(
        productId: 1,
        quantity: 2.0,
        unitPrice: 50.0,
        totalPrice: 100.0,
      );

      final payments = [
        PaymentTransactionModel(
          referenceType: 'sale',
          referenceId: 0,
          paymentMethod: 'Cash',
          amount: 40.0,
          paymentDate: now,
          createdBy: 1,
          createdAt: now,
        ),
        PaymentTransactionModel(
          referenceType: 'sale',
          referenceId: 0,
          paymentMethod: 'PhonePe',
          amount: 60.0,
          paymentDate: now,
          createdBy: 1,
          createdAt: now,
        ),
      ];

      final sale = SaleModel(
        invoiceNumber: invNumber,
        customerId: null,
        totalAmount: 100.0,
        grandTotal: 100.0,
        paidAmount: 100.0,
        paymentStatus: 'Paid',
        paymentMethod: 'Split (Cash+PhonePe)',
        saleDate: now,
        createdBy: 1,
        createdAt: now,
        updatedAt: now,
        payments: payments,
      );

      final saleId = await saleService.createSale(sale, [saleItem]);
      expect(saleId, greaterThan(0));

      final cashBalance = await cashBookService.getCurrentCashBalance();
      expect(cashBalance, greaterThanOrEqualTo(40.0));
    });

    test('5. Customer & Supplier Udhaar Khata Ledger Entries', () async {
      final now = DateTime.now().toIso8601String();
      final custId = await CustomerService().insertCustomer(CustomerModel(name: 'Test Customer Ledger', createdAt: now, updatedAt: now));
      final suppId = await SupplierService().insertSupplier(SupplierModel(name: 'Test Supplier Ledger', createdAt: now, updatedAt: now));

      final custSuccess = await customerLedgerService.recordCustomerPayment(
        customerId: custId,
        amount: 200.0,
        paymentMethod: 'Cash',
        description: 'Advance Udhaar Payment',
        userId: 1,
      );
      expect(custSuccess, isTrue);

      final custLedger = await customerLedgerService.getLedgerForCustomer(custId);
      expect(custLedger.isNotEmpty, isTrue);

      final suppSuccess = await supplierLedgerService.recordSupplierPayment(
        supplierId: suppId,
        amount: 500.0,
        paymentMethod: 'Bank Transfer',
        description: 'Partial Purchase Payment',
        userId: 1,
      );
      expect(suppSuccess, isTrue);

      final suppLedger = await supplierLedgerService.getLedgerForSupplier(suppId);
      expect(suppLedger.isNotEmpty, isTrue);
    });
  });
}
