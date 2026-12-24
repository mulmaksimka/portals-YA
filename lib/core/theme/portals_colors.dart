import 'package:flutter/material.dart';

/// Единая цветовая система Portals ENG.
///
/// Игровые экраны должны использовать эти цвета,
/// а не создавать собственные случайные палитры.
class PortalsColors {
  PortalsColors._();

  /// Полное отображаемое название бренда (сплэш, «О приложении»).
  static const String appTitle = 'Portals ENG.';

  /// Основная палитра.
  static const Color night = Color(0xFF101020);
  static const Color nightSoft = Color(0xFF202050);
  static const Color teal = Color(0xFF209090);
  static const Color glowMint = Color(0xFF5EE2C8);
  static const Color mint = Color(0xFFA8F0DB);
  static const Color violet = Color(0xFF705090);
  static const Color indigo = Color(0xFF403070);

  /// Совместимость с ранее написанными экранами:
  /// основной цвет бренда (как teal).
  static const Color primary = teal;

  /// Поверхности.
  static const Color surface = Color(0xFF181830);
  static const Color surfaceRaised = Color(0xFF252546);
  static const Color surfaceSelected = Color(0xFF283C50);

  /// Текст.
  static const Color textPrimary = Color(0xFFF7F8FF);
  static const Color textSecondary = Color(0xFFBABDD4);
  static const Color textMuted = Color(0xFF969AB9);

  /// Состояния.
  static const Color success = Color(0xFF55D9A4);
  static const Color error = Color(0xFFFF7189);
  static const Color warning = Color(0xFFFFC76B);
  static const Color information = Color(0xFF68BFFF);

  /// Игровая экономика.
  static const Color gold = Color(0xFFFFD166);
  static const Color experience = Color(0xFFAB91FF);
  static const Color energy = Color(0xFF5EE2C8);

  /// Редкость предметов.
  static const Color common = Color(0xFFB2BACD);
  static const Color rare = Color(0xFF62B5FF);
  static const Color legendary = Color(0xFFFFC857);

  /// Интерфейс.
  static const Color divider = Color(0xFF343452);
  static const Color disabled = Color(0xFF565B75);
  static const Color transparent = Colors.transparent;

  /// Уровни CEFR.
  static const Color levelA1 = Color(0xFF5EE2C8);
  static const Color levelA2 = Color(0xFF67C8FF);
  static const Color levelB1 = Color(0xFFB58CFF);
  static const Color levelB2 = Color(0xFFFFC66B);
  static const Color levelC1 = Color(0xFFFF8FC8);

  /// Градиент основного фона.
  static const LinearGradient backgroundGradient = LinearGradient(
    begin: Alignment.topCenter,
    end: Alignment.bottomCenter,
    colors: [
      Color(0xFF202044),
      Color(0xFF15152D),
      night,
    ],
  );

  /// Главный портал.
  static const LinearGradient portalGradient = LinearGradient(
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
    colors: [glowMint, teal, indigo, violet],
  );

  /// Основная кнопка.
  static const LinearGradient primaryGradient = LinearGradient(
    begin: Alignment.centerLeft,
    end: Alignment.centerRight,
    colors: [glowMint, mint],
  );

  /// Карточки персонажа.
  static const LinearGradient heroGradient = LinearGradient(
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
    colors: [indigo, nightSoft, surface],
  );

  /// Легендарная награда.
  static const LinearGradient legendaryGradient = LinearGradient(
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
    colors: [
      Color(0xFFFFE89C),
      Color(0xFFFFC857),
      Color(0xFFE68B32),
    ],
  );

  static Color forLevel(String level) {
    switch (level.toUpperCase()) {
      case 'A2':
        return levelA2;
      case 'B1':
        return levelB1;
      case 'B2':
        return levelB2;
      case 'C1':
        return levelC1;
      default:
        return levelA1;
    }
  }

  static Color forRarity(String rarity) {
    switch (rarity.toLowerCase()) {
      case 'rare':
        return rare;
      case 'legendary':
        return legendary;
      default:
        return common;
    }
  }
}
