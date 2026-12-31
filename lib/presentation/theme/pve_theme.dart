import 'package:flutter/material.dart';

abstract final class PveTheme {
  static bool dark = false;
  static Color get card => dark ? const Color(0xff111a2e) : Colors.white;
  static Color get solid => dark ? const Color(0xff3b52d4) : primaryBlue;
  static Color get selected => dark ? const Color(0xff1a2752) : primarySoft;
  static Color get darkButton => dark ? solid : textColor;
  static Color get track => dark ? cardBorder : const Color(0xffe6ecf5);
  static Color get caution => dark ? warnSoft : const Color(0xfffef3c7);
  static Color get fieldFill =>
      dark ? const Color(0xff16213A) : const Color(0xFFF8FAFC);
  static Color get formBorder =>
      dark ? const Color(0xff405692) : const Color(0xFFC7D2FE);
  static Color get dangerBorder =>
      dark ? const Color(0xff74313B) : const Color(0xFFFECACA);
  static Color get cpuTrack =>
      dark ? const Color(0xff8CA2FF) : const Color(0xFF4F63D8);
  static Color get memoryTrack =>
      dark ? const Color(0xff2DD4BF) : const Color(0xFF0D9488);
  static Color get primaryBlue =>
      dark ? const Color(0xff8CA2FF) : const Color(0xFF2F45C8);
  static Color get primarySoft =>
      dark ? const Color(0xff1D2B59) : const Color(0xFFEEF1FF);
  static Color get accentOrange =>
      dark ? const Color(0xffFCD34D) : const Color(0xFFF59E0B);
  static Color get background =>
      dark ? const Color(0xff0B1120) : const Color(0xFFF4F6FA);
  static Color get cardBorder =>
      dark ? const Color(0xff22304D) : const Color(0xFFE4E9F2);
  static Color get dividerColor =>
      dark ? const Color(0xff1C2942) : const Color(0xFFEEF1F6);
  static Color get subtleSurface =>
      dark ? const Color(0xff192540) : const Color(0xFFEEF2F7);
  static Color get textColor =>
      dark ? const Color(0xffF1F5F9) : const Color(0xFF0F172A);
  static Color get bodyText =>
      dark ? const Color(0xffCBD5E1) : const Color(0xFF334155);
  static Color get secondaryText =>
      dark ? const Color(0xffA8B6CC) : const Color(0xFF526074);
  static Color get hintText =>
      dark ? const Color(0xffA8B6CC) : const Color(0xFF64748B);
  static Color get heroStart =>
      dark ? const Color(0xff162347) : const Color(0xFF131C33);
  static Color get heroEnd =>
      dark ? const Color(0xff22356B) : const Color(0xFF233566);
  static Color get onlineText =>
      dark ? const Color(0xff6EE7B7) : const Color(0xFF047857);
  static Color get onlineDot =>
      dark ? const Color(0xff34D399) : const Color(0xFF10B981);
  static Color get onlineSoft =>
      dark ? const Color(0xff0D2F27) : const Color(0xFFECFDF5);
  static Color get warnText =>
      dark ? const Color(0xffFCD34D) : const Color(0xFF92400E);
  static Color get warnDot =>
      dark ? const Color(0xffFCD34D) : const Color(0xFFF59E0B);
  static Color get warnSoft =>
      dark ? const Color(0xff3B2F12) : const Color(0xFFFFFBEB);
  static Color get infoText =>
      dark ? const Color(0xff93C5FD) : const Color(0xFF1E3A8A);
  static Color get infoDot =>
      dark ? const Color(0xff8CA2FF) : const Color(0xFF3B5BFF);
  static Color get infoSoft =>
      dark ? const Color(0xff172850) : const Color(0xFFEEF1FF);
  static Color get offlineText =>
      dark ? const Color(0xffFCA5A5) : const Color(0xFF991B1B);
  static Color get offlineDot =>
      dark ? const Color(0xffF87171) : const Color(0xFFEF4444);
  static Color get offlineSoft =>
      dark ? const Color(0xff3B1519) : const Color(0xFFFEF2F2);
  static Color get tealAccent =>
      dark ? const Color(0xff2DD4BF) : const Color(0xFF0F766E);
  static Color get tealSoft =>
      dark ? const Color(0xff0D2F27) : const Color(0xFFECFEFF);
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
    Color? color,
    double letterSpacing = 0,
  }) => TextStyle(
    fontFamily: fontFamily,
    fontSize: size,
    height: lineHeight / size,
    fontWeight: weight,
    letterSpacing: letterSpacing,
    color: color ?? textColor,
  );

  static ThemeData light() {
    final colors =
        ColorScheme.fromSeed(
          seedColor: primaryBlue,
          brightness: dark ? Brightness.dark : Brightness.light,
        ).copyWith(
          primary: solid,
          onPrimary: Colors.white,
          primaryContainer: primarySoft,
          onPrimaryContainer: primaryBlue,
          secondary: tealAccent,
          surface: card,
          onSurface: textColor,
          onSurfaceVariant: secondaryText,
          surfaceContainerLowest: card,
          surfaceContainerLow: subtleSurface,
          surfaceContainer: subtleSurface,
          surfaceContainerHigh: subtleSurface,
          surfaceContainerHighest: subtleSurface,
          outline: const Color(0xFF94A3B8),
          outlineVariant: cardBorder,
          error: offlineText,
        );
    final shape = RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(12),
    );
    final border = OutlineInputBorder(
      borderRadius: BorderRadius.circular(11),
      borderSide: BorderSide(color: cardBorder),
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
        color: card,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        margin: EdgeInsets.zero,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(16),
          side: BorderSide(color: cardBorder),
        ),
      ),
      dividerTheme: DividerThemeData(
        color: dividerColor,
        space: 1,
        thickness: 1,
      ),
      inputDecorationTheme: InputDecorationTheme(
        isDense: true,
        filled: true,
        fillColor: fieldFill,
        contentPadding: const EdgeInsets.symmetric(
          horizontal: 13,
          vertical: 13.5,
        ),
        border: border,
        enabledBorder: border,
        focusedBorder: border.copyWith(
          borderSide: BorderSide(color: primaryBlue, width: 1.5),
        ),
        hintStyle: text(13, 19, color: hintText),
        errorStyle: text(11, 16, color: colors.error),
      ),
      searchBarTheme: SearchBarThemeData(
        backgroundColor: WidgetStatePropertyAll(card),
        elevation: const WidgetStatePropertyAll(0),
        surfaceTintColor: const WidgetStatePropertyAll(Colors.transparent),
        overlayColor: const WidgetStatePropertyAll(Colors.transparent),
        side: WidgetStatePropertyAll(BorderSide(color: cardBorder)),
        shape: WidgetStatePropertyAll(
          RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
        ),
        hintStyle: WidgetStatePropertyAll(text(13, 19, color: hintText)),
        textStyle: WidgetStatePropertyAll(text(13, 19)),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          backgroundColor: solid,
          foregroundColor: Colors.white,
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
          backgroundColor: card,
          foregroundColor: bodyText,
          side: BorderSide(color: cardBorder),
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
        backgroundColor: solid,
        foregroundColor: Colors.white,
        elevation: 0,
        shape: shape,
      ),
      dialogTheme: DialogThemeData(
        backgroundColor: card,
        surfaceTintColor: Colors.transparent,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
      ),
      bottomSheetTheme: BottomSheetThemeData(backgroundColor: card),
      popupMenuTheme: PopupMenuThemeData(color: card),
      snackBarTheme: SnackBarThemeData(
        backgroundColor: dark ? subtleSurface : null,
        contentTextStyle: dark ? text(14, 20) : null,
        behavior: SnackBarBehavior.floating,
      ),
    );
  }
}
