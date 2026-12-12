import 'dart:io';
import 'package:flutter/foundation.dart';
import 'package:path/path.dart';
import 'package:path_provider/path_provider.dart';
import 'package:sqflite/sqflite.dart' show ConflictAlgorithm;
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:sqflite_common_ffi_web/sqflite_ffi_web.dart';
import '../constants/app_constants.dart';
import '../utils/password_hasher.dart';

class DatabaseHelper {
  static final DatabaseHelper instance = DatabaseHelper._init();
  static Database? _database;
  static Future<Database>? _initFuture;

  DatabaseHelper._init();

  Future<Database> get database async {
    if (_database != null && _database!.isOpen) return _database!;
    _initFuture ??= _initDB(AppConstants.dbName);
    _database = await _initFuture;
    return _database!;
  }

  Future<Database> _initDB(String filePath) async {
    String path;
    if (kIsWeb) {
      databaseFactory = databaseFactoryFfiWeb;
      path = filePath;
    } else if (Platform.isWindows || Platform.isLinux || Platform.isMacOS) {
      sqfliteFfiInit();
      databaseFactory = databaseFactoryFfi;
      try {
        final docsDir = await getApplicationDocumentsDirectory();
        path = join(docsDir.path, AppConstants.appName, filePath);
        final file = File(path);
        if (!await file.parent.exists()) {
          await file.parent.create(recursive: true);
        }
      } catch (_) {
        path = filePath;
      }
    } else {
      final dbPath = await getDatabasesPath();
      path = join(dbPath, filePath);
    }

    return await openDatabase(
      path,
      version: AppConstants.dbVersion,
      onCreate: _createDB,
      onUpgrade: _onUpgrade,
      onConfigure: _onConfigure,
      onOpen: (db) async {
        await db.execute('''
          CREATE TABLE IF NOT EXISTS notifications (
            id INTEGER PRIMARY KEY AUTOINCREMENT,
            user_id INTEGER NOT NULL,
            title TEXT NOT NULL,
            message TEXT NOT NULL,
            type TEXT NOT NULL,
            is_read INTEGER NOT NULL DEFAULT 0,
            created_at TEXT NOT NULL
          )
        ''');
        await db.execute('''
          CREATE TABLE IF NOT EXISTS damaged_stock_logs (
            id INTEGER PRIMARY KEY AUTOINCREMENT,
            product_id INTEGER NOT NULL,
            product_name TEXT,
            quantity REAL NOT NULL,
            reason TEXT NOT NULL,
            notes TEXT,
            reported_by INTEGER,
            reported_by_name TEXT,
            created_at TEXT
          )
        ''');
        try {
          await db.execute("UPDATE categories SET image_path = 'https://images.unsplash.com/photo-1523275335684-37898b6baf30?w=400&auto=format&fit=crop' WHERE image_path IS NULL OR image_path = ''");
        } catch (_) {}

        try {
          final countRes = await db.rawQuery('SELECT COUNT(*) as cnt FROM products WHERE is_deleted = 0');
          final count = (countRes.first['cnt'] as num? ?? 0).toInt();
          if (count == 0) {
            await _seedDefaultData(db);
          }
        } catch (_) {}

        try {
          final poCountRes = await db.rawQuery('SELECT COUNT(*) as cnt FROM purchase_orders');
          final poCount = (poCountRes.first['cnt'] as num? ?? 0).toInt();
          if (poCount == 0) {
            final now = DateTime.now().toIso8601String();
            final poId = await db.insert('purchase_orders', {
              'order_number': 'PO-1001',
              'supplier_id': 1,
              'status': 'ordered',
              'expected_arrival_date': DateTime.now().add(const Duration(days: 3)).toIso8601String().substring(0, 10),
              'total_amount': 1500.0,
              'created_by': 1,
              'created_at': now,
              'updated_at': now,
            });

            final prods = await db.query('products', limit: 2);
            for (var p in prods) {
              final prodId = p['id'] as int;
              final price = (p['purchase_price'] as num? ?? 10.0).toDouble();
              await db.insert('purchase_order_items', {
                'purchase_order_id': poId,
                'product_id': prodId,
                'ordered_qty': 50.0,
                'received_qty': 0.0,
                'damaged_qty': 0.0,
                'purchase_price': price > 0 ? price : 25.0,
              });
            }
          }
        } catch (_) {}
      },
    );
  }

  Future<void> _onConfigure(Database db) async {
    if (!kIsWeb) {
      await db.execute('PRAGMA foreign_keys = ON');
    }
  }

