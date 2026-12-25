/// Изменение прогресса между двумя снимками для отображения
/// (INC-048, файл №23).
///
/// Значения используются только для отображения: наличие изменений не
/// является доказательством начисленной награды (реестр событий
/// наград — единственный источник правды, DEC-017).
library;

import 'player_progress_snapshot.dart';

class PlayerProgressDelta {
  const PlayerProgressDelta({
    required this.before,
    required this.after,
  });

  final PlayerProgressSnapshot before;
  final PlayerProgressSnapshot after;

  int get xpDelta => after.xp - before.xp;

  int get coinDelta => after.coins - before.coins;

  int get streakDelta => after.streak - before.streak;

  int get completedLessonsDelta =>
      after.completedLessons - before.completedLessons;

  int get totalLessonsDelta => after.totalLessons - before.totalLessons;

  int get completionPercentDelta =>
      after.completionPercent - before.completionPercent;

  bool get hasXpGain => xpDelta > 0;

  bool get hasCoinGain => coinDelta > 0;

  bool get hasCoinSpend => coinDelta < 0;

  bool get hasStreakIncrease => streakDelta > 0;

  bool get hasStreakReset => before.streak > 0 && after.streak == 0;

  bool get hasLessonCompletion => completedLessonsDelta > 0;

  bool get catalogSizeChanged => totalLessonsDelta != 0;

  bool get hasChanges {
    return xpDelta != 0 ||
        coinDelta != 0 ||
        streakDelta != 0 ||
        completedLessonsDelta != 0 ||
        totalLessonsDelta != 0;
  }

  /// Каталог уроков полностью пройден после изменения.
  bool get reachedCompletion =>
      !before.isCompleted && after.isCompleted;
}
