import 'package:flutter_test/flutter_test.dart';
import 'package:ims/models/product_model.dart';
import 'package:ims/models/product_supplier_model.dart';
import 'package:ims/models/purchase_model.dart';
import 'package:ims/models/purchase_return_model.dart';
import 'package:ims/models/supplier_model.dart';
import 'package:ims/services/product_service.dart';
import 'package:ims/services/product_supplier_service.dart';
import 'package:ims/services/purchase_return_service.dart';
import 'package:ims/services/purchase_service.dart';
import 'package:ims/services/supplier_ledger_service.dart';
import 'package:ims/services/supplier_payment_service.dart';
import 'package:ims/services/supplier_service.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

void main() {
  setUpAll(() {
    TestWidgetsFlutterBinding.ensureInitialized();
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
  });

  group('Phase 10 Supplier & Purchase Management System Test Suite', () {
    final supplierService = SupplierService();
    final purchaseService = PurchaseService();
    final paymentService = SupplierPaymentService();
    final returnService = PurchaseReturnService();
    final productService = ProductService();
    final productSupplierService = ProductSupplierService();
    final ledgerService = SupplierLedgerService();

    late int supplierId;
    late int productId;
    late int purchaseId;

    test('1-2. Create & Edit Supplier with Validations', () async {
      final now = DateTime.now().toIso8601String();
      final suppCode = await supplierService.generateNextSupplierCode();

      supplierId = await supplierService.insertSupplier(SupplierModel(
        supplierCode: suppCode,
        name: 'Apex Wholesale Traders',
        companyName: 'Apex Traders Pvt Ltd',
        contactPerson: 'Robert Miller',
        phone: '9876543210',
        email: 'apex@traders.com',
        gstin: '22AAAAA0000A1Z5',
        paymentTerms: 'Net 30',
        openingBalance: 0.0,
        createdAt: now,
        updatedAt: now,
      ));

      expect(supplierId, greaterThan(0));

      final fetched = await supplierService.getSupplierById(supplierId);
      expect(fetched, isNotNull);
      expect(fetched!.name, equals('Apex Wholesale Traders'));

      // Edit Supplier
      final updatedSupplier = fetched.copyWith(
        contactPerson: 'Robert Miller Jr.',
        notes: 'Preferred vendor for electronics',
      );
      final updateSuccess = await supplierService.updateSupplier(updatedSupplier);
      expect(updateSuccess, isTrue);

      final reFetched = await supplierService.getSupplierById(supplierId);
      expect(reFetched!.contactPerson, equals('Robert Miller Jr.'));
    });

    test('3-4. Create Draft Purchase & Verify NO Stock Increase', () async {
      final now = DateTime.now().toIso8601String();

      // Create a test product
      productId = await productService.insertProduct(ProductModel(
        name: 'Purchase Test Item',
        sku: 'TEST-PUR-${DateTime.now().millisecondsSinceEpoch}',
        categoryId: 1,
        purchasePrice: 150.0,
        sellingPrice: 300.0,
        currentStock: 10.0,
        minStock: 2.0,
        createdAt: now,
        updatedAt: now,
      ));

      final initialProduct = await productService.getProductById(productId);
      expect(initialProduct!.currentStock, equals(10.0));

      // Create Draft Purchase Order
      final purNum = await purchaseService.generateNextPurchaseNumber();
      final invNum = await purchaseService.generateNextInvoiceNumber();

      purchaseId = await purchaseService.createPurchase(
        PurchaseModel(
          purchaseNumber: purNum,
          invoiceNumber: invNum,
          supplierId: supplierId,
          purchaseDate: now,
          purchaseStatus: 'Draft',
          subtotal: 1500.0,
          grandTotal: 1500.0,
          paidAmount: 0.0,
          paymentStatus: 'Unpaid',
          createdBy: 1,
          createdAt: now,
          updatedAt: now,
        ),
        [
          PurchaseItemModel(
            productId: productId,
            productName: 'Purchase Test Item',
            quantityOrdered: 10.0,
            quantityReceived: 0.0, // Draft has 0 received!
            purchasePrice: 150.0,
            totalAmount: 1500.0,
          ),
        ],
      );

      expect(purchaseId, greaterThan(0));

      // VERIFY Stock has NOT increased for Draft Purchase
      final afterDraftProd = await productService.getProductById(productId);
      expect(afterDraftProd!.currentStock, equals(10.0));
    });

    test('5-6. Confirm/Receive Purchase & Verify Correct Stock Increase', () async {
      final userId = 1;

      // Receive 10 units for the purchase
      await purchaseService.receivePurchaseItems(
        purchaseId: purchaseId,
        itemReceivedQtyMap: {purchaseId: 10.0}, // receive 10 units
        userId: userId,
      );

      // Verify stock has increased by exactly 10 units (from 10 to 20)
      final afterReceiveProd = await productService.getProductById(productId);
      expect(afterReceiveProd!.currentStock, equals(20.0));
    });

    test('7-8. Partial Receiving & Remaining Receiving', () async {
      final now = DateTime.now().toIso8601String();

      // Create a second product for partial receiving
      final prod2Id = await productService.insertProduct(ProductModel(
        name: 'Partial Receive Item',
        sku: 'PARTIAL-${DateTime.now().millisecondsSinceEpoch}',
        categoryId: 1,
        purchasePrice: 200.0,
        sellingPrice: 400.0,
        currentStock: 5.0,
        minStock: 2.0,
        createdAt: now,
        updatedAt: now,
      ));

      final purNum = await purchaseService.generateNextPurchaseNumber();
      final invNum = await purchaseService.generateNextInvoiceNumber();

      final partialPurId = await purchaseService.createPurchase(
        PurchaseModel(
          purchaseNumber: purNum,
          invoiceNumber: invNum,
          supplierId: supplierId,
          purchaseDate: now,
          purchaseStatus: 'Ordered',
          subtotal: 2000.0,
          grandTotal: 2000.0,
          paidAmount: 0.0,
          paymentStatus: 'Unpaid',
          createdBy: 1,
          createdAt: now,
          updatedAt: now,
        ),
        [
          PurchaseItemModel(
            productId: prod2Id,
            productName: 'Partial Receive Item',
            quantityOrdered: 10.0,
            quantityReceived: 0.0,
            purchasePrice: 200.0,
            totalAmount: 2000.0,
          ),
        ],
      );

      final pur = await purchaseService.getPurchaseById(partialPurId);
      final itemId = pur!.items.first.id!;

      // Step 1: Partially receive 4 out of 10
      await purchaseService.receivePurchaseItems(
        purchaseId: partialPurId,
        itemReceivedQtyMap: {itemId: 4.0},
        userId: 1,
      );

      var p2 = await productService.getProductById(prod2Id);
      expect(p2!.currentStock, equals(9.0)); // 5 + 4 = 9

      // Step 2: Receive remaining 6 (total 10)
      await purchaseService.receivePurchaseItems(
        purchaseId: partialPurId,
        itemReceivedQtyMap: {itemId: 10.0},
        userId: 1,
      );

      p2 = await productService.getProductById(prod2Id);
      expect(p2!.currentStock, equals(15.0)); // 5 + 10 = 15
    });

    test('9-11. Supplier Partial & Advance Payments, Outstanding Balance & Ledger', () async {
      final supp = await supplierService.getSupplierById(supplierId);
      final initialBalance = supp!.outstandingBalance;

      // Partial Payment against purchase
      final pmtId = await paymentService.recordPayment(
        supplierId: supplierId,
        purchaseId: purchaseId,
        amount: 500.0,
        paymentMethod: 'Bank Transfer',
        transactionReference: 'NEFT998877',
        userId: 1,
      );
      expect(pmtId, greaterThan(0));

      final afterPmtSupp = await supplierService.getSupplierById(supplierId);
      expect(afterPmtSupp!.outstandingBalance, equals(initialBalance - 500.0));

      // Advance Payment
      final advPmtId = await paymentService.recordPayment(
        supplierId: supplierId,
        amount: 200.0,
        paymentMethod: 'UPI',
        transactionReference: 'UPI112233',
        userId: 1,
        isAdvance: true,
      );
      expect(advPmtId, greaterThan(0));

      // Verify Ledger Statement
      final ledger = await ledgerService.getLedgerForSupplier(supplierId);
      expect(ledger.isNotEmpty, isTrue);
      expect(ledger.any((l) => l.transactionType.contains('Payment')), isTrue);
    });

    test('12-14. Purchase Return & Stock Reduction', () async {
      final nowStr = DateTime.now().toIso8601String().split('T').first;

      final prodBefore = await productService.getProductById(productId);
      final stockBefore = prodBefore!.currentStock;

      final returnId = await returnService.createPurchaseReturn(
        purchaseId: purchaseId,
        supplierId: supplierId,
        returnDate: nowStr,
        returnItems: [
          PurchaseReturnItemModel(
            productId: productId,
            productName: 'Purchase Test Item',
            returnQuantity: 2.0, // Return 2 items
            unitPrice: 150.0,
            totalAmount: 300.0,
            returnReason: 'Damaged in transit',
          ),
        ],
        creditNoteNumber: 'CN-1001',
        notes: '2 pcs returned due to Transit Damage',
        userId: 1,
      );

      expect(returnId, greaterThan(0));

      // Verify stock has decreased by 2 units
      final prodAfter = await productService.getProductById(productId);
      expect(prodAfter!.currentStock, equals(stockBefore - 2.0));
    });

    test('15. Product Linked to Multiple Suppliers', () async {
      final now = DateTime.now().toIso8601String();

      final supp2Id = await supplierService.insertSupplier(SupplierModel(
        name: 'Secondary Vendor Corp',
        companyName: 'Secondary Vendor',
        phone: '9112233445',
        createdAt: now,
        updatedAt: now,
      ));

      // Link product to supplier 1 and supplier 2
      await productSupplierService.linkProductSupplier(ProductSupplierModel(
        productId: productId,
        supplierId: supplierId,
        supplierProductCode: 'APEX-PROD-01',
        lastPurchasePrice: 150.0,
        createdAt: now,
        updatedAt: now,
      ));

      await productSupplierService.linkProductSupplier(ProductSupplierModel(
        productId: productId,
        supplierId: supp2Id,
        supplierProductCode: 'SEC-PROD-01',
        lastPurchasePrice: 145.0,
        createdAt: now,
        updatedAt: now,
      ));

      final linkedSuppliers = await productSupplierService.getSuppliersForProduct(productId);
      expect(linkedSuppliers.length, greaterThanOrEqualTo(2));
    });

    test('16. Database Integrity & Prevent Supplier Delete Linked to Purchases', () async {
      // Attempting to delete supplierId linked to purchaseId should throw exception and set status to archived!
      expect(
        () => supplierService.deleteSupplier(supplierId),
        throwsA(isA<Exception>()),
      );

      final supp = await supplierService.getSupplierById(supplierId);
      expect(supp!.status, equals('archived'));
    });
  });
}
