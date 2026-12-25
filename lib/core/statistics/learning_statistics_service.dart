// Сервис агрегации (INC-054, пакет «№53–56»).
//
// Read-only слой: не изменяет прогресс, профиль и награды, Hive
// не читает. Все даты нормализуются до календарного дня.

import 'learning_activity_record.dart';
import 'learning_statistics.dart';
import 'statistics_period.dart';

class LearningStatisticsService {
  const LearningStatisticsService();

  LearningStatistics calculate({
    required Iterable<LearningActivityRecord> records,
    required StatisticsPeriod period,
    DateTime? now,
  }) {
    final DateTime reference = now ?? DateTime.now();

    final DateTime referenceDay =
        DateTime(reference.year, reference.month, reference.day);
    final DateTime? fromDay = period.windowStart(referenceDay);

    // Фильтр по календарному ЛОКАЛЬНОМУ дню (DEC-018): activityDay
    // против окна [fromDay .. referenceDay]; у allTime верхняя граница —
    // текущий день. Сортировка filtered не нужна: longestStreak сортирует
    // дни внутри агрегата, currentStreak работает по Set.
    final List<LearningActivityRecord> filtered = records.where((record) {
      // Верхняя граница едина для всех периодов (DEC-018): будущее
      // время не учитывается.
      if (record.activityDay.isAfter(referenceDay)) {
        return false;
      }

      return fromDay == null || !record.activityDay.isBefore(fromDay);
    }).toList();

    final int sessions = filtered.length;

    final int exercises = filtered.fold(
      0,
      (sum, record) => sum + record.totalExercises,
    );

    final int correct = filtered.fold(
      0,
      (sum, record) => sum + record.correctAnswers,
    );

    final Set<DateTime> activeDays =
        filtered.map((record) => record.activityDay).toSet();

    final int currentStreak = _calculateCurrentStreak(
      activeDays: activeDays,
      reference: referenceDay,
    );

    final int longestStreak = _calculateLongestStreak(activeDays);

    return LearningStatistics(
      period: period,
      sessionsCompleted: sessions,
      totalExercises: exercises,
      correctAnswers: correct,
      wrongAnswers: exercises - correct,
      activeDays: activeDays.length,
      currentStreak: currentStreak,
      longestStreak: longestStreak,
    );
  }

  int _calculateCurrentStreak({
    required Set<DateTime> activeDays,
    required DateTime reference,
  }) {
    int streak = 0;
    DateTime day = reference;

    while (activeDays.contains(day)) {
      streak++;
      day = DateTime(day.year, day.month, day.day - 1);
    }

    return streak;
  }

  int _calculateLongestStreak(Set<DateTime> activeDays) {
    if (activeDays.isEmpty) {
      return 0;
    }

    final List<DateTime> days = activeDays.toList()
      ..sort();

    int longest = 1;
    int current = 1;

    for (int index = 1; index < days.length; index++) {
      final DateTime previous = days[index - 1];
      final DateTime currentDay = days[index];

      if (currentDay ==
          DateTime(previous.year, previous.month, previous.day + 1)) {
        current++;
        if (current > longest) {
          longest = current;
        }
      } else {
        current = 1;
      }
    }

    return longest;
  }
}