  Future<void> _createDB(Database db, int version) async {
    const idType = 'INTEGER PRIMARY KEY AUTOINCREMENT';
    const textType = 'TEXT NOT NULL';
    const textNullable = 'TEXT';
    const intType = 'INTEGER NOT NULL';
    const intNullable = 'INTEGER';
    const intDefaultZero = 'INTEGER NOT NULL DEFAULT 0';
    const doubleType = 'REAL NOT NULL';
    const doubleDefaultZero = 'REAL NOT NULL DEFAULT 0.0';

    // 1. Roles table
    await db.execute('''
      CREATE TABLE roles (
        id $idType,
        name $textType UNIQUE,
        description $textNullable,
        created_at $textType
      )
    ''');

    // 2. User Permissions table
    await db.execute('''
      CREATE TABLE user_permissions (
        id $idType,
        role_id $intType,
        permission_key $textType,
        FOREIGN KEY (role_id) REFERENCES roles (id) ON DELETE CASCADE
      )
    ''');

    // 3. Users table
    await db.execute('''
      CREATE TABLE users (
        id $idType,
        name $textType,
        email $textType UNIQUE,
        password_hash $textType,
        salt $textType,
        role_id $intType,
        phone $textNullable,
        status $textType DEFAULT 'active',
        created_at $textType,
        updated_at $textType,
        FOREIGN KEY (role_id) REFERENCES roles (id)
      )
    ''');

    // 4. Categories table
    await db.execute('''
      CREATE TABLE categories (
        id $idType,
        name $textType UNIQUE,
        description $textNullable,
        icon_name $textNullable,
        image_path $textNullable,
        parent_id $intNullable,
        is_deleted $intDefaultZero,
        created_at $textType,
        updated_at $textType,
        FOREIGN KEY (parent_id) REFERENCES categories (id)
      )
    ''');

    // 5. Products table (with Phase 2 & Phase 4 columns)
    await db.execute('''
      CREATE TABLE products (
        id $idType,
        name $textType,
        sku $textType UNIQUE,
        barcode $textNullable,
        hsn_sac $textNullable,
        category_id $intType,
        subcategory_id $intNullable,
        parent_product_id $intNullable,
        variant_name $textNullable,
        purchase_price $doubleType,
        selling_price $doubleType,
        wholesale_price $doubleDefaultZero,
        gst_rate $doubleDefaultZero,
        brand $textNullable,
        current_stock $doubleDefaultZero,
        min_stock $doubleDefaultZero,
        unit $textType DEFAULT 'pcs',
        description $textNullable,
        image_path $textNullable,
        status $textType DEFAULT 'active',
        is_deleted $intDefaultZero,
        created_at $textType,
        updated_at $textType,
        FOREIGN KEY (category_id) REFERENCES categories (id),
        FOREIGN KEY (subcategory_id) REFERENCES categories (id),
        FOREIGN KEY (parent_product_id) REFERENCES products (id) ON DELETE CASCADE
      )
    ''');

    // Indexes for products
    await db.execute('CREATE INDEX idx_products_sku ON products(sku)');
    await db.execute('CREATE INDEX idx_products_barcode ON products(barcode)');
    await db.execute('CREATE INDEX idx_products_category ON products(category_id)');

    // 6. Suppliers table
    await db.execute('''
      CREATE TABLE suppliers (
        id $idType,
        name $textType,
        company_name $textNullable,
        phone $textNullable,
        email $textNullable,
        address $textNullable,
        gst_number $textNullable,
        balance $doubleDefaultZero,
        is_deleted $intDefaultZero,
        created_at $textType,
        updated_at $textType
      )
    ''');

    // 7. Customers table
    await db.execute('''
      CREATE TABLE customers (
        id $idType,
        name $textType,
        phone $textNullable,
        alternate_mobile $textNullable,
        email $textNullable,
        address $textNullable,
        city $textNullable,
        state $textNullable,
        pincode $textNullable,
        gstin $textNullable,
        customer_type $textType DEFAULT 'Regular',
        opening_balance $doubleDefaultZero,
        credit_limit $doubleDefaultZero,
        notes $textNullable,
        is_active INTEGER NOT NULL DEFAULT 1,
        balance $doubleDefaultZero,
        is_deleted $intDefaultZero,
        created_at $textType,
        updated_at $textType
      )
    ''');

    // 8. Purchases table
    await db.execute('''
      CREATE TABLE purchases (
        id $idType,
        purchase_number $textNullable,
        invoice_number $textType UNIQUE,
        supplier_id $intType,
        supplier_invoice_number $textNullable,
        total_amount $doubleType,
        subtotal $doubleDefaultZero,
        discount $doubleDefaultZero,
        taxable_amount $doubleDefaultZero,
        tax $doubleDefaultZero,
        shipping_charges $doubleDefaultZero,
        additional_charges $doubleDefaultZero,
        grand_total $doubleType,
        paid_amount $doubleDefaultZero,
        purchase_status $textType DEFAULT 'Received',
        payment_status $textType,
        payment_method $textType,
        purchase_date $textType,
        expected_delivery_date $textNullable,
        received_date $textNullable,
        notes $textNullable,
        created_by $intType,
        created_at $textType,
        updated_at $textType,
        FOREIGN KEY (supplier_id) REFERENCES suppliers (id),
        FOREIGN KEY (created_by) REFERENCES users (id)
      )
    ''');

    // 9. Purchase Items table
    await db.execute('''
      CREATE TABLE purchase_items (
        id $idType,
        purchase_id $intType,
        product_id $intType,
        quantity $doubleType,
        quantity_ordered $doubleDefaultZero,
        quantity_received $doubleDefaultZero,
        unit_price $doubleType,
        purchase_price $doubleDefaultZero,
        discount $doubleDefaultZero,
        gst_rate $doubleDefaultZero,
        tax_amount $doubleDefaultZero,
        total_amount $doubleType,
        total_price $doubleType,
        FOREIGN KEY (purchase_id) REFERENCES purchases (id) ON DELETE CASCADE,
        FOREIGN KEY (product_id) REFERENCES products (id)
      )
    ''');

    // 10. Sales table
    await db.execute('''
      CREATE TABLE sales (
        id $idType,
        invoice_number $textType UNIQUE,
        customer_id $intNullable,
        total_amount $doubleType,
        discount $doubleDefaultZero,
        tax $doubleDefaultZero,
        grand_total $doubleType,
        paid_amount $doubleDefaultZero,
        payment_status $textType,
        payment_method $textType,
        sale_date $textType,
        notes $textNullable,
        pricing_type $textType DEFAULT 'Retail',
        created_by $intType,
        created_at $textType,
        updated_at $textType,
        FOREIGN KEY (customer_id) REFERENCES customers (id),
        FOREIGN KEY (created_by) REFERENCES users (id)
      )
    ''');

    // 11. Sale Items table
    await db.execute('''
      CREATE TABLE sale_items (
        id $idType,
        sale_id $intType,
        product_id $intType,
        quantity $doubleType,
        unit_price $doubleType,
        total_price $doubleType,
        gst_rate $doubleDefaultZero,
        gst_amount $doubleDefaultZero,
        discount_amount $doubleDefaultZero,
        batch_id $intNullable,
        batch_number $textNullable,
        hsn_sac $textNullable,
        cgst_amount $doubleDefaultZero,
        sgst_amount $doubleDefaultZero,
        igst_amount $doubleDefaultZero,
        gst_type $textType DEFAULT 'CGST+SGST',
        FOREIGN KEY (sale_id) REFERENCES sales (id) ON DELETE CASCADE,
        FOREIGN KEY (product_id) REFERENCES products (id)
      )
    ''');

    // 23. Discounts table (Phase 8)
    await db.execute('''
      CREATE TABLE discounts (
        id $idType,
        name $textType,
        discount_type $textType,
        discount_value $doubleType,
        start_date $textNullable,
        end_date $textNullable,
        min_purchase_amount $doubleDefaultZero,
        max_discount_limit REAL,
        applicable_products $textNullable,
        applicable_categories $textNullable,
        applicable_customers $textNullable,
        is_active $intDefaultZero,
        created_at $textType,
        updated_at $textType
      )
    ''');

    // 12. Warehouses table
    await db.execute('''
      CREATE TABLE warehouses (
        id $idType,
        name $textType,
        location $textNullable,
        is_default $intDefaultZero,
        created_at $textType
      )
    ''');

    // App Drafts table for unfinished work
    await db.execute('''
      CREATE TABLE IF NOT EXISTS app_drafts (
        id $idType,
        draft_type $textType,
        title $textNullable,
        payload_json $textType,
        updated_at $textType
      )
    ''');

    // 13. Stock Transactions table (Phase 6 Enhanced Audit Trail)
    await db.execute('''
      CREATE TABLE stock_transactions (
        id $idType,
        product_id $intType,
        batch_id $intNullable,
        batch_number $textNullable,
        transaction_type $textType,
        quantity $doubleType,
        quantity_in $doubleDefaultZero,
        quantity_out $doubleDefaultZero,
        previous_balance $doubleDefaultZero,
        new_balance $doubleDefaultZero,
        reference_type $textNullable,
        reference_id $intNullable,
        notes $textNullable,
        warehouse_id $intNullable,
        created_by $intType,
        created_at $textType,
        FOREIGN KEY (product_id) REFERENCES products (id),
        FOREIGN KEY (batch_id) REFERENCES product_batches (id) ON DELETE SET NULL,
        FOREIGN KEY (warehouse_id) REFERENCES warehouses (id),
        FOREIGN KEY (created_by) REFERENCES users (id)
      )
    ''');

    // 14. Expense Categories table
    await db.execute('''
      CREATE TABLE expense_categories (
        id $idType,
        name $textType UNIQUE,
        description $textNullable,
        created_at $textType
      )
    ''');

    // 15. Expenses table
    await db.execute('''
      CREATE TABLE expenses (
        id $idType,
        category_id $intType,
        amount $doubleType,
        expense_date $textType,
        payment_method $textType,
        description $textNullable,
        created_by $intType,
        created_at $textType,
        updated_at $textType,
        FOREIGN KEY (category_id) REFERENCES expense_categories (id),
        FOREIGN KEY (created_by) REFERENCES users (id)
      )
    ''');

    // 16. App Settings table
    await db.execute('''
      CREATE TABLE app_settings (
        key $textType PRIMARY KEY,
        value $textNullable
      )
    ''');

    // Phase 7 POS: GST columns in sale_items
    // Phase 7 POS: round_off in sales
    await db.execute(
      'ALTER TABLE sales ADD COLUMN round_off REAL NOT NULL DEFAULT 0.0',
    );
    // 22. Invoice Sequence table (atomic, transactional invoice numbering)
    await db.execute('''
      CREATE TABLE invoice_sequence (
        id INTEGER PRIMARY KEY,
        prefix TEXT NOT NULL DEFAULT 'INV',
        last_number INTEGER NOT NULL DEFAULT 0
      )
    ''');
    await db.insert('invoice_sequence', {'id': 1, 'prefix': 'INV', 'last_number': 0});

    // Create Phase 2 Tables
    await _createPhase2Tables(db);
    await _createEnterpriseTables(db);

    // Upgrade to Version 9 (Supplier & Purchase Management Tables & Columns)
    await _upgradeToVersion9(db);

    // Seed default data
    await _seedDefaultData(db);
  }

