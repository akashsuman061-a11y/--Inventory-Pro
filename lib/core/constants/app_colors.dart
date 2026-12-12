import 'package:flutter/material.dart';

class AppColors {
  // 2026 Primary Neo-Enterprise Palette (Electric Cobalt & Crisp Sky Accents)
  static const Color primary = Color(0xFF2563EB);
  static const Color primaryDark = Color(0xFF1D4ED8);
  static const Color primaryLight = Color(0xFF60A5FA);
  static const Color primarySoft = Color(0xFFEFF6FF);

  static const Color indigoAccent = Color(0xFF4F46E5);
  static const Color accent = Color(0xFF0EA5E9);
  static const Color accentDark = Color(0xFF0284C7);
  static const Color accentLight = Color(0xFF38BDF8);

  // Legacy aliases mapped cleanly to 2026 Primary Palette for compatibility
  static const Color royalIndigo = primaryDark;
  static const Color royalIndigoDark = Color(0xFF0F172A);
  static const Color royalIndigoLight = indigoAccent;
  static const Color royalGold = accentLight;
  static const Color royalGoldLight = primarySoft;

  static const Color secondary = Color(0xFF0F172A);
  static const Color secondaryLight = Color(0xFF334155);

  // 2026 Bento Surfaces
  static const Color background = Color(0xFFF3F6FC);
  static const Color backgroundDark = Color(0xFF070B14);

  static const Color surface = Color(0xFFFFFFFF);
  static const Color surfaceDark = Color(0xFF101726);
  static const Color surfaceElevatedDark = Color(0xFF162033);

  static const Color cardDark = Color(0xFF162033);

  // Semantic Status Colors
  static const Color success = Color(0xFF10B981);
  static const Color successBg = Color(0xFFD1FAE5);

  static const Color warning = Color(0xFFF59E0B);
  static const Color warningBg = Color(0xFFFEF3C7);

  static const Color danger = Color(0xFFEF4444);
  static const Color dangerBg = Color(0xFFFEE2E2);

  static const Color info = Color(0xFF0EA5E9);
  static const Color infoBg = Color(0xFFE0F2FE);

  // Typography Colors
  static const Color textPrimary = Color(0xFF0F172A);
  static const Color textSecondary = Color(0xFF334155);
  static const Color textMuted = Color(0xFF64748B);

  static const Color textPrimaryDark = Color(0xFFF8FAFC);
  static const Color textSecondaryDark = Color(0xFFCBD5E1);

  // Hairline Borders
  static const Color border = Color(0xFFE2E8F0);
  static const Color borderDark = Color(0xFF1E293B);
}
