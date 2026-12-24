import 'dart:math';

/// Редкость предмета лута из рейда.
enum LootRarity { common, rare, legendary }

/// Человекочитаемое название редкости.
String lootRarityLabel(LootRarity rarity) {
  switch (rarity) {
    case LootRarity.common:
      return 'обычный';
    case LootRarity.rare:
      return 'редкий';
    case LootRarity.legendary:
      return 'легендарный';
  }
}

/// Предмет лута. Никаких чужих торговых марок — всё придумано
/// для мира Portals.
class LootItem {
  const LootItem({
    required this.id,
    required this.name,
    required this.rarity,
  });

  /// Уникальный ключ предмета (для хранения в инвентаре).
  final String id;

  /// Название по-русски, как показываем игроку.
  final String name;

  final LootRarity rarity;
}

/// Каталог лута. Обычные предметы — мелочь из пещеры,
/// редкие — инструменты искателя порталов,
/// легендарные — артефакты самого мира Portals.
const List<LootItem> lootItems = <LootItem>[
  // Обычные (5)
  LootItem(id: 'torch', name: 'Факел путника', rarity: LootRarity.common),
  LootItem(id: 'boots', name: 'Кожаные сапоги', rarity: LootRarity.common),
  LootItem(id: 'flask', name: 'Фляга с водой', rarity: LootRarity.common),
  LootItem(id: 'key', name: 'Медный ключ', rarity: LootRarity.common),
  LootItem(id: 'quiver', name: 'Колчан стрел', rarity: LootRarity.common),
  // Редкие (4)
  LootItem(id: 'compass', name: 'Лунный компас', rarity: LootRarity.rare),
  LootItem(id: 'dagger', name: 'Кинжал торговца', rarity: LootRarity.rare),
  LootItem(id: 'amulet', name: 'Амулет порталов', rarity: LootRarity.rare),
  LootItem(id: 'map', name: 'Карта подземелий', rarity: LootRarity.rare),
  // Легендарные (3)
  LootItem(id: 'crown', name: 'Корона Хранителя', rarity: LootRarity.legendary),
  LootItem(id: 'orb', name: 'Сфера миров', rarity: LootRarity.legendary),
  LootItem(id: 'sword', name: 'Меч порталов', rarity: LootRarity.legendary),
];

/// Случайный предмет из сундука: обычный ~70%, редкий ~25%,
/// легендарный ~5%.
LootItem rollLoot(Random rnd) {
  final double roll = rnd.nextDouble();
  final LootRarity rarity =
      roll < 0.70 ? LootRarity.common : (roll < 0.95 ? LootRarity.rare : LootRarity.legendary);
  final List<LootItem> pool = lootItems
      .where((LootItem it) => it.rarity == rarity)
      .toList()
    ..shuffle(rnd);
  return pool.first;
}

/// Гарантированный легендарный предмет — награда за победу над боссом.
LootItem rollLegendaryLoot(Random rnd) {
  final List<LootItem> pool = lootItems
      .where((LootItem it) => it.rarity == LootRarity.legendary)
      .toList()
    ..shuffle(rnd);
  return pool.first;
}
