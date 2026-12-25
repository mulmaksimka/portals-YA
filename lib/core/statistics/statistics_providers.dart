// Провайдеры чтения (INC-054/056, пакет «№53–56», Файл №49).
//
// Контрактный пример пакета, адаптированный к существующему графу:
// learningActivityRepositoryProvider без подмены бросает StateError
// (тот же паттерн, что profileBoxProvider в игровом ядре). Реализацию
// адаптера истории создаёт следующий интегральный инкремент; новым
// ProviderScope внутри экранов не пользоваться — ProviderScope
// существует только в main.dart.

import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'learning_activity_repository.dart';
import 'learning_statistics.dart';
import 'learning_statistics_service.dart';
import 'statistics_period.dart';
import '../achievements/achievement_progress.dart';
import '../achievements/achievement_service.dart';
import '../achievements/default_achievements.dart';

/// Источник записей учебной активности; подменяется в composition
/// root. Без подмены чтение невозможно.
final Provider<LearningActivityRepository> learningActivityRepositoryProvider =
    Provider<LearningActivityRepository>(
  (ref) => throw StateError(
    'learningActivityRepositoryProvider требует реализации адаптера '
    'истории учебных сессий (INC-054): подмените провайдер в '
    'composition root. Hive-формат не вводится без согласования схемы.',
  ),
);

final Provider<LearningStatisticsService> learningStatisticsServiceProvider =
    Provider<LearningStatisticsService>(
  (ref) => const LearningStatisticsService(),
);

final Provider<AchievementService> achievementServiceProvider =
    Provider<AchievementService>(
  (ref) => const AchievementService(),
);

final learningStatisticsProvider = FutureProvider.family<LearningStatistics,
    StatisticsPeriod>(
  (ref, period) async {
    final repository = ref.watch(learningActivityRepositoryProvider);

    final records = await repository.getAll();

    final service = ref.watch(learningStatisticsServiceProvider);

    return service.calculate(
      records: records,
      period: period,
    );
  },
);

final achievementsProvider = FutureProvider<List<AchievementProgress>>(
  (ref) async {
    final statistics = await ref.watch(
      learningStatisticsProvider(StatisticsPeriod.allTime).future,
    );

    final service = ref.watch(achievementServiceProvider);

    return service.evaluate(
      definitions: defaultAchievements,
      statistics: statistics,
    );
  },
);
