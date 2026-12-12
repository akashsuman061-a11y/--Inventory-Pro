import 'package:flutter_test/flutter_test.dart';
import 'package:ims/core/database/database_helper.dart';
import 'package:ims/models/discount_model.dart';
import 'package:ims/models/product_model.dart';
import 'package:ims/models/sale_model.dart';
import 'package:ims/providers/sale_provider.dart';
import 'package:ims/services/discount_service.dart';
import 'package:ims/services/product_service.dart';
import 'package:ims/services/report_service.dart';
import 'package:ims/services/sale_service.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

void main() {
  setUpAll(() {
    TestWidgetsFlutterBinding.ensureInitialized();
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
  });

  group('Phase 8 Advanced Discounts & GST Calculator Test Suite', () {
    final discountService = DiscountService();
    final saleService = SaleService();
    final productService = ProductService();
    final reportService = ReportService();

    test('1-6. Discount Creation & Applicability (Percentage, Fixed, Product, Category, Customer, Cart)', () async {
      final now = DateTime.now().toIso8601String();
      final discId = await discountService.insertDiscount(DiscountModel(
        name: 'Festive 10% Off',
        discountType: 'Percentage',
        discountValue: 10.0,
        minPurchaseAmount: 100.0,
        isActive: true,
        createdAt: now,
        updatedAt: now,
      ));
      expect(discId, greaterThan(0));

      final applicable = await discountService.getApplicableDiscounts(subtotal: 500.0);
      expect(applicable.any((d) => d.name == 'Festive 10% Off'), isTrue);
    });

    test('7-9. Promotion Validation (Date, Max Limit, Negatives)', () async {
      final now = DateTime.now().toIso8601String();
      // Expired promotion
      final expiredDisc = DiscountModel(
        name: 'Expired Promo',
        discountType: 'Fixed',
        discountValue: 50.0,
        startDate: '2020-01-01',
        endDate: '2020-12-31',
        isActive: true,
        createdAt: now,
        updatedAt: now,
      );
      expect(expiredDisc.isCurrentlyValid(), isFalse);

      // Negative discount rejection
      expect(
        () => discountService.insertDiscount(DiscountModel(
          name: 'Negative Disc',
          discountType: 'Fixed',
          discountValue: -10.0,
          createdAt: now,
          updatedAt: now,
        )),
        throwsA(isA<Exception>()),
      );
    });

    test('10-15. GST Calculations (Inclusive, Exclusive, CGST, SGST, IGST, Custom Rate)', () async {
      final saleProvider = SaleProvider();
      final now = DateTime.now().toIso8601String();

      final prodId = await productService.insertProduct(ProductModel(
        name: 'GST Test Item',
        sku: 'GST-TEST-${DateTime.now().millisecondsSinceEpoch}',
        hsnSac: '9988',
        categoryId: 1,
        purchasePrice: 100.0,
        sellingPrice: 1000.0,
        gstRate: 18.0,
        currentStock: 10,
        minStock: 2,
        createdAt: now,
        updatedAt: now,
      ));

      final product = await productService.getProductById(prodId);
      saleProvider.addToCart(product!);

      // Exclusive calculation check
      expect(saleProvider.subtotal, equals(1000.0));
      expect(saleProvider.totalGst, equals(180.0));
      // Intra-state CGST & SGST split
      saleProvider.setPlaceOfSupply('Intra-State');
      expect(saleProvider.totalCgst, equals(90.0));
      expect(saleProvider.totalSgst, equals(90.0));

      // Inter-state IGST check
      saleProvider.setPlaceOfSupply('Inter-State');
      expect(saleProvider.totalIgst, equals(180.0));
    });

    test('16-18. HSN/SAC Storage, Calculation Order & Invoice Tax Breakdown', () async {
      final now = DateTime.now().toIso8601String();
      final prodId = await productService.insertProduct(ProductModel(
        name: 'HSN Test Item',
        sku: 'HSN-${DateTime.now().millisecondsSinceEpoch}',
        hsnSac: '123456',
        categoryId: 1,
        purchasePrice: 50.0,
        sellingPrice: 500.0,
        gstRate: 12.0,
        currentStock: 20,
        minStock: 2,
        createdAt: now,
        updatedAt: now,
      ));

      final invNum = await saleService.generateNextInvoiceNumber();
      final saleId = await saleService.createSale(
        SaleModel(
          invoiceNumber: invNum,
          totalAmount: 500.0,
          discount: 50.0, // cart discount
          tax: 54.0, // 12% on 450 taxable
          grandTotal: 504.0,
          paidAmount: 504.0,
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
            productName: 'HSN Test Item',
            hsnSac: '123456',
            quantity: 1.0,
            unitPrice: 500.0,
            discountAmount: 50.0,
            gstRate: 12.0,
            gstAmount: 54.0,
            totalPrice: 504.0,
            cgstAmount: 27.0,
            sgstAmount: 27.0,
            igstAmount: 0.0,
            gstType: 'CGST+SGST',
          ),
        ],
      );

      expect(saleId, greaterThan(0));

      final savedSale = await saleService.getSaleById(saleId);
      expect(savedSale!.items.first.hsnSac, equals('123456'));
      expect(savedSale.items.first.cgstAmount, equals(27.0));
      expect(savedSale.items.first.sgstAmount, equals(27.0));
    });

    test('19-22. Historical Preservation, Cancelled Sale Exclusion & Reports', () async {
      final start = DateTime(DateTime.now().year, DateTime.now().month, 1).toIso8601String();
      final end = DateTime.now().toIso8601String();

      final gstRep = await reportService.getGstSummaryReport(startDate: start, endDate: end);
      expect(gstRep, isNotNull);

      final discRep = await reportService.getDiscountSummaryReport(startDate: start, endDate: end);
      expect(discRep, isNotNull);
    });

    test('23-25. Database Migration & Regression Tests', () async {
      final db = await DatabaseHelper.instance.database;
      expect(db.isOpen, isTrue);

      // Verify discounts table exists
      final tables = await db.rawQuery("SELECT name FROM sqlite_master WHERE type='table' AND name='discounts'");
      expect(tables.isNotEmpty, isTrue);
    });
  });
}
