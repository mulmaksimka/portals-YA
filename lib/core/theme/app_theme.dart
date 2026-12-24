import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'portals_colors.dart';

export 'portals_colors.dart';

class AppTheme {
  AppTheme._();

  static const String fontFamily = 'Nunito';

  /// Совместимость с ранее написанными игровыми экранами.
  static const Color portalTeal = PortalsColors.glowMint;
  static const Color portalPurple = PortalsColors.violet;
  static const Color portalMint = PortalsColors.mint;
  static const Color background = PortalsColors.night;
  static const Color surface = PortalsColors.surface;
  static const Color gold = PortalsColors.gold;
  static const Color success = PortalsColors.success;
  static const Color error = PortalsColors.error;

  static ThemeData get dark {
    const ColorScheme colorScheme = ColorScheme.dark(
      primary: PortalsColors.glowMint,
      onPrimary: PortalsColors.night,
      secondary: PortalsColors.mint,
      onSecondary: PortalsColors.night,
      surface: PortalsColors.surface,
      onSurface: PortalsColors.textPrimary,
      error: PortalsColors.error,
      onError: PortalsColors.night,
    );

    return ThemeData(
      useMaterial3: true,
      brightness: Brightness.dark,
      colorScheme: colorScheme,
      fontFamily: fontFamily,
      scaffoldBackgroundColor: PortalsColors.night,
      canvasColor: PortalsColors.night,
      splashFactory: InkRipple.splashFactory,
      appBarTheme: const AppBarTheme(
        elevation: 0,
        scrolledUnderElevation: 0,
        backgroundColor: PortalsColors.night,
        foregroundColor: PortalsColors.textPrimary,
        centerTitle: false,
        surfaceTintColor: Colors.transparent,
        systemOverlayStyle: SystemUiOverlayStyle(
          statusBarColor: Colors.transparent,
          statusBarIconBrightness: Brightness.light,
          systemNavigationBarColor: PortalsColors.night,
          systemNavigationBarIconBrightness: Brightness.light,
        ),
      ),
      textTheme: const TextTheme(
        displayLarge: TextStyle(
          fontFamily: fontFamily,
          color: PortalsColors.textPrimary,
          fontSize: 48,
          fontWeight: FontWeight.w900,
          height: 1.1,
        ),
        displayMedium: TextStyle(
          fontFamily: fontFamily,
          color: PortalsColors.textPrimary,
          fontSize: 40,
          fontWeight: FontWeight.w900,
          height: 1.15,
        ),
        headlineLarge: TextStyle(
          fontFamily: fontFamily,
          color: PortalsColors.textPrimary,
          fontSize: 32,
          fontWeight: FontWeight.w900,
        ),
        headlineMedium: TextStyle(
          fontFamily: fontFamily,
          color: PortalsColors.textPrimary,
          fontSize: 28,
          fontWeight: FontWeight.w800,
        ),
        headlineSmall: TextStyle(
          fontFamily: fontFamily,
          color: PortalsColors.textPrimary,
          fontSize: 24,
          fontWeight: FontWeight.w800,
        ),
        titleLarge: TextStyle(
          fontFamily: fontFamily,
          color: PortalsColors.textPrimary,
          fontSize: 21,
          fontWeight: FontWeight.w800,
        ),
        titleMedium: TextStyle(
          fontFamily: fontFamily,
          color: PortalsColors.textPrimary,
          fontSize: 17,
          fontWeight: FontWeight.w700,
        ),
        titleSmall: TextStyle(
          fontFamily: fontFamily,
          color: PortalsColors.textSecondary,
          fontSize: 15,
          fontWeight: FontWeight.w700,
        ),
        bodyLarge: TextStyle(
          fontFamily: fontFamily,
          color: PortalsColors.textPrimary,
          fontSize: 17,
          height: 1.45,
        ),
        bodyMedium: TextStyle(
          fontFamily: fontFamily,
          color: PortalsColors.textSecondary,
          fontSize: 15,
          height: 1.45,
        ),
        bodySmall: TextStyle(
          fontFamily: fontFamily,
          color: PortalsColors.textMuted,
          fontSize: 13,
          height: 1.4,
        ),
        labelLarge: TextStyle(
          fontFamily: fontFamily,
          fontSize: 16,
          fontWeight: FontWeight.w800,
        ),
        labelMedium: TextStyle(
          fontFamily: fontFamily,
          fontSize: 13,
          fontWeight: FontWeight.w700,
        ),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          backgroundColor: PortalsColors.glowMint,
          foregroundColor: PortalsColors.night,
          disabledBackgroundColor: PortalsColors.disabled,
          disabledForegroundColor: PortalsColors.textSecondary,
          minimumSize: const Size(64, 54),
          padding: const EdgeInsets.symmetric(horizontal: 22, vertical: 14),
          textStyle: const TextStyle(
            fontFamily: fontFamily,
            fontSize: 17,
            fontWeight: FontWeight.w800,
          ),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(18),
          ),
        ),
      ),
      elevatedButtonTheme: ElevatedButtonThemeData(
        style: ElevatedButton.styleFrom(
          elevation: 0,
          backgroundColor: PortalsColors.glowMint,
          foregroundColor: PortalsColors.night,
          minimumSize: const Size(64, 54),
          padding: const EdgeInsets.symmetric(horizontal: 22, vertical: 14),
          textStyle: const TextStyle(
            fontFamily: fontFamily,
            fontSize: 17,
            fontWeight: FontWeight.w800,
          ),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(18),
          ),
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          foregroundColor: PortalsColors.glowMint,
          minimumSize: const Size(64, 52),
          side: const BorderSide(color: PortalsColors.teal, width: 1.5),
          textStyle: const TextStyle(
            fontFamily: fontFamily,
            fontSize: 16,
            fontWeight: FontWeight.w800,
          ),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(18),
          ),
        ),
      ),
      textButtonTheme: TextButtonThemeData(
        style: TextButton.styleFrom(
          foregroundColor: PortalsColors.glowMint,
          textStyle: const TextStyle(
            fontFamily: fontFamily,
            fontSize: 15,
            fontWeight: FontWeight.w700,
          ),
        ),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: PortalsColors.surfaceRaised,
        contentPadding: const EdgeInsets.symmetric(horizontal: 18, vertical: 18),
        hintStyle: const TextStyle(color: PortalsColors.textMuted),
        labelStyle: const TextStyle(color: PortalsColors.textSecondary),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(16),
          borderSide: BorderSide.none,
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(16),
          borderSide: const BorderSide(color: PortalsColors.divider),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(16),
          borderSide: const BorderSide(
            color: PortalsColors.glowMint,
            width: 2,
          ),
        ),
        errorBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(16),
          borderSide: const BorderSide(color: PortalsColors.error),
        ),
      ),
      dividerTheme: const DividerThemeData(
        color: PortalsColors.divider,
        thickness: 1,
        space: 1,
      ),
      progressIndicatorTheme: const ProgressIndicatorThemeData(
        color: PortalsColors.glowMint,
        linearTrackColor: PortalsColors.surfaceRaised,
        circularTrackColor: PortalsColors.surfaceRaised,
      ),
      snackBarTheme: SnackBarThemeData(
        backgroundColor: PortalsColors.surfaceRaised,
        contentTextStyle: const TextStyle(
          fontFamily: fontFamily,
          color: PortalsColors.textPrimary,
          fontSize: 15,
        ),
        actionTextColor: PortalsColors.glowMint,
        behavior: SnackBarBehavior.floating,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(16),
        ),
      ),
      iconTheme: const IconThemeData(
        color: PortalsColors.textPrimary,
        size: 24,
      ),
      navigationBarTheme: NavigationBarThemeData(
        backgroundColor: PortalsColors.surface,
        indicatorColor: PortalsColors.teal.withValues(alpha: 0.35),
        surfaceTintColor: Colors.transparent,
      ),
      bottomSheetTheme: const BottomSheetThemeData(
        backgroundColor: PortalsColors.surface,
        surfaceTintColor: Colors.transparent,
        showDragHandle: true,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
        ),
      ),
    );
  }
}
