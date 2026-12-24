import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/storage/profile_store.dart';
import '../../core/theme/app_theme.dart';

/// Социальная вкладка: таблица лидеров, друзья, чаты.
///
/// Сетевой части у проекта пока нет: здесь показываются локальные
/// личные рекорды недели, а разделы друзей и чатов — честные
/// заготовки с пометкой, что они появятся в обновлении.
class SocialScreen extends ConsumerWidget {
  const SocialScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final ProfileStore store = ref.watch(profileStoreProvider);
    final TextTheme textTheme = Theme.of(context).textTheme;

    // Личный зачёт: лучшие результаты тренировок по всем уровням.
    final Map<String, String> bests = <String, String>{
      'Снайпер': _bestLabel(store.trainingBestFor('sniper', 1), 1),
      'Подземелье': _bestLabel(store.trainingBestFor('raid', 1), 1),
      'Разведка': _bestLabel(store.trainingBestFor('scout', 1), 1),
      'Мини-игра': _bestLabel(store.trainingBestFor('repeat', 0), 0),
    };

    return Scaffold(
      appBar: AppBar(title: const Text('Социальная'), centerTitle: true),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
          children: [
            Text('Таблица лидеров',
                style: textTheme.titleMedium
                    ?.copyWith(color: AppTheme.portalTeal)),
            const SizedBox(height: 8),
            Card(
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Лидеры твоей группы уровня появятся, когда друзья '
                      'присоединятся к игре — для этого нужна сетевая '
                      'синхронизация, она в планах.',
                      style: textTheme.bodySmall
                          ?.copyWith(color: Colors.white70),
                    ),
                    const SizedBox(height: 12),
                    Text('Твой личный зачёт:',
                        style: textTheme.titleSmall),
                    const SizedBox(height: 6),
                    for (final MapEntry<String, String> e in bests.entries)
                      Padding(
                        padding: const EdgeInsets.only(bottom: 4),
                        child: Row(
                          children: [
                            const Icon(Icons.emoji_events,
                                color: Colors.amberAccent, size: 18),
                            const SizedBox(width: 6),
                            Expanded(
                                child: Text('${e.key} — ${e.value}')),
                          ],
                        ),
                      ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 16),
            Text('Друзья',
                style: textTheme.titleMedium
                    ?.copyWith(color: AppTheme.portalTeal)),
            const SizedBox(height: 8),
            Card(
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Список друзей пуст. Поиск и добавление игроков '
                      'появятся в следующем обновлении.',
                      style: textTheme.bodySmall
                          ?.copyWith(color: Colors.white70),
                    ),
                    const SizedBox(height: 10),
                    OutlinedButton.icon(
                      icon: const Icon(Icons.person_search),
                      label: const Text('Найти друзей'),
                      onPressed: () => ScaffoldMessenger.of(context)
                          .showSnackBar(const SnackBar(
                              content: Text(
                                  'Поиск друзей появится в следующем '
                                  'обновлении'))),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 16),
            Text('Чаты',
                style: textTheme.titleMedium
                    ?.copyWith(color: AppTheme.portalTeal)),
            const SizedBox(height: 8),
            Card(
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Text(
                  'Переписок пока нет. Личные и общие чаты появятся '
                  'вместе с друзьями.',
                  style: textTheme.bodySmall?.copyWith(color: Colors.white70),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  static String _bestLabel(int best, int level) {
    if (best <= 0) return 'пока без рекорда';
    return 'рекорд уровня $level: $best очков';
  }
}