  Future<void> _createPhase2Tables(Database db) async {
    const idType = 'INTEGER PRIMARY KEY AUTOINCREMENT';
    const textType = 'TEXT NOT NULL';
    const textNullable = 'TEXT';
    const intType = 'INTEGER NOT NULL';
    const intNullable = 'INTEGER';
    const doubleType = 'REAL NOT NULL';
    const doubleDefaultZero = 'REAL NOT NULL DEFAULT 0.0';

    // 17. Product Batches table
    await db.execute('''
      CREATE TABLE IF NOT EXISTS product_batches (
        id $idType,
        product_id $intType,
        batch_number $textType,
        manufacturing_date $textNullable,
        expiry_date $textNullable,
        purchase_price $doubleDefaultZero,
        wholesale_price $doubleDefaultZero,
        retail_price $doubleDefaultZero,
        available_quantity $doubleDefaultZero,
        status $textType DEFAULT 'active',
        created_at $textType,
        updated_at $textType,
        FOREIGN KEY (product_id) REFERENCES products (id) ON DELETE CASCADE
      )
    ''');
    await db.execute('CREATE INDEX IF NOT EXISTS idx_batches_prod_num ON product_batches(product_id, batch_number)');
    await db.execute('CREATE INDEX IF NOT EXISTS idx_batches_expiry ON product_batches(expiry_date)');

    // 18. Payment Transactions table
    await db.execute('''
      CREATE TABLE IF NOT EXISTS payment_transactions (
        id $idType,
        reference_type $textType,
        reference_id $intType,
        payment_method $textType,
        amount $doubleType,
        transaction_reference $textNullable,
        payment_date $textType,
        created_by $intType,
        created_at $textType,
        status $textType DEFAULT 'Completed',
        notes $textNullable,
        invoice_number $textNullable,
        party_name $textNullable,
        reversal_reason $textNullable,
        reversal_date $textNullable,
        allocated_invoices $textNullable,
        FOREIGN KEY (created_by) REFERENCES users (id)
      )
    ''');
    await db.execute('CREATE INDEX IF NOT EXISTS idx_payments_ref ON payment_transactions(reference_type, reference_id)');

    // 18b. Payment Reconciliation table
    await db.execute('''
      CREATE TABLE IF NOT EXISTS payment_reconciliation (
        id $idType,
        payment_transaction_id $intNullable,
        external_reference $textNullable,
        amount $doubleType,
        reference_date $textType,
        match_status $textType DEFAULT 'Unmatched',
        difference $doubleType DEFAULT 0.0,
        notes $textNullable,
        created_at $textType
      )
    ''');

    // 18c. Payment Methods Config table
    await db.execute('''
      CREATE TABLE IF NOT EXISTS payment_methods_config (
        id $idType,
        method_name $textType UNIQUE,
        is_active $intType DEFAULT 1,
        requires_reference $intType DEFAULT 0
      )
    ''');

    // 19. Customer Ledger table
    await db.execute('''
      CREATE TABLE IF NOT EXISTS customer_ledger (
        id $idType,
        customer_id $intType,
        transaction_type $textType,
        amount $doubleType,
        reference_id $intNullable,
        description $textNullable,
        balance_after $doubleType,
        transaction_date $textType,
        created_at $textType,
        FOREIGN KEY (customer_id) REFERENCES customers (id) ON DELETE CASCADE
      )
    ''');
    await db.execute('CREATE INDEX IF NOT EXISTS idx_cust_ledger_cust ON customer_ledger(customer_id)');

    // 20. Supplier Ledger table
    await db.execute('''
      CREATE TABLE IF NOT EXISTS supplier_ledger (
        id $idType,
        supplier_id $intType,
        transaction_type $textType,
        amount $doubleType,
        reference_id $intNullable,
        description $textNullable,
        balance_after $doubleType,
        transaction_date $textType,
        created_at $textType,
        FOREIGN KEY (supplier_id) REFERENCES suppliers (id) ON DELETE CASCADE
      )
    ''');
    await db.execute('CREATE INDEX IF NOT EXISTS idx_supp_ledger_supp ON supplier_ledger(supplier_id)');

    // 21. Cash Book table
    await db.execute('''
      CREATE TABLE IF NOT EXISTS cash_book (
        id $idType,
        entry_date $textType,
        entry_type $textType,
        amount $doubleType,
        reference_type $textNullable,
        reference_id $intNullable,
        description $textNullable,
        running_cash_balance $doubleType,
        created_by $intType,
        created_at $textType,
        FOREIGN KEY (created_by) REFERENCES users (id)
      )
    ''');
    await db.execute('CREATE INDEX IF NOT EXISTS idx_cash_book_date ON cash_book(entry_date)');
  }

