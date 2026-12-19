import 'dart:io';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:sqflite_common_ffi_web/sqflite_ffi_web.dart';

import 'core/constants/app_constants.dart';
import 'core/theme/app_theme.dart';
import 'providers/auth_provider.dart';
import 'providers/firebase_auth_provider.dart';
import 'package:firebase_core/firebase_core.dart';
import 'providers/category_provider.dart';
import 'providers/customer_provider.dart';
import 'providers/discount_provider.dart';
import 'providers/expense_provider.dart';
import 'providers/inventory_provider.dart';
import 'providers/product_provider.dart';
import 'providers/purchase_provider.dart';
import 'providers/report_provider.dart';
import 'providers/sale_provider.dart';
import 'providers/settings_provider.dart';
import 'providers/supplier_provider.dart';
import 'providers/theme_provider.dart';
import 'providers/staff_dashboard_provider.dart';
import 'providers/localization_provider.dart';
import 'providers/notification_provider.dart';
import 'core/localization/app_localizations.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'routes/app_routes.dart';
import 'firebase_options.dart';
import 'services/cloud_sync_service.dart';

import 'screens/auth/login_screen.dart';
import 'screens/auth/profile_screen.dart';
import 'screens/auth/register_screen.dart';
import 'screens/categories/categories_screen.dart';
import 'screens/customers/customers_screen.dart';
import 'screens/dashboard/dashboard_screen.dart';
import 'screens/discounts/discounts_screen.dart';
import 'screens/expenses/expenses_screen.dart';
import 'screens/inventory/barcode_scanner_screen.dart';
import 'screens/inventory/inventory_screen.dart';
import 'screens/products/products_screen.dart';
import 'screens/purchases/purchases_screen.dart';
import 'screens/reports/discount_reports_screen.dart';
import 'screens/reports/gst_calculator_screen.dart';
import 'screens/reports/gst_reports_screen.dart';
import 'screens/reports/reports_screen.dart';
import 'screens/sales/sales_screen.dart';
import 'screens/settings/settings_screen.dart';
import 'screens/settings/staff_management_screen.dart';
import 'screens/suppliers/suppliers_screen.dart';

void main() async {
  WidgetsFlutterBinding.ensureInitialized();

  if (kIsWeb) {
    databaseFactory = databaseFactoryFfiWeb;
  } else if (Platform.isWindows || Platform.isLinux || Platform.isMacOS) {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
  }

  try {
    await Firebase.initializeApp(
      options: DefaultFirebaseOptions.currentPlatform,
    );
    CloudSyncService().autoBackupIfLoggedIn();
  } catch (e) {
    debugPrint('Firebase initialization warning: $e');
  }

  runApp(const StockMasterApp());
}

class StockMasterApp extends StatelessWidget {
  const StockMasterApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MultiProvider(
      providers: [
        ChangeNotifierProvider(create: (_) => ThemeProvider()),
        ChangeNotifierProvider(create: (_) => AuthProvider()),
        ChangeNotifierProvider(create: (_) => FirebaseAuthProvider()),
        ChangeNotifierProvider(create: (_) => SettingsProvider()),
        ChangeNotifierProvider(create: (_) => CategoryProvider()),
        ChangeNotifierProvider(create: (_) => ProductProvider()),
        ChangeNotifierProvider(create: (_) => SupplierProvider()),
        ChangeNotifierProvider(create: (_) => CustomerProvider()),
        ChangeNotifierProvider(create: (_) => PurchaseProvider()),
        ChangeNotifierProvider(create: (_) => SaleProvider()),
        ChangeNotifierProvider(create: (_) => InventoryProvider()),
        ChangeNotifierProvider(create: (_) => ExpenseProvider()),
        ChangeNotifierProvider(create: (_) => ReportProvider()),
        ChangeNotifierProvider(create: (_) => DiscountProvider()),
        ChangeNotifierProvider(create: (_) => StaffDashboardProvider()),
        ChangeNotifierProvider(create: (_) => LocalizationProvider()),
        ChangeNotifierProvider(create: (_) => NotificationProvider()),
      ],
      child: Consumer<ThemeProvider>(
        builder: (context, themeProvider, child) {
          return Consumer<LocalizationProvider>(
            builder: (context, localizationProvider, child) {
              return MaterialApp(
                title: AppConstants.appName,
                debugShowCheckedModeBanner: false,
                theme: AppTheme.getTheme(Brightness.light, themeProvider.primaryColor),
                darkTheme: AppTheme.getTheme(Brightness.dark, themeProvider.primaryColor),
                themeMode: themeProvider.themeMode,
                locale: localizationProvider.locale,
                supportedLocales: const [
                  Locale('en', ''),
                  Locale('hi', ''),
                ],
                localizationsDelegates: const [
                  AppLocalizationsDelegate(),
                  GlobalMaterialLocalizations.delegate,
                  GlobalWidgetsLocalizations.delegate,
                  GlobalCupertinoLocalizations.delegate,
                ],
                initialRoute: AppRoutes.dashboard,
            routes: {
              AppRoutes.login: (context) => const LoginScreen(),
              AppRoutes.register: (context) => const RegisterScreen(),
              AppRoutes.profile: (context) => const ProfileScreen(),
              AppRoutes.dashboard: (context) => const DashboardScreen(),
              AppRoutes.products: (context) => const ProductsScreen(),
              AppRoutes.categories: (context) => const CategoriesScreen(),
              AppRoutes.suppliers: (context) => const SuppliersScreen(),
              AppRoutes.customers: (context) => const CustomersScreen(),
              AppRoutes.purchases: (context) => const PurchasesScreen(),
              AppRoutes.sales: (context) => const SalesScreen(),
              AppRoutes.inventory: (context) => const InventoryScreen(),
              AppRoutes.expenses: (context) => const ExpensesScreen(),
              AppRoutes.reports: (context) => const ReportsScreen(),
              AppRoutes.settings: (context) => const SettingsScreen(),
              AppRoutes.scanner: (context) => const BarcodeScannerScreen(),
              AppRoutes.discounts: (context) => const DiscountsScreen(),
              AppRoutes.gstCalculator: (context) => const GstCalculatorScreen(),
              AppRoutes.discountReports: (context) => const DiscountReportsScreen(),
              AppRoutes.gstReports: (context) => const GstReportsScreen(),
              AppRoutes.adminStaff: (context) => const StaffManagementScreen(),
            },
          );
            },
          );
        },
      ),
    );
  }
}