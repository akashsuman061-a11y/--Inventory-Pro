import 'dart:math';

class BarcodeUtils {
  static bool validateEan13CheckDigit(String code) {
    final cleanCode = code.trim();
    if (cleanCode.length != 13 || !RegExp(r'^\d{13}$').hasMatch(cleanCode)) {
      return false;
    }

    int sumOdd = 0;
    int sumEven = 0;

    for (int i = 0; i < 12; i++) {
      int digit = int.parse(cleanCode[i]);
      if (i % 2 == 0) {
        sumOdd += digit;
      } else {
        sumEven += digit;
      }
    }

    int totalSum = sumOdd + (sumEven * 3);
    int remainder = totalSum % 10;
    int expectedCheckDigit = (10 - remainder) % 10;
    int actualCheckDigit = int.parse(cleanCode[12]);

    return expectedCheckDigit == actualCheckDigit;
  }

  static String generateEan13WithCheckDigit(String twelveDigits) {
    final clean = twelveDigits.trim().replaceAll(RegExp(r'\D'), '');
    final padded = clean.padLeft(12, '0').substring(0, 12);

    int sumOdd = 0;
    int sumEven = 0;

    for (int i = 0; i < 12; i++) {
      int digit = int.parse(padded[i]);
      if (i % 2 == 0) {
        sumOdd += digit;
      } else {
        sumEven += digit;
      }
    }

    int totalSum = sumOdd + (sumEven * 3);
    int remainder = totalSum % 10;
    int checkDigit = (10 - remainder) % 10;

    return '$padded$checkDigit';
  }

  static String generateCode128([String prefix = '890']) {
    final random = Random();
    final randomDigits = List.generate(7, (_) => random.nextInt(10)).join();
    return '$prefix$randomDigits';
  }
}