  Future<void> _createEnterpriseTables(Database db) async {
    const idType = 'INTEGER PRIMARY KEY AUTOINCREMENT';
    const textType = 'TEXT NOT NULL';
    const textNullable = 'TEXT';
    const intType = 'INTEGER NOT NULL';
    const intNullable = 'INTEGER';
    const doubleType = 'REAL NOT NULL';
    const doubleDefaultZero = 'REAL NOT NULL DEFAULT 0.0';

    // 1. Staff Invitations
    await db.execute('''
      CREATE TABLE IF NOT EXISTS staff_invitations (
        id $idType,
        staff_id $intType,
        qr_token $textType UNIQUE,
        expires_at $textType,
        is_used $intType DEFAULT 0,
        created_at $textType
      )
    ''');

    // 2. Staff Permissions
    await db.execute('''
      CREATE TABLE IF NOT EXISTS staff_permissions (
        id $idType,
        user_id $intType,
        permission_key $textType,
        is_granted $intType DEFAULT 1,
        FOREIGN KEY (user_id) REFERENCES users (id) ON DELETE CASCADE
      )
    ''');

    // 3. Purchase Orders (Admin only)
    await db.execute('''
      CREATE TABLE IF NOT EXISTS purchase_orders (
        id $idType,
        supplier_id $intNullable,
        order_number $textType UNIQUE,
        status $textType DEFAULT 'ordered',
        expected_arrival_date $textNullable,
        invoice_number $textNullable,
        notes $textNullable,
        total_amount $doubleDefaultZero,
        created_by $intType,
        created_at $textType,
        updated_at $textType,
        FOREIGN KEY (supplier_id) REFERENCES suppliers (id) ON DELETE SET NULL,
        FOREIGN KEY (created_by) REFERENCES users (id)
      )
    ''');

    // 4. Purchase Order Items
    await db.execute('''
      CREATE TABLE IF NOT EXISTS purchase_order_items (
        id $idType,
        purchase_order_id $intType,
        product_id $intType,
        ordered_qty $doubleType,
        received_qty $doubleDefaultZero,
        damaged_qty $doubleDefaultZero,
        purchase_price $doubleType,
        FOREIGN KEY (purchase_order_id) REFERENCES purchase_orders (id) ON DELETE CASCADE,
        FOREIGN KEY (product_id) REFERENCES products (id) ON DELETE CASCADE
      )
    ''');

    // 5. Receiving Records (Staff product arrival confirmation)
    await db.execute('''
      CREATE TABLE IF NOT EXISTS receiving_records (
        id $idType,
        purchase_order_id $intType,
        product_id $intType,
        received_qty $doubleType,
        damaged_qty $doubleDefaultZero,
        missing_qty $doubleDefaultZero,
        staff_id $intType,
        staff_name $textNullable,
        notes $textNullable,
        image_path $textNullable,
        created_at $textType,
        FOREIGN KEY (purchase_order_id) REFERENCES purchase_orders (id) ON DELETE CASCADE,
        FOREIGN KEY (product_id) REFERENCES products (id) ON DELETE CASCADE,
        FOREIGN KEY (staff_id) REFERENCES users (id)
      )
    ''');

    // 6. Staff Activity Logs
    await db.execute('''
      CREATE TABLE IF NOT EXISTS staff_activity_logs (
        id $idType,
        staff_id $intType,
        staff_name $textNullable,
        activity_type $textType,
        related_id $intNullable,
        result_status $textType DEFAULT 'success',
        details $textNullable,
        created_at $textType,
        FOREIGN KEY (staff_id) REFERENCES users (id)
      )
    ''');

    // 7. Notifications
    await db.execute('''
      CREATE TABLE IF NOT EXISTS notifications (
        id $idType,
        user_id $intType,
        title $textType,
        message $textType,
        type $textType,
        is_read $intType DEFAULT 0,
        created_at $textType,
        FOREIGN KEY (user_id) REFERENCES users (id) ON DELETE CASCADE
      )
    ''');

    // 8. Damaged & Spoiled Stock Logs (Heat/perishable spilage, damage, defective stock)
    await db.execute('''
      CREATE TABLE IF NOT EXISTS damaged_stock_logs (
        id $idType,
        product_id $intType,
        product_name $textType,
        quantity $doubleType,
        reason $textType,
        notes $textNullable,
        reported_by $intNullable,
        reported_by_name $textNullable,
        created_at $textType,
        FOREIGN KEY (product_id) REFERENCES products (id) ON DELETE CASCADE
      )
    ''');

    // 8. Restock Requests
    await db.execute('''
      CREATE TABLE IF NOT EXISTS restock_requests (
        id $idType,
        product_id $intType,
        product_name $textType,
        requested_qty REAL NOT NULL,
        status $textType DEFAULT 'Pending',
        requested_by $intType,
        requested_by_name $textType,
        created_at $textType
      )
    ''');
  }

