import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import '../constants/app_colors.dart';

class AppTheme {
  /// Builds the 2027 design system theme for Light & Dark modes.
  /// Soft filled surfaces, pill controls, no heavy borders.
  static ThemeData getTheme(Brightness brightness, Color primaryColor) {
    final isDark = brightness == Brightness.dark;
    final effectivePrimary = primaryColor;
    final secondaryAccent =
    Color.lerp(effectivePrimary, const Color(0xFF0EA5E9), 0.45)!;
    final tertiaryAccent =
    Color.lerp(effectivePrimary, const Color(0xFF6366F1), 0.5)!;

    final baseScheme = ColorScheme.fromSeed(
      seedColor: effectivePrimary,
      brightness: brightness,
      primary: effectivePrimary,
      secondary: secondaryAccent,
      tertiary: tertiaryAccent,
      surface: isDark ? AppColors.surfaceDark : AppColors.surface,
      error: AppColors.danger,
    );

    final colorScheme = baseScheme.copyWith(
      primary: effectivePrimary,
      onPrimary: Colors.white,
      primaryContainer: isDark
          ? effectivePrimary.withValues(alpha: 0.22)
          : effectivePrimary.withValues(alpha: 0.12),
      onPrimaryContainer: isDark ? Colors.white : effectivePrimary,
      secondary: secondaryAccent,
      onSecondary: Colors.white,
      tertiary: tertiaryAccent,
      surface: isDark ? AppColors.surfaceDark : AppColors.surface,
      surfaceContainerHighest:
      isDark ? AppColors.surfaceElevatedDark : const Color(0xFFEFF4FB),
      onSurface: isDark ? AppColors.textPrimaryDark : AppColors.textPrimary,
      outline: isDark ? AppColors.borderDark : AppColors.border,
      outlineVariant: isDark
          ? Colors.white.withValues(alpha: 0.08)
          : Colors.black.withValues(alpha: 0.06),
    );

    final scaffold = isDark ? AppColors.backgroundDark : AppColors.background;
    final surface = isDark ? AppColors.surfaceDark : Colors.white;
    final textMain = isDark ? AppColors.textPrimaryDark : AppColors.textPrimary;
    final textSoft = isDark ? Colors.white60 : AppColors.textMuted;
    // Soft tinted fill used by inputs, cards and chips
    final softFill = isDark
        ? Colors.white.withValues(alpha: 0.06)
        : const Color(0xFFF1F5F9);
    const pill = StadiumBorder();

    OutlineInputBorder inputBorder(Color? color, [double width = 1]) =>
        OutlineInputBorder(
          borderRadius: BorderRadius.circular(18),
          borderSide: color == null
              ? BorderSide.none
              : BorderSide(color: color, width: width),
        );

    return ThemeData(
      useMaterial3: true,
      brightness: brightness,
      primaryColor: effectivePrimary,
      scaffoldBackgroundColor: scaffold,
      colorScheme: colorScheme,
      splashFactory: InkSparkle.splashFactory,
      visualDensity: VisualDensity.adaptivePlatformDensity,
      pageTransitionsTheme: const PageTransitionsTheme(
        builders: {
          TargetPlatform.android: ZoomPageTransitionsBuilder(),
          TargetPlatform.iOS: CupertinoPageTransitionsBuilder(),
          TargetPlatform.macOS: CupertinoPageTransitionsBuilder(),
          TargetPlatform.windows: ZoomPageTransitionsBuilder(),
          TargetPlatform.linux: ZoomPageTransitionsBuilder(),
        },
      ),
      appBarTheme: AppBarTheme(
        // Same colour as the page, so the bar feels part of the screen
        backgroundColor: scaffold,
        foregroundColor: textMain,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        scrolledUnderElevation: 0,
        centerTitle: false,
        titleTextStyle: TextStyle(
          fontSize: 20,
          fontWeight: FontWeight.w900,
          letterSpacing: -0.5,
          color: textMain,
        ),
        iconTheme: IconThemeData(color: isDark ? textMain : effectivePrimary),
      ),
      cardTheme: CardThemeData(
        color: Color.alphaBlend(
          effectivePrimary.withValues(alpha: isDark ? 0.08 : 0.045),
          surface,
        ),
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        margin: EdgeInsets.zero,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
      ),
      listTileTheme: ListTileThemeData(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        iconColor: effectivePrimary,
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: softFill,
        contentPadding:
        const EdgeInsets.symmetric(horizontal: 18, vertical: 15),
        labelStyle: TextStyle(
          fontSize: 13.5,
          fontWeight: FontWeight.w600,
          color: isDark ? AppColors.textSecondaryDark : AppColors.textMuted,
        ),
        hintStyle: TextStyle(
          fontSize: 13.5,
          color: isDark ? Colors.white38 : AppColors.textMuted,
        ),
        prefixIconColor: effectivePrimary.withValues(alpha: 0.8),
        // No outline at rest, a clear ring when focused
        border: inputBorder(null),
        enabledBorder: inputBorder(null),
        disabledBorder: inputBorder(null),
        focusedBorder: inputBorder(effectivePrimary, 2),
        errorBorder: inputBorder(AppColors.danger.withValues(alpha: 0.7)),
        focusedErrorBorder: inputBorder(AppColors.danger, 2),
      ),
      elevatedButtonTheme: ElevatedButtonThemeData(
        style: ElevatedButton.styleFrom(
          backgroundColor: effectivePrimary,
          foregroundColor: Colors.white,
          minimumSize: const Size(88, 50),
          padding: const EdgeInsets.symmetric(horizontal: 22, vertical: 13),
          shape: pill,
          textStyle: const TextStyle(fontWeight: FontWeight.w800, fontSize: 14.5),
          elevation: 0,
        ),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          backgroundColor: effectivePrimary,
          foregroundColor: Colors.white,
          minimumSize: const Size(88, 50),
          padding: const EdgeInsets.symmetric(horizontal: 22, vertical: 13),
          shape: pill,
          textStyle: const TextStyle(fontWeight: FontWeight.w800, fontSize: 14.5),
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          foregroundColor: isDark ? Colors.white : effectivePrimary,
          minimumSize: const Size(88, 50),
          padding: const EdgeInsets.symmetric(horizontal: 22, vertical: 13),
          side: BorderSide(
            color: isDark
                ? Colors.white.withValues(alpha: 0.22)
                : effectivePrimary.withValues(alpha: 0.35),
            width: 1.4,
          ),
          shape: pill,
          textStyle: const TextStyle(fontWeight: FontWeight.w800, fontSize: 14.5),
        ),
      ),
      textButtonTheme: TextButtonThemeData(
        style: TextButton.styleFrom(
          foregroundColor: effectivePrimary,
          textStyle: const TextStyle(fontWeight: FontWeight.w800),
          shape: pill,
        ),
      ),
      iconButtonTheme: IconButtonThemeData(
        style: IconButton.styleFrom(shape: const CircleBorder()),
      ),
      floatingActionButtonTheme: FloatingActionButtonThemeData(
        backgroundColor: effectivePrimary,
        foregroundColor: Colors.white,
        elevation: 4,
        extendedTextStyle:
        const TextStyle(fontWeight: FontWeight.w800, fontSize: 14.5),
        shape: const StadiumBorder(),
      ),
      chipTheme: ChipThemeData(
        backgroundColor: isDark
            ? Colors.white.withValues(alpha: 0.07)
            : effectivePrimary.withValues(alpha: 0.08),
        selectedColor: effectivePrimary,
        secondarySelectedColor: effectivePrimary,
        checkmarkColor: Colors.white,
        labelStyle: TextStyle(
          fontSize: 12.5,
          fontWeight: FontWeight.w700,
          color: isDark ? AppColors.textSecondaryDark : AppColors.textPrimary,
        ),
        secondaryLabelStyle: const TextStyle(
          fontSize: 12.5,
          fontWeight: FontWeight.w800,
          color: Colors.white,
        ),
        side: BorderSide.none,
        shape: pill,
      ),
      segmentedButtonTheme: SegmentedButtonThemeData(
        style: ButtonStyle(
          shape: const WidgetStatePropertyAll(pill),
          side: WidgetStatePropertyAll(
            BorderSide(
              color: isDark
                  ? Colors.white.withValues(alpha: 0.12)
                  : effectivePrimary.withValues(alpha: 0.2),
            ),
          ),
        ),
      ),
      tabBarTheme: TabBarThemeData(
        labelColor: effectivePrimary,
        unselectedLabelColor: textSoft,
        labelStyle: const TextStyle(fontWeight: FontWeight.w800, fontSize: 13.5),
        unselectedLabelStyle:
        const TextStyle(fontWeight: FontWeight.w600, fontSize: 13.5),
        indicatorSize: TabBarIndicatorSize.label,
        dividerColor: Colors.transparent,
      ),
      switchTheme: SwitchThemeData(
        trackOutlineColor: const WidgetStatePropertyAll(Colors.transparent),
        thumbColor: const WidgetStatePropertyAll(Colors.white),
        trackColor: WidgetStateProperty.resolveWith((states) =>
        states.contains(WidgetState.selected)
            ? effectivePrimary
            : (isDark ? Colors.white24 : const Color(0xFFCBD5E1))),
      ),
      progressIndicatorTheme: ProgressIndicatorThemeData(
        color: effectivePrimary,
        linearTrackColor: effectivePrimary.withValues(alpha: 0.12),
        linearMinHeight: 6,
      ),
      navigationBarTheme: NavigationBarThemeData(
        backgroundColor: isDark ? const Color(0xFF0B1120) : Colors.white,
        indicatorColor: effectivePrimary.withValues(alpha: isDark ? 0.26 : 0.13),
        indicatorShape: pill,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        height: 70,
        labelTextStyle: WidgetStateProperty.resolveWith((states) {
          final selected = states.contains(WidgetState.selected);
          return TextStyle(
            fontSize: 11.5,
            fontWeight: selected ? FontWeight.w800 : FontWeight.w600,
            color: selected ? effectivePrimary : textSoft,
          );
        }),
        iconTheme: WidgetStateProperty.resolveWith((states) {
          final selected = states.contains(WidgetState.selected);
          return IconThemeData(
            size: 23,
            color: selected ? effectivePrimary : textSoft,
          );
        }),
      ),
      dialogTheme: DialogThemeData(
        backgroundColor: surface,
        surfaceTintColor: Colors.transparent,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(30)),
        titleTextStyle: TextStyle(
          fontSize: 19,
          fontWeight: FontWeight.w900,
          letterSpacing: -0.3,
          color: textMain,
        ),
      ),
      bottomSheetTheme: BottomSheetThemeData(
        backgroundColor: surface,
        surfaceTintColor: Colors.transparent,
        showDragHandle: true,
        shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(32)),
        ),
      ),
      popupMenuTheme: PopupMenuThemeData(
        color: surface,
        surfaceTintColor: Colors.transparent,
        elevation: 6,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
      ),
      snackBarTheme: SnackBarThemeData(
        behavior: SnackBarBehavior.floating,
        backgroundColor: isDark ? const Color(0xFF1E293B) : const Color(0xFF0F172A),
        contentTextStyle:
        const TextStyle(color: Colors.white, fontWeight: FontWeight.w600),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
      ),
      dividerTheme: DividerThemeData(
        color: isDark
            ? Colors.white.withValues(alpha: 0.08)
            : Colors.black.withValues(alpha: 0.07),
        thickness: 1,
        space: 1,
      ),
    );
  }

  static ThemeData get lightTheme =>
      getTheme(Brightness.light, AppColors.primary);
  static ThemeData get darkTheme =>
      getTheme(Brightness.dark, AppColors.primary);
}