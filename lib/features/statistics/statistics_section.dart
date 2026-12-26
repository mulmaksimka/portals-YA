// Секция статистики для экрана профиля (AUD-INTG-002).
//
// Подключает провайдеры статистики INC-054 и каталог достижений
// INC-056 к UI. Секция читает только провайдеры Riverpod; Hive напрямую
// не трогает — в духе правила пакета: слой статистики для UI read-only.
//
// Ошибка потока статистики деградирует в поясняющую карточку, а не
// роняет экран профиля: статистика — вспомогательная функция и не должна
// блокировать отрисовку профиля.

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/achievements/achievement_progress.dart';
import '../../core/statistics/learning_statistics.dart';
import '../../core/statistics/statistics_period.dart';
import '../../core/statistics/statistics_providers.dart';
import '../../core/theme/app_theme.dart';

/// Агрегированная статистика за выбранный период плюс каталог
/// достижений, оценённый по статистике за всё время.
class StatisticsSection extends ConsumerStatefulWidget {
  const StatisticsSection({super.key});

  @override
  ConsumerState<StatisticsSection> createState() => _StatisticsSectionState();
}

class _StatisticsSectionState extends ConsumerState<StatisticsSection> {
  StatisticsPeriod _period = StatisticsPeriod.last7Days;

  static const Map<StatisticsPeriod, String> _periodLabels =
      <StatisticsPeriod, String>{
    StatisticsPeriod.today: 'Сегодня',
    StatisticsPeriod.last7Days: '7 дней',
    StatisticsPeriod.last30Days: '30 дней',
    StatisticsPeriod.allTime: 'Всё время',
  };

  @override
  Widget build(BuildContext context) {
    final TextTheme textTheme = Theme.of(context).textTheme;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        Text(
          'Учебная статистика',
          style: textTheme.titleMedium?.copyWith(color: AppTheme.portalTeal),
        ),
        const SizedBox(height: 8),
        // Переключатель периода: тап меняет окно; выбор хранится локально
        // в этой секции.
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: Row(
            children: <Widget>[
              for (final StatisticsPeriod period in _periodLabels.keys)
                Padding(
                  padding: const EdgeInsets.only(right: 8),
                  child: ChoiceChip(
                    label: Text(_periodLabels[period]!),
                    selected: _period == period,
                    onSelected: (bool selected) {
                      if (selected) {
                        setState(() => _period = period);
                      }
                    },
                  ),
                ),
            ],
          ),
        ),
        const SizedBox(height: 8),
        _statisticsCard(context, textTheme),
        const SizedBox(height: 16),
        Text(
          'Достижения',
          style: textTheme.titleMedium?.copyWith(color: AppTheme.portalTeal),
        ),
        const SizedBox(height: 8),
        _achievementsList(context, textTheme),
      ],
    );
  }

  Widget _statisticsCard(BuildContext context, TextTheme textTheme) {
    final AsyncValue<LearningStatistics> statistics =
        ref.watch(learningStatisticsProvider(_period));

    return statistics.when(
      loading: () => const Card(
        child: Padding(
          padding: EdgeInsets.all(16),
          child: Center(child: CircularProgressIndicator()),
        ),
      ),
      error: (Object error, StackTrace stackTrace) => const Card(
        child: Padding(
          padding: EdgeInsets.all(16),
          child: Text('Статистика временно недоступна.'),
        ),
      ),
      data: (LearningStatistics stats) => Card(
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: stats.sessionsCompleted == 0
              ? const Text(
                  'Пока нет занятий — завершите первую сессию, и здесь '
                  'появится статистика.',
                )
              : Column(
                  children: <Widget>[
                    _row(textTheme, 'Сессий завершено',
                        '${stats.sessionsCompleted}'),
                    _row(textTheme, 'Упражнений', '${stats.totalExercises}'),
                    _row(textTheme, 'Верных ответов',
                        '${stats.correctAnswers}'),
                    _row(textTheme, 'Точность',
                        '${stats.accuracyPercent}%'),
                    _row(textTheme, 'Активных дней',
                        '${stats.activeDays}'),
                    _row(textTheme, 'Серия (сейчас/рекорд)',
                        '${stats.currentStreak}/${stats.longestStreak}'),
                  ],
                ),
        ),
      ),
    );
  }

  Widget _achievementsList(BuildContext context, TextTheme textTheme) {
    final AsyncValue<List<AchievementProgress>> achievements =
        ref.watch(achievementsProvider);

    return achievements.when(
      loading: () => const Center(
        child: Padding(
          padding: EdgeInsets.all(8),
          child: SizedBox(
            width: 24,
            height: 24,
            child: CircularProgressIndicator(),
          ),
        ),
      ),
      error: (Object error, StackTrace stackTrace) => const Card(
        child: Padding(
          padding: EdgeInsets.all(16),
          child: Text('Достижения временно недоступны.'),
        ),
      ),
      data: (List<AchievementProgress> progress) => Column(
        children: <Widget>[
          for (final AchievementProgress item in progress)
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: Card(
                child: ListTile(
                  leading: Icon(
                    item.isCompleted
                        ? Icons.check_circle
                        : Icons.emoji_events_outlined,
                    color: item.isCompleted
                        ? Colors.amberAccent
                        : Colors.white38,
                  ),
                  title: Text(item.definition.title),
                  subtitle: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: <Widget>[
                      Text(item.definition.description),
                      const SizedBox(height: 6),
                      LinearProgressIndicator(
                        value: item.ratio,
                        backgroundColor: Colors.white10,
                        color: AppTheme.portalTeal,
                      ),
                      const SizedBox(height: 4),
                      Text(
                        '${item.currentValue} из ${item.definition.threshold}',
                        style: textTheme.bodySmall
                            ?.copyWith(color: Colors.white70),
                      ),
                    ],
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }

  Widget _row(TextTheme textTheme, String label, String value) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 6),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: <Widget>[
          Text(label, style: textTheme.bodyMedium),
          Text(
            value,
            style: textTheme.bodyMedium
                ?.copyWith(fontWeight: FontWeight.bold),
          ),
        ],
      ),
    );
  }
}
