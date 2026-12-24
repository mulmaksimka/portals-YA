import 'package:flutter/material.dart';

/// Палитра бренда Portals ENG. — снята с финальной иконки
/// (сияющий портал-хаб, бирюза-фиолет).
/// Правило из ТЗ: палитра едина для всех миров, у миров — свои
/// акценты поверх этой базы.
abstract class PortalsColors {
  /// Полное отображаемое название бренда (сплэш, «О приложении»).
  static const String appTitle = 'Portals ENG.';

  static const Color mint = Color(0xFFA8F0DB); // светлый мятный (верх градиента)
  static const Color teal = Color(0xFF209090); // основной бирюзовый
  static const Color tealDeep = Color(0xFF103060); // глубокий сине-бирюзовый
  static const Color violet = Color(0xFF705090); // акцентный фиолетовый
  static const Color indigo = Color(0xFF403070); // тёмный фиолетовый
  static const Color night = Color(0xFF101020); // фон тёмной темы
  static const Color nightSoft = Color(0xFF202050); // поверхности тёмной темы
  static const Color glowMint = Color(0xFF5EE2C8); // неоновое свечение
  static const Color paper = Color(0xFFFCFCFC); // фон светлой темы
  static const Color primary = teal; // основной цвет бренда (как teal)

  /// Градиент бренда (буквы логотипа, кнопки, прогресс-бары).
  static const LinearGradient brandGradient = LinearGradient(
    begin: Alignment.topCenter,
    end: Alignment.bottomCenter,
    colors: [mint, teal],
  );

  /// Фоновый градиент тёмной темы (как у иконки: глубина → свечение).
  static const LinearGradient darkBackground = LinearGradient(
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
    colors: [night, indigo, nightSoft],
    stops: [0.0, 0.55, 1.0],
  );

  /// Свечение для «портальных» элементов (через BoxShadow).
  static const List<BoxShadow> portalGlow = [
    BoxShadow(color: Color(0x665EE2C8), blurRadius: 24, spreadRadius: 2),
  ];
}

/// Единая тема оформления Portals.
///
/// Сохраняет прежние имена констант (их используют экраны игры), а
/// значения берёт из новой палитры PortalsColors — визуально игра
/// теперь в цветах иконки-портала.
class AppTheme {
  AppTheme._();

  static const Color background = PortalsColors.night;
  static const Color surface = PortalsColors.nightSoft;
  static const Color portalPurple = PortalsColors.violet;
  static const Color portalTeal = PortalsColors.glowMint;

  static ThemeData dark() {
    final ColorScheme scheme = ColorScheme.fromSeed(
      seedColor: PortalsColors.teal,
      brightness: Brightness.dark,
    ).copyWith(
      surface: surface,
      secondary: portalTeal,
      tertiary: portalPurple,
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
      progressIndicatorTheme: const ProgressIndicatorThemeData(
        color: PortalsColors.glowMint,
        linearTrackColor: Color(0x33209090),
      ),
    );
  }
}
