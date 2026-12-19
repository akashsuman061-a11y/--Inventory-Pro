import 'package:flutter_test/flutter_test.dart';
import 'package:ims/core/database/database_helper.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

Future<void> initializeTestDatabase() async {
  TestWidgetsFlutterBinding.ensureInitialized();
  sqfliteFfiInit();
  databaseFactory = databaseFactoryFfi;
  DatabaseHelper.useInMemoryDatabaseForTesting = true;
}
