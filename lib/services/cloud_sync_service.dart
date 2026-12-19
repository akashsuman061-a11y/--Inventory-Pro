import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/foundation.dart';
import 'package:sqflite/sqflite.dart';
import '../core/database/database_helper.dart';

class CloudSyncService {
  final FirebaseFirestore _firestore = FirebaseFirestore.instance;
  final DatabaseHelper _dbHelper = DatabaseHelper.instance;

  /// Automatically trigger background cloud backup if user is logged into Firebase
  Future<void> autoBackupIfLoggedIn() async {
    try {
      final user = FirebaseAuth.instance.currentUser;
      if (user != null) {
        await backupDataToCloud(user.uid);
      }
    } catch (e) {
      debugPrint('Auto background backup skipped/failed: $e');
    }
  }

  /// Automatically restore cloud backup on new device login if local database is empty
  Future<bool> autoRestoreIfEmpty(String uid) async {
    try {
      final db = await _dbHelper.database;
      final products = await db.query('products', where: 'is_deleted = 0');
      if (products.isEmpty) {
        return await restoreDataFromCloud(uid);
      }
    } catch (e) {
      debugPrint('Auto restore check skipped/failed: $e');
    }
    return false;
  }

  // Backup all local SQLite tables to Firestore under user UID
  Future<bool> backupDataToCloud(String uid) async {
    try {
      final db = await _dbHelper.database;
      final batch = _firestore.batch();
      final userDocRef = _firestore.collection('user_backups').doc(uid);

      // Save backup metadata
      batch.set(userDocRef, {
        'last_backup_at': DateTime.now().toIso8601String(),
        'version': 1,
      });

      // 1. Categories
      final categories = await db.query('categories');
      final catCol = userDocRef.collection('categories');
      for (var c in categories) {
        final id = c['id'].toString();
        batch.set(catCol.doc(id), c);
      }

      // 2. Products
      final products = await db.query('products');
      final prodCol = userDocRef.collection('products');
      for (var p in products) {
        final id = p['id'].toString();
        batch.set(prodCol.doc(id), p);
      }

      // 3. Product Batches
      final batches = await db.query('product_batches');
      final batchCol = userDocRef.collection('product_batches');
      for (var b in batches) {
        final id = b['id'].toString();
        batch.set(batchCol.doc(id), b);
      }

      // 4. Suppliers
      final suppliers = await db.query('suppliers');
      final suppCol = userDocRef.collection('suppliers');
      for (var s in suppliers) {
        final id = s['id'].toString();
        batch.set(suppCol.doc(id), s);
      }

      // 5. Customers
      final customers = await db.query('customers');
      final custCol = userDocRef.collection('customers');
      for (var cu in customers) {
        final id = cu['id'].toString();
        batch.set(custCol.doc(id), cu);
      }

      // 6. Sales
      final sales = await db.query('sales');
      final salesCol = userDocRef.collection('sales');
      for (var sa in sales) {
        final id = sa['id'].toString();
        batch.set(salesCol.doc(id), sa);
      }

      // 7. Sale Items
      final saleItems = await db.query('sale_items');
      final saleItemsCol = userDocRef.collection('sale_items');
      for (var si in saleItems) {
        final id = si['id'].toString();
        batch.set(saleItemsCol.doc(id), si);
      }

      // 8. Purchases
      final purchases = await db.query('purchases');
      final purchCol = userDocRef.collection('purchases');
      for (var pu in purchases) {
        final id = pu['id'].toString();
        batch.set(purchCol.doc(id), pu);
      }

      // 9. Expenses
      final expenses = await db.query('expenses');
      final expCol = userDocRef.collection('expenses');
      for (var ex in expenses) {
        final id = ex['id'].toString();
        batch.set(expCol.doc(id), ex);
      }

      await batch.commit();
      return true;
    } catch (e) {
      throw Exception('Cloud backup failed: ${e.toString()}');
    }
  }

  // Restore data from Firestore into local SQLite database
  Future<bool> restoreDataFromCloud(String uid) async {
    try {
      final db = await _dbHelper.database;
      final userDocRef = _firestore.collection('user_backups').doc(uid);
      final backupDoc = await userDocRef.get();

      if (!backupDoc.exists) {
        throw Exception('No cloud backup found for this account.');
      }

      await db.transaction((txn) async {
        // Clear local tables before restoring
        await txn.delete('sale_items');
        await txn.delete('sales');
        await txn.delete('purchase_items');
        await txn.delete('purchases');
        await txn.delete('products');
        await txn.delete('categories');
        await txn.delete('suppliers');
        await txn.delete('customers');
        await txn.delete('expenses');
        await txn.delete('product_batches');

        // 1. Restore Categories
        final catSnap = await userDocRef.collection('categories').get();
        for (var doc in catSnap.docs) {
          await txn.insert('categories', doc.data(), conflictAlgorithm: ConflictAlgorithm.replace);
        }

        // 2. Restore Products
        final prodSnap = await userDocRef.collection('products').get();
        for (var doc in prodSnap.docs) {
          await txn.insert('products', doc.data(), conflictAlgorithm: ConflictAlgorithm.replace);
        }

        // 3. Restore Product Batches
        final batchSnap = await userDocRef.collection('product_batches').get();
        for (var doc in batchSnap.docs) {
          await txn.insert('product_batches', doc.data(), conflictAlgorithm: ConflictAlgorithm.replace);
        }

        // 4. Restore Suppliers
        final suppSnap = await userDocRef.collection('suppliers').get();
        for (var doc in suppSnap.docs) {
          await txn.insert('suppliers', doc.data(), conflictAlgorithm: ConflictAlgorithm.replace);
        }

        // 5. Restore Customers
        final custSnap = await userDocRef.collection('customers').get();
        for (var doc in custSnap.docs) {
          await txn.insert('customers', doc.data(), conflictAlgorithm: ConflictAlgorithm.replace);
        }

        // 6. Restore Sales
        final salesSnap = await userDocRef.collection('sales').get();
        for (var doc in salesSnap.docs) {
          await txn.insert('sales', doc.data(), conflictAlgorithm: ConflictAlgorithm.replace);
        }

        // 7. Restore Sale Items
        final saleItemsSnap = await userDocRef.collection('sale_items').get();
        for (var doc in saleItemsSnap.docs) {
          await txn.insert('sale_items', doc.data(), conflictAlgorithm: ConflictAlgorithm.replace);
        }

        // 8. Restore Purchases
        final purchSnap = await userDocRef.collection('purchases').get();
        for (var doc in purchSnap.docs) {
          await txn.insert('purchases', doc.data(), conflictAlgorithm: ConflictAlgorithm.replace);
        }

        // 9. Restore Expenses
        final expSnap = await userDocRef.collection('expenses').get();
        for (var doc in expSnap.docs) {
          await txn.insert('expenses', doc.data(), conflictAlgorithm: ConflictAlgorithm.replace);
        }
      });

      return true;
    } catch (e) {
      throw Exception('Cloud restore failed: ${e.toString()}');
    }
  }
}
