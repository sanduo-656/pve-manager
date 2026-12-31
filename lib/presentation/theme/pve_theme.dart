import 'package:flutter/material.dart';

abstract final class PveTheme {
  // Slate Glass & Precision Indigo tokens (WCAG AA verified in OpenPencil)
  static const fieldFill = Color(0xFFF8FAFC);
  static const formBorder = Color(0xFFC7D2FE);
  static const dangerBorder = Color(0xFFFECACA);
  static const cpuTrack = Color(0xFF4F63D8);
  static const memoryTrack = Color(0xFF0D9488);
  static const primaryBlue = Color(0xFF2F45C8);
  static const primarySoft = Color(0xFFEEF1FF);
  static const accentOrange = Color(0xFFF59E0B);
  static const background = Color(0xFFF4F6FA);
  static const cardBorder = Color(0xFFE4E9F2);
  static const dividerColor = Color(0xFFEEF1F6);
  static const subtleSurface = Color(0xFFEEF2F7);
  static const textColor = Color(0xFF0F172A);
  static const bodyText = Color(0xFF334155);
  static const secondaryText = Color(0xFF526074);
  static const hintText = Color(0xFF64748B);
  static const heroStart = Color(0xFF131C33);
  static const heroEnd = Color(0xFF233566);
  static const onlineText = Color(0xFF047857);
  static const onlineDot = Color(0xFF10B981);
  static const onlineSoft = Color(0xFFECFDF5);
  static const warnText = Color(0xFF92400E);
  static const warnDot = Color(0xFFF59E0B);
  static const warnSoft = Color(0xFFFFFBEB);
  static const infoText = Color(0xFF1E3A8A);
  static const infoDot = Color(0xFF3B5BFF);
  static const infoSoft = Color(0xFFEEF1FF);
  static const offlineText = Color(0xFF991B1B);
  static const offlineDot = Color(0xFFEF4444);
  static const offlineSoft = Color(0xFFFEF2F2);
  static const tealAccent = Color(0xFF0F766E);
  static const tealSoft = Color(0xFFECFEFF);
  static const fontFamily = 'Noto Sans SC';

  static const cardShadow = <BoxShadow>[
    BoxShadow(color: Color(0x080F172A), blurRadius: 12, offset: Offset(0, 2)),
  ];

  static const heroShadow = <BoxShadow>[
    BoxShadow(color: Color(0x26131C33), blurRadius: 24, offset: Offset(0, 10)),
  ];

  static TextStyle text(
    double size,
    double lineHeight, {
    FontWeight weight = FontWeight.w400,
    Color color = textColor,
    double letterSpacing = 0,
  }) => TextStyle(
    fontFamily: fontFamily,
    fontSize: size,
    height: lineHeight / size,
    fontWeight: weight,
    letterSpacing: letterSpacing,
    color: color,
  );

