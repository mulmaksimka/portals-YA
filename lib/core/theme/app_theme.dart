import 'package:flutter/material.dart';

/// Единая тема оформления Portals.
///
/// Тёмная «портальная» палитра: глубокий индиго-фон,
/// фиолетовые и бирюзовые акценты порталов.
class AppTheme {
  AppTheme._();

  static const Color background = Color(0xFF101426);
  static const Color surface = Color(0xFF1B2140);
  static const Color portalPurple = Color(0xFF7C4DFF);
  static const Color portalTeal = Color(0xFF00E5C0);

  static ThemeData dark() {
    final ColorScheme scheme = ColorScheme.fromSeed(
      seedColor: portalPurple,
      brightness: Brightness.dark,
    ).copyWith(
      surface: surface,
      secondary: portalTeal,
    );

    return ThemeData(
      useMaterial3: true,
      colorScheme: scheme,
      scaffoldBackgroundColor: background,
      appBarTheme: const AppBarTheme(
        backgroundColor: Colors.transparent,
        centerTitle: true,
      ),
      cardTheme: const CardThemeData(
        color: surface,
        elevation: 0,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.all(Radius.circular(20)),
        ),
      ),
      snackBarTheme: const SnackBarThemeData(
        behavior: SnackBarBehavior.floating,
      ),
    );
  }
}