  Future<void> _onUpgrade(Database db, int oldVersion, int newVersion) async {
    try {
      await db.execute("ALTER TABLE sales ADD COLUMN pricing_type TEXT NOT NULL DEFAULT 'Retail'");
    } catch (_) {}
    try {
      await db.execute('''
        CREATE TABLE IF NOT EXISTS app_drafts (
          id INTEGER PRIMARY KEY AUTOINCREMENT,
          draft_type TEXT NOT NULL,
          title TEXT,
          payload_json TEXT NOT NULL,
          updated_at TEXT NOT NULL
        )
      ''');
    } catch (_) {}

    if (oldVersion < 2) {
      try {
        await db.execute('ALTER TABLE products ADD COLUMN wholesale_price REAL NOT NULL DEFAULT 0.0');
      } catch (_) {}
      try {
        await db.execute('ALTER TABLE products ADD COLUMN gst_rate REAL NOT NULL DEFAULT 0.0');
      } catch (_) {}
      try {
        await db.execute('ALTER TABLE products ADD COLUMN brand TEXT');
      } catch (_) {}

      await _createPhase2Tables(db);

      // Backfill default batches for existing products to preserve current stock compatibility 100%
      final now = DateTime.now().toIso8601String();
      final products = await db.query('products', where: 'is_deleted = 0');
      for (var p in products) {
        final prodId = p['id'] as int;
        final currentStock = (p['current_stock'] as num? ?? 0.0).toDouble();
        final purchasePrice = (p['purchase_price'] as num? ?? 0.0).toDouble();
        final sellingPrice = (p['selling_price'] as num? ?? 0.0).toDouble();

        final existingBatches = await db.query('product_batches', where: 'product_id = ?', whereArgs: [prodId]);
        if (existingBatches.isEmpty && currentStock > 0) {
          await db.insert('product_batches', {
            'product_id': prodId,
            'batch_number': 'DEFAULT-BATCH',
            'manufacturing_date': null,
            'expiry_date': null,
            'purchase_price': purchasePrice,
            'wholesale_price': sellingPrice * 0.9,
            'retail_price': sellingPrice,
            'available_quantity': currentStock,
            'status': 'active',
            'created_at': now,
            'updated_at': now,
          });
        }
      }
    }
    if (oldVersion < 3) {
      try {
        await db.execute('ALTER TABLE categories ADD COLUMN parent_id INTEGER');
      } catch (_) {}
      try {
        await db.execute('ALTER TABLE products ADD COLUMN parent_product_id INTEGER');
      } catch (_) {}
      try {
        await db.execute('ALTER TABLE products ADD COLUMN variant_name TEXT');
      } catch (_) {}
      try {
        await db.execute('ALTER TABLE products ADD COLUMN subcategory_id INTEGER');
      } catch (_) {}
    }
    if (oldVersion < 4) {
      try {
        await db.execute('ALTER TABLE stock_transactions ADD COLUMN batch_id INTEGER');
      } catch (_) {}
      try {
        await db.execute('ALTER TABLE stock_transactions ADD COLUMN batch_number TEXT');
      } catch (_) {}
      try {
        await db.execute('ALTER TABLE stock_transactions ADD COLUMN quantity_in REAL NOT NULL DEFAULT 0.0');
      } catch (_) {}
      try {
        await db.execute('ALTER TABLE stock_transactions ADD COLUMN quantity_out REAL NOT NULL DEFAULT 0.0');
      } catch (_) {}
      try {
        await db.execute('ALTER TABLE stock_transactions ADD COLUMN previous_balance REAL NOT NULL DEFAULT 0.0');
      } catch (_) {}
      try {
        await db.execute('ALTER TABLE stock_transactions ADD COLUMN new_balance REAL NOT NULL DEFAULT 0.0');
      } catch (_) {}
    }
    // Phase 7: POS & Advanced Billing
    if (oldVersion < 5) {
      try {
        await db.execute("ALTER TABLE sales ADD COLUMN pricing_type TEXT NOT NULL DEFAULT 'Retail'");
      } catch (_) {}
      // Add GST columns to sale_items
      try {
        await db.execute('ALTER TABLE sale_items ADD COLUMN gst_rate REAL NOT NULL DEFAULT 0.0');
      } catch (_) {}
      try {
        await db.execute('ALTER TABLE sale_items ADD COLUMN gst_amount REAL NOT NULL DEFAULT 0.0');
      } catch (_) {}
      try {
        await db.execute('ALTER TABLE sale_items ADD COLUMN discount_amount REAL NOT NULL DEFAULT 0.0');
      } catch (_) {}
      try {
        await db.execute('ALTER TABLE sale_items ADD COLUMN batch_id INTEGER');
      } catch (_) {}
      try {
        await db.execute('ALTER TABLE sale_items ADD COLUMN batch_number TEXT');
      } catch (_) {}
      // Add invoice_sequence table for atomic invoice numbering
      try {
        await db.execute('''
          CREATE TABLE IF NOT EXISTS invoice_sequence (
            id INTEGER PRIMARY KEY,
            prefix TEXT NOT NULL DEFAULT 'INV',
            last_number INTEGER NOT NULL DEFAULT 0
          )
        ''');
        // Seed from existing sales count
        final countRes = await db.rawQuery('SELECT COUNT(*) as c FROM sales');
        final count = (countRes.first['c'] as int? ?? 0);
        await db.insert('invoice_sequence', {'id': 1, 'prefix': 'INV', 'last_number': count},
            conflictAlgorithm: ConflictAlgorithm.ignore);
      } catch (_) {}
      // Add round_off and additional_charges columns to sales
      try {
        await db.execute('ALTER TABLE sales ADD COLUMN round_off REAL NOT NULL DEFAULT 0.0');
      } catch (_) {}
    }
    if (oldVersion < 6) {
      try {
        await db.execute('ALTER TABLE products ADD COLUMN hsn_sac TEXT');
      } catch (_) {}
      try {
        await db.execute('ALTER TABLE sale_items ADD COLUMN hsn_sac TEXT');
      } catch (_) {}
      try {
        await db.execute('ALTER TABLE sale_items ADD COLUMN cgst_amount REAL NOT NULL DEFAULT 0.0');
      } catch (_) {}
      try {
        await db.execute('ALTER TABLE sale_items ADD COLUMN sgst_amount REAL NOT NULL DEFAULT 0.0');
      } catch (_) {}
      try {
        await db.execute('ALTER TABLE sale_items ADD COLUMN igst_amount REAL NOT NULL DEFAULT 0.0');
      } catch (_) {}
      try {
        await db.execute('ALTER TABLE sale_items ADD COLUMN gst_type TEXT DEFAULT \'CGST+SGST\'');
      } catch (_) {}
      try {
        await db.execute('''
          CREATE TABLE IF NOT EXISTS discounts (
            id INTEGER PRIMARY KEY AUTOINCREMENT,
            name TEXT NOT NULL,
            discount_type TEXT NOT NULL,
            discount_value REAL NOT NULL,
            start_date TEXT,
            end_date TEXT,
            min_purchase_amount REAL DEFAULT 0.0,
            max_discount_limit REAL,
            applicable_products TEXT,
            applicable_categories TEXT,
            applicable_customers TEXT,
            is_active INTEGER DEFAULT 1,
            created_at TEXT,
            updated_at TEXT
          )
        ''');
      } catch (_) {}
    }
    if (oldVersion < 7) {
      try {
        await db.execute('ALTER TABLE customers ADD COLUMN alternate_mobile TEXT');
      } catch (_) {}
      try {
        await db.execute('ALTER TABLE customers ADD COLUMN city TEXT');
      } catch (_) {}
      try {
        await db.execute('ALTER TABLE customers ADD COLUMN state TEXT');
      } catch (_) {}
      try {
        await db.execute('ALTER TABLE customers ADD COLUMN pincode TEXT');
      } catch (_) {}
      try {
        await db.execute('ALTER TABLE customers ADD COLUMN gstin TEXT');
      } catch (_) {}
      try {
        await db.execute('ALTER TABLE customers ADD COLUMN customer_type TEXT DEFAULT \'Regular\'');
      } catch (_) {}
      try {
        await db.execute('ALTER TABLE customers ADD COLUMN opening_balance REAL NOT NULL DEFAULT 0.0');
      } catch (_) {}
      try {
        await db.execute('ALTER TABLE customers ADD COLUMN credit_limit REAL NOT NULL DEFAULT 0.0');
      } catch (_) {}
      try {
        await db.execute('ALTER TABLE customers ADD COLUMN notes TEXT');
      } catch (_) {}
      try {
        await db.execute('ALTER TABLE customers ADD COLUMN is_active INTEGER NOT NULL DEFAULT 1');
      } catch (_) {}
    }
    if (oldVersion < 9) {
      await _upgradeToVersion9(db);
    }
    if (oldVersion < 11) {
      try {
        await db.execute('ALTER TABLE purchases ADD COLUMN total_amount REAL NOT NULL DEFAULT 0.0');
      } catch (_) {}
    }
    if (oldVersion < 12) {
      await _createEnterpriseTables(db);
      await _seedElectronicsProducts(db);
    }
  }

