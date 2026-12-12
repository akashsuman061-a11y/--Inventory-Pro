import 'package:intl/intl.dart';

class Formatters {
  static String currency(double amount, {String symbol = '₹'}) {
    try {
      final formatter = NumberFormat.currency(
        locale: 'en_IN',
        symbol: symbol,
        decimalDigits: 2,
      );
      return formatter.format(amount);
    } catch (_) {
      return '$symbol${amount.toStringAsFixed(2)}';
    }
  }

  static String number(num value) {
    try {
      final formatter = NumberFormat('#,##,##0.##', 'en_IN');
      return formatter.format(value);
    } catch (_) {
      return value.toString();
    }
  }

  static String date(DateTime date) {
    return DateFormat('MMM dd, yyyy').format(date);
  }

  static String dateTime(DateTime date) {
    return DateFormat('MMM dd, yyyy hh:mm a').format(date);
  }

  static String dateIso(DateTime date) {
    return DateFormat('yyyy-MM-dd').format(date);
  }
}
