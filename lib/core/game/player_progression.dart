import '../storage/profile_store.dart';

/// Текущий уровень и прогресс до следующего.
class PlayerProgress {
  const PlayerProgress({
    required this.level,
    required this.totalExperience,
    required this.experienceInLevel,
    required this.experienceForNextLevel,
    required this.progress,
    required this.isMaxLevel,
  });

  final int level;
  final int totalExperience;

  /// Опыт, накопленный внутри текущего уровня.
  final int experienceInLevel;

  /// Сколько опыта требуется для следующего уровня.
  /// Для максимального уровня равно нулю.
  final int experienceForNextLevel;

  /// Значение от 0.0 до 1.0.
  final double progress;

  final bool isMaxLevel;
}

/// Правила уровней игрока.
///
/// Таблица порогов — полное количество опыта, необходимое
/// для достижения соответствующего уровня.
class PlayerProgression {
  PlayerProgression(this._profileStore);

  final ProfileStore _profileStore;

  /// Минимальный порог для каждого уровня.
  ///
  /// Таблицу можно менять до релиза. После выхода приложения
  /// изменение правил должно учитывать уже накопленный опыт.
  static const List<int> _thresholds = <int>[
    0,    // уровень 1
    100,  // уровень 2
    250,  // уровень 3
    450,  // уровень 4
    700,  // уровень 5
    1000, // уровень 6
    1400, // уровень 7
    1900, // уровень 8
    2500, // уровень 9
    3200, // уровень 10
  ];

  /// Максимум вычисляется из таблицы порогов (исправление
  /// №18: вычисляемый максимум уровня).
  static int get maxLevel => _thresholds.length;

  /// Возвращает уровень и долю прогресса внутри уровня.
  PlayerProgress get current {
    final int totalXp = _profileStore.xp;
    final int level = levelForExperience(totalXp);

    if (level >= maxLevel) {
      return PlayerProgress(
        level: maxLevel,
        totalExperience: totalXp,
        experienceInLevel: totalXp - _thresholds[maxLevel - 1],
        experienceForNextLevel: 0,
        progress: 1.0,
        isMaxLevel: true,
      );
    }

    final int currentThreshold = _thresholds[level - 1];
    final int nextThreshold = _thresholds[level];
    final int earnedInLevel = totalXp - currentThreshold;
    final int neededForLevel = nextThreshold - currentThreshold;

    final double progress = neededForLevel <= 0
        ? 1.0
        : (earnedInLevel / neededForLevel)
            .clamp(0.0, 1.0)
            .toDouble();

    return PlayerProgress(
      level: level,
      totalExperience: totalXp,
      experienceInLevel: earnedInLevel,
      experienceForNextLevel: neededForLevel,
      progress: progress,
      isMaxLevel: false,
    );
  }

  /// Находит уровень по суммарному опыту.
  ///
  /// Отрицательный опыт трактуется как ноль.
  int levelForExperience(int experience) {
    final int safeExperience = experience < 0 ? 0 : experience;

    for (int index = _thresholds.length - 1; index >= 0; index--) {
      if (safeExperience >= _thresholds[index]) {
        return index + 1;
      }
    }

    return 1;
  }

  /// Сколько всего опыта нужно для достижения уровня.
  ///
  /// Бросает RangeError для уровня вне диапазона 1-maxLevel.
  int experienceRequiredForLevel(int level) {
    if (level < 1 || level > maxLevel) {
      throw RangeError.range(level, 1, maxLevel, 'level');
    }

    return _thresholds[level - 1];
  }

  /// true, если добавление опыта повысит уровень.
  bool willLevelUp(int additionalExperience) {
    if (additionalExperience < 0) {
      throw ArgumentError.value(
        additionalExperience,
        'additionalExperience',
        'Опыт не может быть отрицательным.',
      );
    }

    final int before = levelForExperience(_profileStore.xp);
    final int after =
        levelForExperience(_profileStore.xp + additionalExperience);

    return after > before;
  }
}
