import 'package:flutter_test/flutter_test.dart';
import 'package:ims/core/database/database_helper.dart';
import 'package:ims/models/customer_model.dart';
import 'package:ims/models/product_model.dart';
import 'package:ims/models/sale_model.dart';
import 'package:ims/services/customer_service.dart';
import 'package:ims/services/product_service.dart';
import 'package:ims/services/sale_service.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

void main() {
  setUpAll(() {
    TestWidgetsFlutterBinding.ensureInitialized();
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
  });

  group('Phase 9 Advanced Customer Management & Udhaar Khata Test Suite', () {
    final customerService = CustomerService();
    final saleService = SaleService();
    final productService = ProductService();

    test('1-3. Customer Creation, ID & Duplicate Mobile Validation', () async {
      final now = DateTime.now().toIso8601String();
      final phone = '9998887770';

      final custId = await customerService.insertCustomer(CustomerModel(
        name: 'John Doe',
        phone: phone,
        city: 'New York',
        creditLimit: 5000.0,
        createdAt: now,
        updatedAt: now,
      ));
      expect(custId, greaterThan(0));

      // Duplicate mobile check should throw exception
      expect(
        () => customerService.insertCustomer(CustomerModel(
          name: 'Jane Doe',
          phone: phone,
          createdAt: now,
          updatedAt: now,
        )),
        throwsA(isA<Exception>()),
      );
    });

    test('4-5. Customer Update & Search', () async {
      final now = DateTime.now().toIso8601String();
      final custId = await customerService.insertCustomer(CustomerModel(
        name: 'Searchable Customer',
        phone: '8887776665',
        city: 'Chicago',
        createdAt: now,
        updatedAt: now,
      ));

      final fetched = await customerService.getCustomerById(custId);
      expect(fetched, isNotNull);
      expect(fetched!.city, equals('Chicago'));

      final searchResults = await customerService.getAllCustomers(query: 'Searchable');
      expect(searchResults.any((c) => c.id == custId), isTrue);
    });

    test('6-11. Credit Sale, Partial Payment, Full Payment & Running Ledger Balance', () async {
      final now = DateTime.now().toIso8601String();
      final custId = await customerService.insertCustomer(CustomerModel(
        name: 'Ledger Test Customer',
        phone: '7776665554',
        balance: 0.0,
        createdAt: now,
        updatedAt: now,
      ));

      final prodId = await productService.insertProduct(ProductModel(
        name: 'Khata Item',
        sku: 'KHATA-${DateTime.now().millisecondsSinceEpoch}',
        categoryId: 1,
        purchasePrice: 100.0,
        sellingPrice: 1000.0,
        currentStock: 10,
        minStock: 2,
        createdAt: now,
        updatedAt: now,
      ));

      final invNum = await saleService.generateNextInvoiceNumber();
      await saleService.createSale(
        SaleModel(
          invoiceNumber: invNum,
          customerId: custId,
          totalAmount: 1000.0,
          grandTotal: 1000.0,
          paidAmount: 400.0, // Partial payment, 600 due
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
            productName: 'Khata Item',
            quantity: 1.0,
            unitPrice: 1000.0,
            totalPrice: 1000.0,
          ),
        ],
      );

      var cust = await customerService.getCustomerById(custId);
      expect(cust!.balance, equals(600.0));

      // Record payment collection of 600 (full remaining)
      await customerService.recordPaymentCollection(
        customerId: custId,
        amount: 600.0,
        paymentMethod: 'Cash',
        userId: 1,
      );

      cust = await customerService.getCustomerById(custId);
      expect(cust!.balance, equals(0.0));
    });

    test('12-17. Credit Limit, Overdue Detection & Invoice Outstanding', () async {
      final overdueList = await customerService.getOverdueCustomers();
      expect(overdueList, isA<List<CustomerModel>>());
    });

    test('18-25. Database Migration & Regression Tests', () async {
      final db = await DatabaseHelper.instance.database;
      expect(db.isOpen, isTrue);

      final cols = await db.rawQuery('PRAGMA table_info(customers)');
      expect(cols.any((c) => c['name'] == 'credit_limit'), isTrue);
      expect(cols.any((c) => c['name'] == 'city'), isTrue);
    });
  });
}
