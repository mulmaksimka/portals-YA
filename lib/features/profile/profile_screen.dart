import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/storage/profile_store.dart';
import '../../core/theme/app_theme.dart';
import '../../data/loot_items.dart';
import '../hero/hero_progress.dart';
import '../statistics/statistics_section.dart';

/// Профиль игрока: карточка героя, статистика, ачивки и инвентарь.
class ProfileScreen extends ConsumerWidget {
  const ProfileScreen({super.key});

  static const List<String> _cefrByLevelIndex = <String>['A1', 'A2', 'B1'];

  static const List<(String, IconData)> _achievementSlots = <(String, IconData)>[
    ('Первый портал', Icons.blur_circular_outlined),
    ('Снайпер', Icons.gps_fixed_outlined),
    ('Тень страха', Icons.nightlight_outlined),
    ('Словоед', Icons.restaurant_outlined),
    ('Собиратель', Icons.inventory_2_outlined),
    ('Разведчик', Icons.travel_explore_outlined),
  ];

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final ProfileStore store = ref.watch(profileStoreProvider);
    final TextTheme textTheme = Theme.of(context).textTheme;

    final int heroLevel = heroLevelFor(store.xp);
    final String rank = heroRankFor(heroLevel);

    final List<String> inventoryIds = store.inventory;
    final List<LootItem> inventory = <LootItem>[
      for (final String id in inventoryIds)
        for (final LootItem item in lootItems)
          if (item.id == id) item,
    ];

