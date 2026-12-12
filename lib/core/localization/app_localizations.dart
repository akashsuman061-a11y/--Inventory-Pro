import 'package:flutter/material.dart';

class AppLocalizations {
  final Locale locale;

  AppLocalizations(this.locale);

  static AppLocalizations? of(BuildContext context) {
    return Localizations.of<AppLocalizations>(context, AppLocalizations);
  }

  static final Map<String, Map<String, String>> _localizedValues = {
    'en': {
      'app_name': 'StockMaster Pro',
      'dashboard': 'Dashboard',
      'products': 'Products',
      'categories': 'Categories',
      'suppliers': 'Suppliers',
      'customers': 'Customers',
      'purchases': 'Purchases',
      'sales': 'Sales & POS',
      'inventory': 'Inventory Stock',
      'expenses': 'Expenses',
      'reports': 'Reports & Analytics',
      'discounts': 'Discounts & Promos',
      'gst_calculator': 'GST Calculator',
      'discount_reports': 'Discount Reports',
      'gst_reports': 'GST Reports',
      'settings': 'Settings',
      'logout': 'Logout',
      'search': 'Search...',
      'total_sales': 'Total Sales Revenue',
      'net_profit': 'Net Business Profit',
      'cash_in_hand': 'Cash in Hand',
      'to_receive': 'To Receive (Udhaar)',
      'to_pay': 'To Pay (Supplier Dues)',
      'language': 'Language / Bhasha',
      'english': 'English',
      'hindi': 'हिंदी (Hindi)',
    },
    'hi': {
      'app_name': 'स्टॉकमास्टर प्रो',
      'dashboard': 'डैशबोर्ड',
      'products': 'उत्पाद (Products)',
      'categories': 'श्रेणियाँ (Categories)',
      'suppliers': 'सप्लायर्स',
      'customers': 'ग्राहक (Customers)',
      'purchases': 'खरीद (Purchases)',
      'sales': 'बिक्री & POS',
      'inventory': 'इन्वेंट्री स्टॉक',
      'expenses': 'खर्चे (Expenses)',
      'reports': 'रिपोर्ट्स & एनालिटिक्स',
      'discounts': 'डिस्काउंट & प्रोमो',
      'gst_calculator': 'GST कैलकुलेटर',
      'discount_reports': 'डिस्काउंट रिपोर्ट्स',
      'gst_reports': 'GST रिपोर्ट्स',
      'settings': 'सेटिंग्स',
      'logout': 'लॉग आउट',
      'search': 'खोजें...',
      'total_sales': 'कुल बिक्री राजस्व',
      'net_profit': 'शुद्ध व्यवसाय लाभ',
      'cash_in_hand': 'हाथ में नकद (Cash in Hand)',
      'to_receive': 'प्राप्त करना है (उधार)',
      'to_pay': 'भुगतान करना है (सप्लायर बकाया)',
      'language': 'भाषा (Language)',
      'english': 'English',
      'hindi': 'हिंदी',
    },
  };

  String translate(String key) {
    return _localizedValues[locale.languageCode]?[key] ?? _localizedValues['en']?[key] ?? key;
  }
}

extension LocalizationExtension on BuildContext {
  String tr(String key) {
    return AppLocalizations.of(this)?.translate(key) ?? key;
  }
}

class AppLocalizationsDelegate extends LocalizationsDelegate<AppLocalizations> {
  const AppLocalizationsDelegate();

  @override
  bool isSupported(Locale locale) => ['en', 'hi'].contains(locale.languageCode);

  @override
  Future<AppLocalizations> load(Locale locale) async {
    return AppLocalizations(locale);
  }

  @override
  bool shouldReload(AppLocalizationsDelegate old) => false;
}
