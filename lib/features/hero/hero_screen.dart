import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/storage/profile_store.dart';
import '../../core/theme/app_theme.dart';
import '../../data/loot_items.dart';
import 'hero_progress.dart';

/// Профиль героя: уровень и звание, прогресс до следующего уровня,
/// накопленный опыт, монеты и Сумка — предметы из рейдов.
///
/// Открывается с карты миров кнопкой рюкзака в шапке.
class HeroScreen extends ConsumerWidget {
  const HeroScreen({super.key});

  Color _rarityColor(LootRarity rarity) {
    switch (rarity) {
      case LootRarity.common:
        return Colors.white70;
      case LootRarity.rare:
        return Colors.lightBlueAccent;
      case LootRarity.legendary:
        return Colors.amberAccent;
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final ProfileStore store = ref.watch(profileStoreProvider);
    final TextTheme textTheme = Theme.of(context).textTheme;

    final int level = heroLevelFor(store.xp);
    final int progress = heroLevelXpProgress(store.xp);

    final Map<String, LootItem> byId = <String, LootItem>{
      for (final LootItem item in lootItems) item.id: item,
    };
    final List<LootItem> items = <LootItem>[
      for (final String id in store.inventory)
        if (byId[id] != null) byId[id]!,
    ];

    return Scaffold(
      appBar: AppBar(
        title: const Text('Герой'),
        centerTitle: true,
      ),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
          children: [
            // Герой: уровень и звание.
            Card(
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Row(
                  children: [
                    Container(
                      width: 54,
                      height: 54,
                      decoration: BoxDecoration(
                        gradient: const LinearGradient(
                          colors: [AppTheme.portalPurple, AppTheme.portalTeal],
                        ),
                        shape: BoxShape.circle,
                        border: Border.all(color: Colors.white54, width: 2),
                      ),
                      child: const Icon(Icons.person,
                          color: Colors.white, size: 30),
                    ),
                    const SizedBox(width: 14),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Уровень $level',
                            style: textTheme.titleLarge
                                ?.copyWith(fontWeight: FontWeight.bold),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            heroRankFor(level),
                            style: textTheme.bodySmall?.copyWith(
                                color: AppTheme.portalTeal),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 12),
            // Прогресс прокачки.
            Card(
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Text('Прокачка', style: textTheme.titleSmall),
                        const Spacer(),
                        Text('$progress / $xpPerLevel опыта'),
                      ],
                    ),
                    const SizedBox(height: 8),
                    LinearProgressIndicator(
                      value: progress / xpPerLevel,
                      minHeight: 8,
                      borderRadius: BorderRadius.circular(4),
                    ),
                    const SizedBox(height: 10),
                    Row(
                      children: [
                        const Icon(Icons.monetization_on,
                            color: Colors.amberAccent, size: 20),
                        const SizedBox(width: 6),
                        Text('${store.coins} монет'),
                        const SizedBox(width: 16),
                        const Icon(Icons.bolt,
                            color: AppTheme.portalTeal, size: 20),
                        const SizedBox(width: 6),
                        Text('${store.xp} опыта всего'),
                      ],
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 12),
            // Сумка: лут из рейдов.
            Text('Сумка', style: textTheme.titleSmall),
            const SizedBox(height: 6),
            if (items.isEmpty)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 8),
                child: Text(
                  'Сумка пуста. Сходи в «Рейд за лутом» — в сундуках ждёт добыча!',
                  style: textTheme.bodySmall
                      ?.copyWith(color: Colors.white70),
                ),
              )
            else
              for (final LootItem item in items)
                Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: Card(
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 14, vertical: 12),
                      child: Row(
                        children: [
                          Icon(Icons.inventory_2,
                              color: _rarityColor(item.rarity), size: 22),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Text(
                              '${item.name} · ${lootRarityLabel(item.rarity)}',
                              style: const TextStyle(
                                  fontWeight: FontWeight.w600),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
          ],
        ),
      ),
    );
  }
}
