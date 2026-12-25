/// Неизменяемый снимок прогресса игрока для отображения
/// (INC-048, файл №21).
///
/// Решение DEC-017 PROPOSED: снимок — view-модель существующих данных
/// (репозиторий прогресса и профиль), а не второй источник прогресса
/// (запрет J мастер-инструкции) и не отдельное хранилище. Снимок не
/// инициирует начисления наград и не изменяет профиль.
library;

class PlayerProgressSnapshot {
  /// Создаёт снимок с валидацией (см. factory [PlayerProgressSnapshot]).
  const PlayerProgressSnapshot._({
    required this.xp,
    required this.coins,
    required this.streak,
    required this.completedLessons,
    required this.totalLessons,
  });

  /// Создаёт снимок с валидацией: балансы и серия неотрицательны,
  /// количество завершённых уроков не превышает общее количество.
  factory PlayerProgressSnapshot({
    required int xp,
    required int coins,
    required int streak,
    required int completedLessons,
    required int totalLessons,
  }) {
    if (xp < 0) {
      throw ArgumentError.value(xp, 'xp', 'XP не может быть отрицательным.');
    }
    if (coins < 0) {
      throw ArgumentError.value(
          coins, 'coins', 'Монеты не могут быть отрицательными.');
    }
    if (streak < 0) {
      throw ArgumentError.value(
          streak, 'streak', 'Серия не может быть отрицательной.');
    }
    if (completedLessons < 0) {
      throw ArgumentError.value(completedLessons, 'completedLessons',
          'Число завершённых уроков не может быть отрицательным.');
    }
    if (totalLessons < 0) {
      throw ArgumentError.value(totalLessons, 'totalLessons',
          'Общее число уроков не может быть отрицательным.');
    }
    if (completedLessons > totalLessons) {
      throw ArgumentError.value(completedLessons, 'completedLessons',
          'Число завершённых уроков не может превышать общее количество.');
    }

    return PlayerProgressSnapshot._(
      xp: xp,
      coins: coins,
      streak: streak,
      completedLessons: completedLessons,
      totalLessons: totalLessons,
    );
  }

  final int xp;
  final int coins;
  final int streak;
  final int completedLessons;
  final int totalLessons;

  /// Доля завершённых уроков от 0.0 до 1.0; 0.0, если уроков нет.
  double get completionRatio =>
      totalLessons == 0 ? 0.0 : completedLessons / totalLessons;

  /// Процент завершённых уроков от 0 до 100 (целое).
  int get completionPercent =>
      totalLessons == 0 ? 0 : (completedLessons * 100 ~/ totalLessons);

  /// Сколько уроков осталось пройти.
  int get remainingLessons => totalLessons - completedLessons;

  /// Игрок уже начал прохождение.
  bool get hasStarted => completedLessons > 0;

  /// Каталог уроков полностью пройден.
  bool get isCompleted =>
      totalLessons > 0 && completedLessons >= totalLessons;

  /// Активная серия не пустая.
  bool get hasActiveStreak => streak > 0;

  PlayerProgressSnapshot copyWith({
    int? xp,
    int? coins,
    int? streak,
    int? completedLessons,
    int? totalLessons,
  }) {
    return PlayerProgressSnapshot(
      xp: xp ?? this.xp,
      coins: coins ?? this.coins,
      streak: streak ?? this.streak,
      completedLessons: completedLessons ?? this.completedLessons,
      totalLessons: totalLessons ?? this.totalLessons,
    );
  }

  @override
  bool operator ==(Object other) =>
      other is PlayerProgressSnapshot &&
      other.xp == xp &&
      other.coins == coins &&
      other.streak == streak &&
      other.completedLessons == completedLessons &&
      other.totalLessons == totalLessons;

  @override
  int get hashCode => Object.hash(
      xp, coins, streak, completedLessons, totalLessons);

  @override
  String toString() => 'PlayerProgressSnapshot('
      'xp: $xp, coins: $coins, streak: $streak, '
      'completedLessons: $completedLessons, totalLessons: $totalLessons)';
}