  static ThemeData light() {
    final colors =
        ColorScheme.fromSeed(
          seedColor: primaryBlue,
          brightness: Brightness.light,
        ).copyWith(
          primary: primaryBlue,
          onPrimary: Colors.white,
          primaryContainer: primarySoft,
          onPrimaryContainer: primaryBlue,
          secondary: tealAccent,
          surface: Colors.white,
          onSurface: textColor,
          onSurfaceVariant: secondaryText,
          surfaceContainerLowest: const Color(0xFFF8FAFC),
          surfaceContainerLow: subtleSurface,
          surfaceContainer: const Color(0xFFE9EDF5),
          surfaceContainerHigh: const Color(0xFFE2E8F0),
          surfaceContainerHighest: const Color(0xFFCBD5E1),
          outline: const Color(0xFF94A3B8),
          outlineVariant: cardBorder,
          error: offlineText,
        );
    final shape = RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(12),
    );
    final border = OutlineInputBorder(
      borderRadius: BorderRadius.circular(11),
      borderSide: const BorderSide(color: cardBorder),
    );
    return ThemeData(
      useMaterial3: true,
      colorScheme: colors,
      fontFamily: fontFamily,
      scaffoldBackgroundColor: background,
      textTheme: TextTheme(
        displayLarge: text(36, 46, weight: FontWeight.w700),
        displayMedium: text(32, 42, weight: FontWeight.w700),
        displaySmall: text(28, 38, weight: FontWeight.w700),
        headlineLarge: text(28, 40, weight: FontWeight.w700),
        headlineMedium: text(
          24,
          32,
          weight: FontWeight.w700,
          letterSpacing: -0.4,
        ),
        headlineSmall: text(
          22,
          30,
          weight: FontWeight.w700,
          letterSpacing: -0.3,
        ),
        titleLarge: text(20, 28, weight: FontWeight.w700, letterSpacing: -0.2),
        titleMedium: text(14, 20, weight: FontWeight.w600),
        titleSmall: text(13, 19, weight: FontWeight.w600),
        bodyLarge: text(13, 19),
        bodyMedium: text(12, 17),
        bodySmall: text(11, 16),
        labelLarge: text(14, 20, weight: FontWeight.w600),
        labelMedium: text(12, 17, weight: FontWeight.w500),
        labelSmall: text(11, 16, weight: FontWeight.w600),
      ),
      appBarTheme: AppBarTheme(
        backgroundColor: background,
        foregroundColor: textColor,
        elevation: 0,
        scrolledUnderElevation: 0,
        surfaceTintColor: Colors.transparent,
        titleTextStyle: text(
          24,
          32,
          weight: FontWeight.w700,
          letterSpacing: -0.4,
        ),
      ),
      cardTheme: CardThemeData(
        color: Colors.white,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        margin: EdgeInsets.zero,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(16),
          side: const BorderSide(color: cardBorder),
        ),
      ),
      dividerTheme: const DividerThemeData(
        color: dividerColor,
        space: 1,
        thickness: 1,
      ),
      inputDecorationTheme: InputDecorationTheme(
        isDense: true,
        filled: true,
        fillColor: const Color(0xFFF8FAFC),
        contentPadding: const EdgeInsets.symmetric(
          horizontal: 13,
          vertical: 13.5,
        ),
        border: border,
        enabledBorder: border,
        focusedBorder: border.copyWith(
          borderSide: const BorderSide(color: primaryBlue, width: 1.5),
        ),
        hintStyle: text(13, 19, color: hintText),
        errorStyle: text(11, 16, color: colors.error),
      ),
      searchBarTheme: SearchBarThemeData(
        backgroundColor: const WidgetStatePropertyAll(Colors.white),
        elevation: const WidgetStatePropertyAll(0),
        surfaceTintColor: const WidgetStatePropertyAll(Colors.transparent),
        overlayColor: const WidgetStatePropertyAll(Colors.transparent),
        side: const WidgetStatePropertyAll(BorderSide(color: cardBorder)),
        shape: WidgetStatePropertyAll(
          RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
        ),
        hintStyle: WidgetStatePropertyAll(text(13, 19, color: hintText)),
        textStyle: WidgetStatePropertyAll(text(13, 19)),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          minimumSize: const Size(48, 50),
          padding: const EdgeInsets.symmetric(horizontal: 16),
          textStyle: text(14, 20, weight: FontWeight.w600),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
          ),
          tapTargetSize: MaterialTapTargetSize.shrinkWrap,
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          minimumSize: const Size(48, 46),
          backgroundColor: Colors.white,
          foregroundColor: bodyText,
          side: const BorderSide(color: cardBorder),
          textStyle: text(13, 19, weight: FontWeight.w600),
          shape: shape,
          tapTargetSize: MaterialTapTargetSize.shrinkWrap,
        ),
      ),
      textButtonTheme: TextButtonThemeData(
        style: TextButton.styleFrom(
          minimumSize: const Size(48, 44),
          foregroundColor: secondaryText,
          textStyle: text(13, 19, weight: FontWeight.w500),
          shape: shape,
          tapTargetSize: MaterialTapTargetSize.shrinkWrap,
        ),
      ),
      floatingActionButtonTheme: FloatingActionButtonThemeData(
        backgroundColor: primaryBlue,
        foregroundColor: Colors.white,
        elevation: 0,
        shape: shape,
      ),
      dialogTheme: DialogThemeData(
        backgroundColor: Colors.white,
        surfaceTintColor: Colors.transparent,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
      ),
      snackBarTheme: const SnackBarThemeData(
        behavior: SnackBarBehavior.floating,
      ),
    );
  }
}
