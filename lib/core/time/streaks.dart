import 'game_days.dart';

/// Стрик — серия дней, в каждый из которых игрок завершил хотя бы одну
/// тренировку. Дни считаются по UTC ([dayIndexUtc]), как и всё в игре:
/// у всех игроков граница суток одинаковая (ТЗ, раздел 9).
class StreakState {
  const StreakState({
    required this.current,
    required this.best,
    required this.lastDay,
  });

  /// Текущая серия — сколько дней подряд с тренировками.
  final int current;

  /// Личный рекорд — самая длинная серия за всё время.
  final int best;

  /// День (эпоха) последней отмеченной тренировки; 0 — ещё не было.
  final int lastDay;

  static const StreakState empty =
      StreakState(current: 0, best: 0, lastDay: 0);
}

/// Возвращает новое состояние стрика после отметки тренировки в день
/// [today]. Повторная отметка в тот же день ничего не меняет: одна
/// тренировка в день уже держит серию. Пропуск дня обнуляет серию,
/// но не рекорд.
StreakState streakAfter(StreakState prev, int today) {
  if (prev.lastDay == today) return prev;
  final int next = prev.lastDay == today - 1 ? prev.current + 1 : 1;
  return StreakState(
    current: next,
    best: next > prev.best ? next : prev.best,
    lastDay: today,
  );
}