  Future<void> _upgradeToVersion9(Database db) async {
    // 1. Supplier Table Column additions
    final supplierCols = [
      'supplier_code', 'contact_person', 'mobile_number', 'whatsapp_number',
      'gstin', 'pan_number', 'city', 'state', 'pin_code', 'payment_terms', 'notes'
    ];
    for (var col in supplierCols) {
      try {
        await db.execute('ALTER TABLE suppliers ADD COLUMN $col TEXT');
      } catch (_) {}
    }
    try {
      await db.execute('ALTER TABLE suppliers ADD COLUMN opening_balance REAL NOT NULL DEFAULT 0.0');
    } catch (_) {}
    try {
      await db.execute('ALTER TABLE suppliers ADD COLUMN status TEXT DEFAULT \'active\'');
    } catch (_) {}

    // 2. Purchases Table Column additions
    final purchaseCols = ['purchase_number', 'supplier_invoice_number', 'expected_delivery_date', 'received_date'];
    for (var col in purchaseCols) {
      try {
        await db.execute('ALTER TABLE purchases ADD COLUMN $col TEXT');
      } catch (_) {}
    }
    try {
      await db.execute('ALTER TABLE purchases ADD COLUMN purchase_status TEXT DEFAULT \'Received\'');
    } catch (_) {}
    try {
      await db.execute('ALTER TABLE purchases ADD COLUMN subtotal REAL NOT NULL DEFAULT 0.0');
    } catch (_) {}
    try {
      await db.execute('ALTER TABLE purchases ADD COLUMN taxable_amount REAL NOT NULL DEFAULT 0.0');
    } catch (_) {}
    try {
      await db.execute('ALTER TABLE purchases ADD COLUMN shipping_charges REAL NOT NULL DEFAULT 0.0');
    } catch (_) {}
    try {
      await db.execute('ALTER TABLE purchases ADD COLUMN additional_charges REAL NOT NULL DEFAULT 0.0');
    } catch (_) {}

    // 3. Purchase Items Table Column additions
    try {
      await db.execute('ALTER TABLE purchase_items ADD COLUMN quantity_ordered REAL NOT NULL DEFAULT 0.0');
    } catch (_) {}
    try {
      await db.execute('ALTER TABLE purchase_items ADD COLUMN quantity_received REAL NOT NULL DEFAULT 0.0');
    } catch (_) {}
    try {
      await db.execute('ALTER TABLE purchase_items ADD COLUMN purchase_price REAL NOT NULL DEFAULT 0.0');
    } catch (_) {}
    try {
      await db.execute('ALTER TABLE purchase_items ADD COLUMN discount REAL NOT NULL DEFAULT 0.0');
    } catch (_) {}
    try {
      await db.execute('ALTER TABLE purchase_items ADD COLUMN gst_rate REAL NOT NULL DEFAULT 0.0');
    } catch (_) {}
    try {
      await db.execute('ALTER TABLE purchase_items ADD COLUMN tax_amount REAL NOT NULL DEFAULT 0.0');
    } catch (_) {}
    try {
      await db.execute('ALTER TABLE purchase_items ADD COLUMN total_amount REAL NOT NULL DEFAULT 0.0');
    } catch (_) {}

    // 4. Supplier Payments Table
    await db.execute('''
      CREATE TABLE IF NOT EXISTS supplier_payments (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        payment_number TEXT UNIQUE,
        supplier_id INTEGER NOT NULL,
        purchase_id INTEGER,
        payment_date TEXT NOT NULL,
        amount REAL NOT NULL,
        payment_method TEXT NOT NULL,
        transaction_reference TEXT,
        notes TEXT,
        created_by INTEGER DEFAULT 1,
        created_at TEXT,
        FOREIGN KEY (supplier_id) REFERENCES suppliers (id),
        FOREIGN KEY (purchase_id) REFERENCES purchases (id)
      )
    ''');

    // 5. Purchase Returns Table
    await db.execute('''
      CREATE TABLE IF NOT EXISTS purchase_returns (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        return_number TEXT UNIQUE,
        purchase_id INTEGER NOT NULL,
        supplier_id INTEGER NOT NULL,
        return_date TEXT NOT NULL,
        refund_amount REAL NOT NULL DEFAULT 0.0,
        credit_note_number TEXT,
        notes TEXT,
        created_by INTEGER DEFAULT 1,
        created_at TEXT,
        FOREIGN KEY (purchase_id) REFERENCES purchases (id),
        FOREIGN KEY (supplier_id) REFERENCES suppliers (id)
      )
    ''');

    // 6. Purchase Return Items Table
    await db.execute('''
      CREATE TABLE IF NOT EXISTS purchase_return_items (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        return_id INTEGER NOT NULL,
        product_id INTEGER NOT NULL,
        return_quantity REAL NOT NULL,
        unit_price REAL NOT NULL,
        tax_amount REAL DEFAULT 0.0,
        total_amount REAL NOT NULL,
        return_reason TEXT,
        FOREIGN KEY (return_id) REFERENCES purchase_returns (id) ON DELETE CASCADE,
        FOREIGN KEY (product_id) REFERENCES products (id)
      )
    ''');

    // 7. Product Suppliers Table
    await db.execute('''
      CREATE TABLE IF NOT EXISTS product_suppliers (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        product_id INTEGER NOT NULL,
        supplier_id INTEGER NOT NULL,
        supplier_product_code TEXT,
        last_purchase_price REAL DEFAULT 0.0,
        previous_purchase_price REAL DEFAULT 0.0,
        preferred_supplier INTEGER DEFAULT 0,
        min_order_quantity REAL DEFAULT 1.0,
        last_purchase_date TEXT,
        created_at TEXT,
        updated_at TEXT,
        FOREIGN KEY (product_id) REFERENCES products (id) ON DELETE CASCADE,
        FOREIGN KEY (supplier_id) REFERENCES suppliers (id) ON DELETE CASCADE
      )
    ''');
    await db.execute('CREATE INDEX IF NOT EXISTS idx_prod_supp ON product_suppliers(product_id, supplier_id)');
  }

