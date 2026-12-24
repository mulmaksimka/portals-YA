// Согласованный снимок игрового прогресса (файл №24 патча второго
// асистента).
//
// Адаптация под проект: опыт называется xp (не experience), день
// ежедневной цели — int epoch-day через CalendarPolicy (не строка).
//
// Снимок пока не заменяет старые ключи Hive автоматически: это новая
// внутренняя модель для репозитория игрового прогресса (файл №25).
// Репозиторий обязан искать сначала новый ключ, при отсутствии —
// собрать снимок из старых ключей, сохранить его и не удалять старые
// ключи до успешного чтения нового снимка; при повреждённом снимке —
// безопасное восстановление вместо молчаливого обнуления баланса.

import '../time/calendar_policy.dart';
import 'daily_goal_service.dart';

/// Атомарно сохраняемый снимок игрового прогресса.
class GameProgressSnapshot {
  // Исправление CI-сборки V20: поля completedLessonIds,
  // processedRewardEvents и updatedAt нельзя инициализировать и через
  // this. в параметрах, и в инициализаторе одновременно — параметры
  // этих трёх полей объявлены обычными (не this.).
  GameProgressSnapshot({
    required this.xp,
    required this.coins,
    required Set<String> completedLessonIds,
    required Set<String> processedRewardEvents,
    required this.dailyGoal,
    required DateTime updatedAt,
  })  : completedLessonIds = Set<String>.unmodifiable(
          completedLessonIds,
        ),
        processedRewardEvents = Set<String>.unmodifiable(
          processedRewardEvents,
        ),
        updatedAt = updatedAt.toUtc() {
    _validate();
  }

  factory GameProgressSnapshot.empty({
    DateTime? now,
    int dailyGoalTarget = 3,
  }) {
    final DateTime at = now ?? DateTime.now();

    return GameProgressSnapshot(
      xp: 0,
      coins: 0,
      completedLessonIds: <String>{},
      processedRewardEvents: <String>{},
      dailyGoal: DailyGoalState(
        dayKey: CalendarPolicy.reviewDay(at),
        target: dailyGoalTarget,
        lessonIds: <String>{},
      ),
      updatedAt: at,
    );
  }

  final int xp;
  final int coins;
  final Set<String> completedLessonIds;
  final Set<String> processedRewardEvents;
  final DailyGoalState dailyGoal;
  final DateTime updatedAt;

  int get completedLessons => completedLessonIds.length;

  Map<String, Object?> toMap() {
    return <String, Object?>{
      'xp': xp,
      'coins': coins,
      'completedLessonIds': completedLessonIds.toList(
        growable: false,
      ),
      'processedRewardEvents': processedRewardEvents.toList(
        growable: false,
      ),
      'dailyGoal': dailyGoal.toMap(),
      'updatedAt': updatedAt.toIso8601String(),
    };
  }

  static GameProgressSnapshot? fromMap(Object? raw) {
    if (raw is! Map) return null;

    final Object? rawXp = raw['xp'];
    final Object? rawCoins = raw['coins'];
    final Object? rawCompletedLessons = raw['completedLessonIds'];
    final Object? rawRewardEvents = raw['processedRewardEvents'];
    final Object? rawDailyGoal = raw['dailyGoal'];
    final Object? rawUpdatedAt = raw['updatedAt'];

    if (rawXp is! num ||
        rawCoins is! num ||
        rawCompletedLessons is! Iterable ||
        rawRewardEvents is! Iterable ||
        rawDailyGoal is! Map ||
        rawUpdatedAt is! String) {
      return null;
    }

    final DateTime? updatedAt = DateTime.tryParse(rawUpdatedAt);

    final DailyGoalState? dailyGoal =
        _dailyGoalFromMap(rawDailyGoal);

    if (updatedAt == null || dailyGoal == null) {
      return null;
    }

    final Set<String>? completedLessonIds =
        _readStringSet(rawCompletedLessons);

    final Set<String>? processedRewardEvents =
        _readStringSet(rawRewardEvents);

    if (completedLessonIds == null ||
        processedRewardEvents == null) {
      return null;
    }

    try {
      return GameProgressSnapshot(
        xp: rawXp.toInt(),
        coins: rawCoins.toInt(),
        completedLessonIds: completedLessonIds,
        processedRewardEvents: processedRewardEvents,
        dailyGoal: dailyGoal,
        updatedAt: updatedAt,
      );
    } on ArgumentError {
      return null;
    }
  }

  GameProgressSnapshot copyWith({
    int? xp,
    int? coins,
    Set<String>? completedLessonIds,
    Set<String>? processedRewardEvents,
    DailyGoalState? dailyGoal,
    DateTime? updatedAt,
  }) {
    return GameProgressSnapshot(
      xp: xp ?? this.xp,
      coins: coins ?? this.coins,
      completedLessonIds:
          completedLessonIds ?? this.completedLessonIds,
      processedRewardEvents:
          processedRewardEvents ?? this.processedRewardEvents,
      dailyGoal: dailyGoal ?? this.dailyGoal,
      updatedAt: updatedAt ?? this.updatedAt,
    );
  }

  void _validate() {
    if (xp < 0) {
      throw ArgumentError.value(xp, 'xp');
    }

    if (coins < 0) {
      throw ArgumentError.value(coins, 'coins');
    }

    if (completedLessonIds.any(_isInvalidId)) {
      throw ArgumentError(
        'completedLessonIds содержит некорректный ID.',
      );
    }

    if (processedRewardEvents.any(_isInvalidId)) {
      throw ArgumentError(
        'processedRewardEvents содержит некорректный ID.',
      );
    }
  }

  static bool _isInvalidId(String value) {
    return value.trim().isEmpty;
  }

  static Set<String>? _readStringSet(Iterable raw) {
    final List<Object?> values = raw.toList(growable: false);

    if (values.any((Object? value) {
      return value is! String || value.trim().isEmpty;
    })) {
      return null;
    }

    return values.cast<String>().toSet();
  }

  static DailyGoalState? _dailyGoalFromMap(Map raw) {
    final Object? rawDayKey = raw['dayKey'];
    final Object? rawTarget = raw['target'];
    final Object? rawLessonIds = raw['lessonIds'];

    if (rawDayKey is! int ||
        rawTarget is! int ||
        rawLessonIds is! Iterable) {
      return null;
    }

    final Set<String>? lessonIds = _readStringSet(rawLessonIds);

    if (lessonIds == null) return null;

    try {
      return DailyGoalState(
        dayKey: rawDayKey,
        target: rawTarget,
        lessonIds: lessonIds,
      );
    } on ArgumentError {
      return null;
    }
  }
}