    return Scaffold(
      appBar: AppBar(title: const Text('Профиль'), centerTitle: true),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
          children: [
            // Карточка игрока.
            Container(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                  colors: [
                    AppTheme.portalTeal.withValues(alpha: 0.35),
                    Colors.deepPurple.withValues(alpha: 0.35),
                  ],
                ),
                borderRadius: BorderRadius.circular(20),
              ),
              padding: const EdgeInsets.all(20),
              child: Column(
                children: [
                  Container(
                    width: 84,
                    height: 84,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: Colors.white12,
                      border: Border.all(
                          color: AppTheme.portalTeal, width: 3),
                    ),
                    child: const Icon(Icons.auto_awesome,
                        color: Colors.amberAccent, size: 40),
                  ),
                  const SizedBox(height: 10),
                  Text(
                    'Хранитель порталов',
                    style: textTheme.titleLarge
                        ?.copyWith(fontWeight: FontWeight.bold),
                  ),
                  Text(
                    'Уровень английского: ${store.level}'
                    ' · звание: $rank (герой ур. $heroLevel)',
                    style: textTheme.bodySmall
                        ?.copyWith(color: Colors.white70),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 16),
            // Статистика.
            Text('Статистика',
                style: textTheme.titleMedium
                    ?.copyWith(color: AppTheme.portalTeal)),
            const SizedBox(height: 8),
            Row(
              children: [
                _statCard(context, Icons.monetization_on_outlined,
                    '${store.coins}', 'монет'),
                const SizedBox(width: 10),
                _statCard(context, Icons.bolt_outlined, '${store.xp}',
                    'опыта'),
                const SizedBox(width: 10),
                _statCard(context, Icons.star_border, '${_starsTotal(store)}',
                    'звёзд'),
              ],
            ),
            const SizedBox(height: 8),
            // Серия дней (стрик): растёт, пока каждый день есть хотя бы
            // одна тренировка — любая из активностей игры.
            Card(
              child: ListTile(
                leading: const Icon(
                    Icons.local_fire_department_outlined,
                    color: Colors.amberAccent),
                title: Text('Серия дней: ${store.streak.current}'),
                subtitle: Text(
                  'Рекорд: ${store.streak.best}. Серия растёт, пока '
                  'каждый день есть хотя бы одна тренировка — '
                  'сессия, чек, тренировка, босс или диалог.',
                ),
              ),
            ),
            const SizedBox(height: 16),
            // Прогресс миров.
            Text('Прогресс миров',
                style: textTheme.titleMedium
                    ?.copyWith(color: AppTheme.portalTeal)),
            const SizedBox(height: 8),
            Card(
              child: Padding(
                padding: const EdgeInsets.all(12),
                child: Column(
                  children: [
                    for (int l = 1; l <= 3; l++)
                      Padding(
                        padding: const EdgeInsets.only(bottom: 8),
                        child: Row(
                          children: [
                            Expanded(
                              child: Text(
                                '${_cefrByLevelIndex[l - 1]} — уровень $l: '
                                '${store.sessionsDoneFor(l)}/3 сессий',
                              ),
                            ),
                            for (int s = 0; s < 3; s++)
                              Icon(
                                s < store.starsFor(l)
                                    ? Icons.star
                                    : Icons.star_border,
                                color: Colors.amberAccent,
                                size: 20,
                              ),
                          ],
                        ),
                      ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 16),
            // Ачивки.
            Text('Ачивки',
                style: textTheme.titleMedium
                    ?.copyWith(color: AppTheme.portalTeal)),
            const SizedBox(height: 8),
            GridView.count(
              crossAxisCount: 3,
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              mainAxisSpacing: 10,
              crossAxisSpacing: 10,
              childAspectRatio: 1.0,
              children: [
                for (final (String, IconData) slot in _achievementSlots)
                  Container(
                    decoration: BoxDecoration(
                      color: Colors.white10,
                      borderRadius: BorderRadius.circular(14),
                    ),
                    padding: const EdgeInsets.all(8),
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Icon(slot.$2, color: Colors.white38, size: 28),
                        const SizedBox(height: 6),
                        Text(
                          slot.$1,
                          textAlign: TextAlign.center,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: textTheme.bodySmall
                              ?.copyWith(color: Colors.white38, fontSize: 11),
                        ),
                      ],
                    ),
                  ),
              ],
            ),
            // Учебная статистика и каталог достижений INC-054/056
            // (AUD-INTG-002): данные идут только через провайдеры;
            // ошибка потока деградирует в карточку, а не роняет экран.
            const SizedBox(height: 16),
            const StatisticsSection(),
            const SizedBox(height: 16),
            // Инвентарь.
            Text('Инвентарь',
                style: textTheme.titleMedium
                    ?.copyWith(color: AppTheme.portalTeal)),
            const SizedBox(height: 8),
            if (inventory.isEmpty)
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Text('Сумка пуста — лут ждёт в подземелье.',
                      style: textTheme.bodySmall
                          ?.copyWith(color: Colors.white70)),
                ),
              )
            else
              for (final LootItem item in inventory)
                Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: Card(
                    child: ListTile(
                      leading: Icon(_rarityIcon(item.rarity),
                          color: _rarityColor(item.rarity)),
                      title: Text(item.name),
                      subtitle: Text(
                          '${lootRarityLabel(item.rarity)} предмет'),
                    ),
                  ),
                ),
          ],
        ),
      ),
    );
  }

  static int _starsTotal(ProfileStore store) {
    int total = 0;
    for (int l = 1; l <= 3; l++) {
      total += store.starsFor(l);
    }
    return total;
  }

  static Widget _statCard(
      BuildContext context, IconData icon, String value, String label) {
    final TextTheme textTheme = Theme.of(context).textTheme;
    return Expanded(
      child: Card(
        child: Padding(
          padding: const EdgeInsets.all(10),
          child: Column(
            children: [
              Icon(icon, color: Colors.amberAccent, size: 22),
              Text(value,
                  style: textTheme.titleMedium
                      ?.copyWith(fontWeight: FontWeight.bold)),
              Text(label,
                  style: textTheme.bodySmall
                      ?.copyWith(color: Colors.white54, fontSize: 11)),
            ],
          ),
        ),
      ),
    );
  }

  static IconData _rarityIcon(LootRarity rarity) {
    switch (rarity) {
      case LootRarity.common:
        return Icons.circle_outlined;
      case LootRarity.rare:
        return Icons.diamond_outlined;
      case LootRarity.legendary:
        return Icons.auto_awesome;
    }
  }

  static Color _rarityColor(LootRarity rarity) {
    switch (rarity) {
      case LootRarity.common:
        return Colors.white70;
      case LootRarity.rare:
        return AppTheme.portalTeal;
      case LootRarity.legendary:
        return Colors.amberAccent;
    }
  }
}