  Future<void> _seedDefaultData(Database db) async {
    final now = DateTime.now().toIso8601String();

    // Roles
    await db.insert('roles', {'id': 1, 'name': 'Admin', 'description': 'Full system access', 'created_at': now});
    await db.insert('roles', {'id': 2, 'name': 'Manager', 'description': 'Manage inventory, sales, purchases', 'created_at': now});
    await db.insert('roles', {'id': 3, 'name': 'Staff', 'description': 'Process sales and view stock', 'created_at': now});

    // Default Admin User
    const salt = 'stockmaster_salt_2025';
    final passwordHash = PasswordHasher.hashPassword('admin123', salt);
    await db.insert('users', {
      'id': 1,
      'name': 'System Admin',
      'email': 'admin@stockmaster.com',
      'password_hash': passwordHash,
      'salt': salt,
      'role_id': 1,
      'phone': '1234567890',
      'status': 'active',
      'created_at': now,
      'updated_at': now,
    });

    // Default Warehouse
    await db.insert('warehouses', {
      'id': 1,
      'name': 'Main Warehouse',
      'location': 'Primary Store Location',
      'is_default': 1,
      'created_at': now,
    });

    // Default Categories
    final defaultCategories = [
      {'id': 1, 'name': 'General', 'description': 'General Products', 'icon_name': 'inventory_2', 'image_path': 'https://images.unsplash.com/photo-1523275335684-37898b6baf30?w=400&auto=format&fit=crop'},
      {'id': 2, 'name': 'Electronics', 'description': 'Gadgets & Electronics', 'icon_name': 'devices', 'image_path': 'https://images.unsplash.com/photo-1505740420928-5e560c06d30e?w=400&auto=format&fit=crop'},
      {'id': 3, 'name': 'Groceries', 'description': 'Food & Daily Items', 'icon_name': 'shopping_basket', 'image_path': 'https://images.unsplash.com/photo-1542838132-92c53300491e?w=400&auto=format&fit=crop'},
      {'id': 4, 'name': 'Beverages', 'description': 'Drinks, Juices & Sodas', 'icon_name': 'local_drink', 'image_path': 'https://images.unsplash.com/photo-1551024709-8f23befc6f87?w=400&auto=format&fit=crop'},
      {'id': 5, 'name': 'Dairy', 'description': 'Milk & Dairy Products', 'icon_name': 'egg', 'image_path': 'https://images.unsplash.com/photo-1628088062854-d1870b4553da?w=400&auto=format&fit=crop'},
      {'id': 6, 'name': 'Snacks', 'description': 'Biscuits, Chocolates & Sweets', 'icon_name': 'cookie', 'image_path': 'https://images.unsplash.com/photo-1621939514649-280e2ee25f60?w=400&auto=format&fit=crop'},
      {'id': 7, 'name': 'Personal Care', 'description': 'Cosmetics, Skincare & Hygiene', 'icon_name': 'face', 'image_path': 'https://images.unsplash.com/photo-1522337360788-8b13dee7a37e?w=400&auto=format&fit=crop'},
      {'id': 8, 'name': 'Clothing', 'description': 'Apparel & Wear', 'icon_name': 'checkroom', 'image_path': 'https://images.unsplash.com/photo-1489987707025-afc232f7ea0f?w=400&auto=format&fit=crop'},
      {'id': 9, 'name': 'Household', 'description': 'Cleaning & Utility', 'icon_name': 'home', 'image_path': 'https://images.unsplash.com/photo-1583947215259-38e31be8751f?w=400&auto=format&fit=crop'},
      {'id': 10, 'name': 'General Merchandise', 'description': 'General Goods', 'icon_name': 'all_inclusive', 'image_path': 'https://images.unsplash.com/photo-1523275335684-37898b6baf30?w=400&auto=format&fit=crop'},
    ];

    for (var cat in defaultCategories) {
      await db.rawInsert('''
        INSERT OR IGNORE INTO categories (id, name, description, icon_name, image_path, is_deleted, created_at, updated_at)
        VALUES (?, ?, ?, ?, ?, 0, ?, ?)
      ''', [cat['id'], cat['name'], cat['description'], cat['icon_name'], cat['image_path'], now, now]);
    }

    // Default Expense Categories
    await db.insert('expense_categories', {'id': 1, 'name': 'Rent', 'description': 'Store/Warehouse Rent', 'created_at': now});
    await db.insert('expense_categories', {'id': 2, 'name': 'Utilities', 'description': 'Electricity, Water, Internet', 'created_at': now});
    await db.insert('expense_categories', {'id': 3, 'name': 'Salaries', 'description': 'Employee Compensation', 'created_at': now});
    await db.insert('expense_categories', {'id': 4, 'name': 'Maintenance', 'description': 'Repairs & Upkeep', 'created_at': now});
    await db.insert('expense_categories', {'id': 5, 'name': 'Miscellaneous', 'description': 'Other Expenses', 'created_at': now});

    // App Settings
    await db.insert('app_settings', {'key': AppConstants.keyBusinessName, 'value': 'StockMaster Store'});
    await db.insert('app_settings', {'key': AppConstants.keyBusinessEmail, 'value': 'contact@stockmaster.com'});
    await db.insert('app_settings', {'key': AppConstants.keyBusinessPhone, 'value': '+1 800-555-0199'});
    await db.insert('app_settings', {'key': AppConstants.keyBusinessAddress, 'value': '123 Business Way, Suite 100'});
    await db.insert('app_settings', {'key': AppConstants.keyCurrency, 'value': '\$'});
    await db.insert('app_settings', {'key': 'business_state', 'value': 'State'});

    // Seed 30 Electronics Products with EAN-13 Barcodes
    await _seedElectronicsProducts(db);
  }

