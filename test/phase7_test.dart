import 'package:flutter_test/flutter_test.dart';
import 'package:ims/core/database/database_helper.dart';
import 'package:ims/models/batch_model.dart';
import 'package:ims/models/customer_model.dart';
import 'package:ims/models/payment_transaction_model.dart';
import 'package:ims/models/product_model.dart';
import 'package:ims/models/sale_model.dart';
import 'package:ims/services/batch_service.dart';
import 'package:ims/services/customer_service.dart';
import 'package:ims/services/invoice_pdf_service.dart';
import 'package:ims/services/product_service.dart';
import 'package:ims/services/sale_service.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

void main() {
  setUpAll(() {
    TestWidgetsFlutterBinding.ensureInitialized();
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
  });

  group('Phase 7 POS & Advanced Billing Test Suite', () {
    final saleService = SaleService();
    final productService = ProductService();
    final batchService = BatchService();
    final customerService = CustomerService();

    test('1. Invoice Number Generation & Uniqueness', () async {
      final inv1 = await saleService.generateNextInvoiceNumber();
      final inv2 = await saleService.generateNextInvoiceNumber();
      expect(inv1, isNotEmpty);
      expect(inv2, isNotEmpty);
      expect(inv1 != inv2, isTrue);
    });

    test('2. Product Search & Barcode Lookup', () async {
      final now = DateTime.now().toIso8601String();
      final barcodeVal = '890${DateTime.now().millisecondsSinceEpoch}';
      final prodId = await productService.insertProduct(ProductModel(
        name: 'POS Barcode Item',
        sku: 'POS-SKU-$barcodeVal',
        barcode: barcodeVal,
        categoryId: 1,
        purchasePrice: 40.0,
        sellingPrice: 80.0,
        gstRate: 18.0,
        currentStock: 50,
        minStock: 5,
        createdAt: now,
        updatedAt: now,
      ));
      expect(prodId, greaterThan(0));

      final found = await productService.getProductByBarcode(barcodeVal);
      expect(found, isNotNull);
      expect(found!.id, equals(prodId));
      expect(found.gstRate, equals(18.0));
    });

    test('3. Expired Batch Exclusion & FIFO/FEFO Allocation', () async {
      final now = DateTime.now().toIso8601String();
      final prodId = await productService.insertProduct(ProductModel(
        name: 'Batch Test Product',
        sku: 'BATCH-PROD-${DateTime.now().millisecondsSinceEpoch}',
        categoryId: 1,
        purchasePrice: 10.0,
        sellingPrice: 20.0,
        currentStock: 30,
        minStock: 5,
        createdAt: now,
        updatedAt: now,
      ));

      // Expired batch
      await batchService.createBatch(BatchModel(
        productId: prodId,
        batchNumber: 'EXP-001',
        expiryDate: '2021-01-01',
        purchasePrice: 10.0,
        wholesalePrice: 15.0,
        retailPrice: 20.0,
        availableQuantity: 15.0,
        createdAt: now,
        updatedAt: now,
      ));

      // Valid future batch
      await batchService.createBatch(BatchModel(
        productId: prodId,
        batchNumber: 'VAL-002',
        expiryDate: '2029-12-31',
        purchasePrice: 10.0,
        wholesalePrice: 15.0,
        retailPrice: 20.0,
        availableQuantity: 15.0,
        createdAt: now,
        updatedAt: now,
      ));

      final eligible = await batchService.getEligibleBatchesForSale(prodId);
      expect(eligible.any((b) => b.batchNumber == 'EXP-001'), isFalse);
      expect(eligible.any((b) => b.batchNumber == 'VAL-002'), isTrue);
    });

    test('4. Walk-in Cash Sale & GST Calculation', () async {
      final now = DateTime.now().toIso8601String();
      final prodId = await productService.insertProduct(ProductModel(
        name: 'WalkIn GST Item',
        sku: 'GST-ITEM-${DateTime.now().millisecondsSinceEpoch}',
        categoryId: 1,
        purchasePrice: 50.0,
        sellingPrice: 100.0,
        gstRate: 12.0,
        currentStock: 100,
        minStock: 5,
        createdAt: now,
        updatedAt: now,
      ));

      final invNum = await saleService.generateNextInvoiceNumber();
      final unitPrice = 100.0;
      final qty = 2.0;
      final subtotal = unitPrice * qty; // 200.0
      final gstAmount = subtotal * 0.12; // 24.0
      final grandTotal = subtotal + gstAmount; // 224.0

      final saleId = await saleService.createSale(
        SaleModel(
          invoiceNumber: invNum,
          customerId: null,
          totalAmount: subtotal,
          discount: 0.0,
          tax: gstAmount,
          grandTotal: grandTotal,
          paidAmount: grandTotal,
          paymentStatus: 'Paid',
          paymentMethod: 'Cash',
          saleDate: now,
          createdBy: 1,
          createdAt: now,
          updatedAt: now,
        ),
        [
          SaleItemModel(
            productId: prodId,
            productName: 'WalkIn GST Item',
            productSku: 'GST-ITEM-01',
            quantity: qty,
            unitPrice: unitPrice,
            gstRate: 12.0,
            gstAmount: gstAmount,
            totalPrice: grandTotal,
          ),
        ],
      );

      expect(saleId, greaterThan(0));

      final fetchedSale = await saleService.getSaleById(saleId);
      expect(fetchedSale, isNotNull);
      expect(fetchedSale!.grandTotal, equals(224.0));
      expect(fetchedSale.paymentStatus, equals('Paid'));
      expect(fetchedSale.customerName, isNull);
    });

    test('5. Customer Credit Sale & Customer Ledger Update', () async {
      final now = DateTime.now().toIso8601String();
      final custId = await customerService.insertCustomer(CustomerModel(
        name: 'Udhaar Customer',
        phone: '9876543210',
        balance: 0.0,
        createdAt: now,
        updatedAt: now,
      ));

      final prodId = await productService.insertProduct(ProductModel(
        name: 'Credit Test Item',
        sku: 'CR-ITEM-${DateTime.now().millisecondsSinceEpoch}',
        categoryId: 1,
        purchasePrice: 200.0,
        sellingPrice: 500.0,
        gstRate: 0.0,
        currentStock: 50,
        minStock: 5,
        createdAt: now,
        updatedAt: now,
      ));

      final invNum = await saleService.generateNextInvoiceNumber();
      final grandTotal = 500.0;
      final paidAmount = 200.0; // Partial payment, 300 credit due

      final saleId = await saleService.createSale(
        SaleModel(
          invoiceNumber: invNum,
          customerId: custId,
          totalAmount: 500.0,
          discount: 0.0,
          tax: 0.0,
          grandTotal: grandTotal,
          paidAmount: paidAmount,
          paymentStatus: 'Partially Paid',
          paymentMethod: 'Split',
          saleDate: now,
          createdBy: 1,
          createdAt: now,
          updatedAt: now,
        ),
        [
          SaleItemModel(
            productId: prodId,
            productName: 'Credit Test Item',
            quantity: 1.0,
            unitPrice: 500.0,
            totalPrice: 500.0,
          ),
        ],
      );

      expect(saleId, greaterThan(0));

      final db = await DatabaseHelper.instance.database;
      final custMaps = await db.query('customers', where: 'id = ?', whereArgs: [custId]);
      final customer = CustomerModel.fromMap(custMaps.first);
      expect(customer.balance, equals(300.0));
    });

    test('6. Split Payment & Cash Book Update (Physical Cash Only)', () async {
      final now = DateTime.now().toIso8601String();
      final prodId = await productService.insertProduct(ProductModel(
        name: 'Split Test Item',
        sku: 'SPLIT-${DateTime.now().millisecondsSinceEpoch}',
        categoryId: 1,
        purchasePrice: 100.0,
        sellingPrice: 1000.0,
        currentStock: 20,
        minStock: 2,
        createdAt: now,
        updatedAt: now,
      ));

      final invNum = await saleService.generateNextInvoiceNumber();
      final saleId = await saleService.createSale(
        SaleModel(
          invoiceNumber: invNum,
          customerId: null,
          totalAmount: 1000.0,
          grandTotal: 1000.0,
          paidAmount: 1000.0,
          paymentStatus: 'Paid',
          paymentMethod: 'Split',
          saleDate: now,
          createdBy: 1,
          createdAt: now,
          updatedAt: now,
          payments: [
            PaymentTransactionModel(
              referenceType: 'sale',
              referenceId: 0,
              paymentMethod: 'Cash',
              amount: 400.0,
              paymentDate: now,
              createdBy: 1,
              createdAt: now,
            ),
            PaymentTransactionModel(
              referenceType: 'sale',
              referenceId: 0,
              paymentMethod: 'UPI',
              amount: 300.0,
              paymentDate: now,
              createdBy: 1,
              createdAt: now,
            ),
            PaymentTransactionModel(
              referenceType: 'sale',
              referenceId: 0,
              paymentMethod: 'Card',
              amount: 300.0,
              paymentDate: now,
              createdBy: 1,
              createdAt: now,
            ),
          ],
        ),
        [
          SaleItemModel(
            productId: prodId,
            productName: 'Split Test Item',
            quantity: 1.0,
            unitPrice: 1000.0,
            totalPrice: 1000.0,
          ),
        ],
      );

      expect(saleId, greaterThan(0));
      // Cash book should record only physical cash (400), not UPI or Card
      final db = await DatabaseHelper.instance.database;
      final cashBookRows = await db.query(
        'cash_book',
        where: 'reference_type = ? AND reference_id = ?',
        whereArgs: ['sale', saleId],
      );
      expect(cashBookRows.length, equals(1));
      expect((cashBookRows.first['amount'] as num).toDouble(), equals(400.0));
    });

    test('7. Duplicate Checkout Prevention', () async {
      final now = DateTime.now().toIso8601String();
      final prodId = await productService.insertProduct(ProductModel(
        name: 'Dup Test Item',
        sku: 'DUP-${DateTime.now().millisecondsSinceEpoch}',
        categoryId: 1,
        purchasePrice: 10.0,
        sellingPrice: 50.0,
        currentStock: 10,
        minStock: 2,
        createdAt: now,
        updatedAt: now,
      ));

      final invNum = await saleService.generateNextInvoiceNumber();
      final saleModel = SaleModel(
        invoiceNumber: invNum,
        customerId: null,
        totalAmount: 50.0,
        grandTotal: 50.0,
        paidAmount: 50.0,
        paymentStatus: 'Paid',
        paymentMethod: 'Cash',
        saleDate: now,
        createdBy: 1,
        createdAt: now,
        updatedAt: now,
      );
      final items = [
        SaleItemModel(
          productId: prodId,
          productName: 'Dup Test Item',
          quantity: 1.0,
          unitPrice: 50.0,
          totalPrice: 50.0,
        ),
      ];

      await saleService.createSale(saleModel, items);

      // Attempting same invoice number should throw exception
      expect(
        () => saleService.createSale(saleModel, items),
        throwsA(isA<Exception>()),
      );
    });

    test('8. PDF Invoice Generation', () async {
      final now = DateTime.now().toIso8601String();
      final sale = SaleModel(
        id: 999,
        invoiceNumber: 'INV-TEST-PDF',
        totalAmount: 1000.0,
        tax: 180.0,
        grandTotal: 1180.0,
        paidAmount: 1180.0,
        paymentStatus: 'Paid',
        paymentMethod: 'Cash',
        saleDate: now,
        createdBy: 1,
        createdAt: now,
        updatedAt: now,
        items: [
          SaleItemModel(
            productId: 1,
            productName: 'Sample PDF Item',
            quantity: 2.0,
            unitPrice: 500.0,
            totalPrice: 1000.0,
            gstRate: 18.0,
            gstAmount: 180.0,
          ),
        ],
      );

      final pdfBytes = await InvoicePdfService.generateInvoicePdf(
        sale: sale,
        business: BusinessProfileInfo(
          name: 'Test Store',
          email: 'test@store.com',
          phone: '1234567890',
          address: '123 Market St',
          gstin: '29ABCDE1234F1Z5',
        ),
        currencySymbol: 'Rs.',
        paperFormat: 'a4',
      );
      expect(pdfBytes, isNotEmpty);

      final thermalBytes = await InvoicePdfService.generateInvoicePdf(
        sale: sale,
        business: BusinessProfileInfo(
          name: 'Test Store',
          email: 'test@store.com',
          phone: '1234567890',
          address: '123 Market St',
          gstin: '29ABCDE1234F1Z5',
        ),
        currencySymbol: 'Rs.',
        paperFormat: 'thermal_80',
      );
      expect(thermalBytes, isNotEmpty);
    });

    test('9. Sale History & Filtering', () async {
      final sales = await saleService.getAllSales(statusFilter: 'Paid');
      expect(sales, isA<List<SaleModel>>());
    });

    test('10. Sale Cancellation & Stock/Ledger Restoration', () async {
      final now = DateTime.now().toIso8601String();
      final prodId = await productService.insertProduct(ProductModel(
        name: 'Cancel Test Product',
        sku: 'CANCEL-PROD-${DateTime.now().millisecondsSinceEpoch}',
        categoryId: 1,
        purchasePrice: 100.0,
        sellingPrice: 200.0,
        currentStock: 10,
        minStock: 2,
        createdAt: now,
        updatedAt: now,
      ));

      final invNum = await saleService.generateNextInvoiceNumber();
      final saleId = await saleService.createSale(
        SaleModel(
          invoiceNumber: invNum,
          customerId: null,
          totalAmount: 200.0,
          grandTotal: 200.0,
          paidAmount: 200.0,
          paymentStatus: 'Paid',
          paymentMethod: 'Cash',
          saleDate: now,
          createdBy: 1,
          createdAt: now,
          updatedAt: now,
        ),
        [
          SaleItemModel(
            productId: prodId,
            productName: 'Cancel Test Product',
            quantity: 3.0,
            unitPrice: 200.0,
            totalPrice: 600.0,
          ),
        ],
      );

      // Stock should be 10 - 3 = 7
      var prod = await productService.getProductById(prodId);
      expect(prod!.currentStock, equals(7.0));

      // Cancel sale
      final success = await saleService.cancelSale(saleId, 1);
      expect(success, isTrue);

      // Stock should be restored to 10
      prod = await productService.getProductById(prodId);
      expect(prod!.currentStock, equals(10.0));

      // Status should be Cancelled
      final cancelledSale = await saleService.getSaleById(saleId);
      expect(cancelledSale!.paymentStatus, equals('Cancelled'));
    });
  });
}