  Future<void> _seedElectronicsProducts(Database db) async {
    final now = DateTime.now().toIso8601String();
    final electronicsProducts = [
      {'name': 'LED Smart TV 32 Inch', 'brand': 'Samsung', 'barcode': '2000000000015', 'price': 249.99, 'cost': 199.99, 'img': 'https://images.unsplash.com/photo-1593784991095-a205069470b6?w=400&auto=format&fit=crop'},
      {'name': 'LED Smart TV 43 Inch', 'brand': 'LG', 'barcode': '2000000000022', 'price': 349.99, 'cost': 289.99, 'img': 'https://images.unsplash.com/photo-1593359677879-a4bb92f829d1?w=400&auto=format&fit=crop'},
      {'name': 'Android TV 55 Inch', 'brand': 'Sony', 'barcode': '2000000000039', 'price': 549.99, 'cost': 459.99, 'img': 'https://images.unsplash.com/photo-1567690187548-f07b1d7bf5a9?w=400&auto=format&fit=crop'},
      {'name': '4K Smart TV 65 Inch', 'brand': 'TCL', 'barcode': '2000000000046', 'price': 749.99, 'cost': 620.00, 'img': 'https://images.unsplash.com/photo-1574375927938-d5a98e8ffe85?w=400&auto=format&fit=crop'},
      {'name': 'Split AC 1 Ton', 'brand': 'Voltas', 'barcode': '2000000000053', 'price': 399.99, 'cost': 320.00, 'img': 'https://images.unsplash.com/photo-1621905251189-08b45d6a269e?w=400&auto=format&fit=crop'},
      {'name': 'Split AC 1.5 Ton', 'brand': 'Daikin', 'barcode': '2000000000060', 'price': 489.99, 'cost': 395.00, 'img': 'https://images.unsplash.com/photo-1631545728796-0f8f70ab557f?w=400&auto=format&fit=crop'},
      {'name': 'Window AC 1.5 Ton', 'brand': 'Blue Star', 'barcode': '2000000000077', 'price': 359.99, 'cost': 290.00, 'img': 'https://images.unsplash.com/photo-1615873968403-89e0676297c5?w=400&auto=format&fit=crop'},
      {'name': 'Inverter AC 2 Ton', 'brand': 'LG', 'barcode': '2000000000084', 'price': 699.99, 'cost': 580.00, 'img': 'https://images.unsplash.com/photo-1585338107529-13afc5f02c86?w=400&auto=format&fit=crop'},
      {'name': 'Smartphone 128GB', 'brand': 'Samsung', 'barcode': '2000000000091', 'price': 299.99, 'cost': 240.00, 'img': 'https://images.unsplash.com/photo-1511707171634-5f897ff02aa9?w=400&auto=format&fit=crop'},
      {'name': 'Smartphone 256GB', 'brand': 'Apple', 'barcode': '2000000000107', 'price': 899.99, 'cost': 750.00, 'img': 'https://images.unsplash.com/photo-1510557880182-3d4d3cba35a5?w=400&auto=format&fit=crop'},
      {'name': 'Smartphone 128GB', 'brand': 'OnePlus', 'barcode': '2000000000114', 'price': 449.99, 'cost': 370.00, 'img': 'https://images.unsplash.com/photo-1565849904461-04a58ad377e0?w=400&auto=format&fit=crop'},
      {'name': 'Smartphone 256GB', 'brand': 'Xiaomi', 'barcode': '2000000000121', 'price': 329.99, 'cost': 270.00, 'img': 'https://images.unsplash.com/photo-1592750475338-74b7b21085ab?w=400&auto=format&fit=crop'},
      {'name': 'Gaming Laptop', 'brand': 'ASUS', 'barcode': '2000000000138', 'price': 1199.99, 'cost': 1000.00, 'img': 'https://images.unsplash.com/photo-1603302576837-37561b2e2302?w=400&auto=format&fit=crop'},
      {'name': 'Business Laptop', 'brand': 'HP', 'barcode': '2000000000145', 'price': 799.99, 'cost': 670.00, 'img': 'https://images.unsplash.com/photo-1517336714731-489689fd1ca8?w=400&auto=format&fit=crop'},
      {'name': 'Laptop 15.6 Inch', 'brand': 'Dell', 'barcode': '2000000000152', 'price': 649.99, 'cost': 540.00, 'img': 'https://images.unsplash.com/photo-1588872657578-7efd1f1555ed?w=400&auto=format&fit=crop'},
      {'name': 'MacBook Air', 'brand': 'Apple', 'barcode': '2000000000169', 'price': 999.99, 'cost': 850.00, 'img': 'https://images.unsplash.com/photo-1517336714731-489689fd1ca8?w=400&auto=format&fit=crop'},
      {'name': 'Double Door Refrigerator', 'brand': 'Samsung', 'barcode': '2000000000176', 'price': 599.99, 'cost': 490.00, 'img': 'https://images.unsplash.com/photo-1584622650111-993a426fbf0a?w=400&auto=format&fit=crop'},
      {'name': 'Single Door Refrigerator', 'brand': 'LG', 'barcode': '2000000000183', 'price': 229.99, 'cost': 180.00, 'img': 'https://images.unsplash.com/photo-1571175336557-0edb5ab82ac1?w=400&auto=format&fit=crop'},
      {'name': 'Side-by-Side Refrigerator', 'brand': 'Haier', 'barcode': '2000000000190', 'price': 899.99, 'cost': 750.00, 'img': 'https://images.unsplash.com/photo-1584622650111-993a426fbf0a?w=400&auto=format&fit=crop'},
      {'name': 'Front Load Washing Machine', 'brand': 'Bosch', 'barcode': '2000000000206', 'price': 549.99, 'cost': 450.00, 'img': 'https://images.unsplash.com/photo-1626806787461-102c1bfaaea1?w=400&auto=format&fit=crop'},
      {'name': 'Top Load Washing Machine', 'brand': 'Whirlpool', 'barcode': '2000000000213', 'price': 349.99, 'cost': 280.00, 'img': 'https://images.unsplash.com/photo-1582735689369-4fe89db7114c?w=400&auto=format&fit=crop'},
      {'name': 'Fully Automatic Washing Machine', 'brand': 'IFB', 'barcode': '2000000000220', 'price': 499.99, 'cost': 410.00, 'img': 'https://images.unsplash.com/photo-1626806787461-102c1bfaaea1?w=400&auto=format&fit=crop'},
      {'name': 'Microwave Oven', 'brand': 'LG', 'barcode': '2000000000237', 'price': 179.99, 'cost': 140.00, 'img': 'https://images.unsplash.com/photo-1585515320310-2598148830e8?w=400&auto=format&fit=crop'},
      {'name': 'Air Fryer', 'brand': 'Philips', 'barcode': '2000000000244', 'price': 129.99, 'cost': 99.99, 'img': 'https://images.unsplash.com/photo-1556911220-e15b29be8c8f?w=400&auto=format&fit=crop'},
      {'name': 'Mixer Grinder', 'brand': 'Bajaj', 'barcode': '2000000000251', 'price': 79.99, 'cost': 60.00, 'img': 'https://images.unsplash.com/photo-1570222094114-d074f7e1e6e6?w=400&auto=format&fit=crop'},
      {'name': 'Water Purifier', 'brand': 'Kent', 'barcode': '2000000000268', 'price': 219.99, 'cost': 175.00, 'img': 'https://images.unsplash.com/photo-1548839140-29a749e1cf4d?w=400&auto=format&fit=crop'},
      {'name': 'Bluetooth Speaker', 'brand': 'JBL', 'barcode': '2000000000275', 'price': 89.99, 'cost': 65.00, 'img': 'https://images.unsplash.com/photo-1545454675-3531b543be5d?w=400&auto=format&fit=crop'},
      {'name': 'Wireless Headphones', 'brand': 'Sony', 'barcode': '2000000000282', 'price': 149.99, 'cost': 115.00, 'img': 'https://images.unsplash.com/photo-1505740420928-5e560c06d30e?w=400&auto=format&fit=crop'},
      {'name': 'Smartwatch', 'brand': 'Noise', 'barcode': '2000000000299', 'price': 59.99, 'cost': 42.00, 'img': 'https://images.unsplash.com/photo-1523275335684-37898b6baf30?w=400&auto=format&fit=crop'},
      {'name': 'Power Bank 20000mAh', 'brand': 'Xiaomi', 'barcode': '2000000000305', 'price': 39.99, 'cost': 28.00, 'img': 'https://images.unsplash.com/photo-1609592424104-18d2f5a65c27?w=400&auto=format&fit=crop'},
    ];

    for (var i = 0; i < electronicsProducts.length; i++) {
      final p = electronicsProducts[i];
      final barcode = p['barcode'] as String;
      final imgUrl = p['img'] as String;

      final existing = await db.query('products', where: 'barcode = ?', whereArgs: [barcode]);
      if (existing.isEmpty) {
        final sku = 'ELEC-${2000 + i}';
        final prodId = await db.insert('products', {
          'name': p['name'],
          'sku': sku,
          'barcode': barcode,
          'brand': p['brand'],
          'category_id': 2, // Electronics
          'description': '${p['brand']} ${p['name']} with EAN-13 Barcode',
          'image_path': null,
          'purchase_price': p['cost'],
          'selling_price': p['price'],
          'wholesale_price': (p['price'] as double) * 0.9,
          'gst_rate': 18.0,
          'unit': 'pcs',
          'min_stock': 5,
          'current_stock': 25,
          'is_deleted': 0,
          'created_at': now,
          'updated_at': now,
        });

        await db.insert('product_batches', {
          'product_id': prodId,
          'batch_number': 'BATCH-$barcode',
          'purchase_price': p['cost'],
          'wholesale_price': (p['price'] as double) * 0.9,
          'retail_price': p['price'],
          'available_quantity': 25,
          'status': 'active',
          'created_at': now,
          'updated_at': now,
        });
      } else {
        await db.update(
          'products',
          {
            'image_path': null,
            'purchase_price': p['cost'],
            'selling_price': p['price'],
          },
          where: 'barcode = ?',
          whereArgs: [barcode],
        );
      }
    }
  }

  Future<void> close() async {
    final db = await instance.database;
    db.close();
  }
}
