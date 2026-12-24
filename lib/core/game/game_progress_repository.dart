// Репозиторий согласованного игрового прогресса (файл №25 патча
// второго асистента).
//
// Все изменения проходят через одну очередь операций, чтобы два почти
// одновременных обновления не затёрли друг друга. При первом чтении
// репозиторий собирает снимок из старых ключей профиля и НЕ удаляет
// их. Используйте один экземпляр на приложение (например, через
// Riverpod provider) — несколько репозиториев на один Hive-бокс
// создадут несколько очередей.
//
// Адаптация под проект: опыт — xp (не experience), дни — int
// epoch-day через CalendarPolicy.reviewDay (GameDays из патча), ключи
// — через ProfileKeys. В проекте никогда не было отдельного счётчика
// завершённых уроков: он всегда вычислялся из списка ID (шаг 34),
// поэтому поле legacyCompletedLessonCount из примечания патча не
// требуется — список ID и есть источник истины.

import 'dart:async';

import '../storage/profile_keys.dart';
import '../storage/profile_store.dart';
import '../time/calendar_policy.dart';
import 'daily_goal_service.dart';
import 'game_failure.dart';
import 'game_failure_mapper.dart';
import 'game_progress_snapshot.dart';

/// Хранилище согласованного игрового прогресса.
class GameProgressRepository {
  GameProgressRepository(
    this._profileStore, {
    DateTime Function()? clock,
    int dailyGoalTarget = 3,
    int maxRewardEventIds = 2000,
  })  : _clock = clock ?? DateTime.now,
        _dailyGoalTarget = dailyGoalTarget,
        _maxRewardEventIds = maxRewardEventIds {
    if (dailyGoalTarget <= 0) {
      throw ArgumentError.value(
        dailyGoalTarget,
        'dailyGoalTarget',
      );
    }

    if (maxRewardEventIds <= 0) {
      throw ArgumentError.value(
        maxRewardEventIds,
        'maxRewardEventIds',
      );
    }
  }

  static const String storageKey = ProfileKeys.gameProgressSnapshot;

  final ProfileStore _profileStore;
  final DateTime Function() _clock;
  final int _dailyGoalTarget;
  final int _maxRewardEventIds;

  Future<void> _queue = Future<void>.value();

  /// Загружает снимок. При отсутствии нового ключа выполняет миграцию
  /// данных из старых ключей профиля.
  Future<GameProgressSnapshot> load() {
    return _serialize<GameProgressSnapshot>(_loadUnsafe);
  }

  /// Завершает урок, регистрирует его в ежедневной цели и выдаёт
  /// награду в одной операции над снимком.
  ///
  /// Повторный вызов с тем же lessonId безопасен: второй раз награда
  /// и прогресс ежедневной цели не начисляются.
  Future<GameProgressSnapshot> completeLesson({
    required String lessonId,
    required int xpReward,
    required int coinsReward,
    DateTime? at,
  }) {
    return _serialize<GameProgressSnapshot>(() async {
      final String id = lessonId.trim();

      if (id.isEmpty) {
        throw ArgumentError.value(lessonId, 'lessonId');
      }

      _validateReward(xpReward, 'xpReward');
      _validateReward(coinsReward, 'coinsReward');

      final DateTime now = (at ?? _clock()).toUtc();
      final GameProgressSnapshot current = await _loadUnsafe();

      if (current.completedLessonIds.contains(id)) {
        return current;
      }

      final Set<String> completedLessons = <String>{
        ...current.completedLessonIds,
        id,
      };

      final DailyGoalState dailyGoal =
          _goalForDate(current.dailyGoal, now);

      final DailyGoalState updatedGoal = DailyGoalState(
        dayKey: dailyGoal.dayKey,
        target: dailyGoal.target,
        lessonIds: <String>{...dailyGoal.lessonIds, id},
      );

      final Set<String> rewardEvents = <String>{
        ...current.processedRewardEvents,
        _lessonRewardEventId(id),
      };

      _trimEvents(rewardEvents);

      final GameProgressSnapshot updated = current.copyWith(
        xp: _saturatingAdd(current.xp, xpReward),
        coins: _saturatingAdd(current.coins, coinsReward),
        completedLessonIds: completedLessons,
        processedRewardEvents: rewardEvents,
        dailyGoal: updatedGoal,
        updatedAt: now,
      );

      await _writeSnapshot(updated);

      return updated;
    });
  }

  /// Регистрирует отдельное событие награды.
  ///
  /// Полезно для ежедневной цели и других наград, которые не являются
  /// прямой наградой за первое прохождение урока.
  ///
  /// Возвращает снимок без изменений, если eventId уже обработан.
  Future<GameProgressSnapshot> grantReward({
    required String eventId,
    required int xp,
    required int coins,
    DateTime? at,
  }) {
    return _serialize<GameProgressSnapshot>(() async {
      final String id = eventId.trim();

      if (id.isEmpty) {
        throw ArgumentError.value(eventId, 'eventId');
      }

      _validateReward(xp, 'xp');
      _validateReward(coins, 'coins');

      final GameProgressSnapshot current = await _loadUnsafe();

      if (current.processedRewardEvents.contains(id)) {
        return current;
      }

      final Set<String> events = <String>{
        ...current.processedRewardEvents,
        id,
      };

      _trimEvents(events);

      final GameProgressSnapshot updated = current.copyWith(
        xp: _saturatingAdd(current.xp, xp),
        coins: _saturatingAdd(current.coins, coins),
        processedRewardEvents: events,
        updatedAt: (at ?? _clock()).toUtc(),
      );

      await _writeSnapshot(updated);

      return updated;
    });
  }

  /// Регистрирует урок в ежедневной цели без выдачи награды.
  ///
  /// Повтор одного урока в рамках дня не меняет состояние.
  Future<GameProgressSnapshot> recordDailyGoalLesson({
    required String lessonId,
    DateTime? at,
  }) {
    return _serialize<GameProgressSnapshot>(() async {
      final String id = lessonId.trim();

      if (id.isEmpty) {
        throw ArgumentError.value(lessonId, 'lessonId');
      }

      final DateTime now = (at ?? _clock()).toUtc();
      final GameProgressSnapshot current = await _loadUnsafe();

      // _goalForDate уже приводит цель к дню now (или бросает ошибку
      // при откате даты), поэтому проверка дня из патча не нужна.
      final DailyGoalState goal =
          _goalForDate(current.dailyGoal, now);

      if (goal.lessonIds.contains(id)) {
        return current;
      }

      final DailyGoalState updatedGoal = DailyGoalState(
        dayKey: goal.dayKey,
        target: goal.target,
        lessonIds: <String>{...goal.lessonIds, id},
      );

      final GameProgressSnapshot updated = current.copyWith(
        dailyGoal: updatedGoal,
        updatedAt: now,
      );

      await _writeSnapshot(updated);

      return updated;
    });
  }

  Object? _readRawSnapshot() {
    try {
      return _profileStore.rawValue(storageKey);
    } on Exception catch (error, stackTrace) {
      throw GameFailureMapper.map(
        error,
        stackTrace,
        operation: GameOperation.readProgress,
      );
    }
  }

  GameProgressSnapshot _decodeSnapshot(Object raw) {
    try {
      final GameProgressSnapshot? snapshot =
          GameProgressSnapshot.fromMap(raw);

      if (snapshot == null) {
        throw const FormatException(
          'Invalid game progress snapshot.',
        );
      }

      return snapshot;
    } on FormatException catch (error, stackTrace) {
      throw GameFailureMapper.map(
        error,
        stackTrace,
        operation: GameOperation.decodeProgress,
      );
    }
  }

  Future<GameProgressSnapshot> _loadUnsafe() async {
    final Object? raw = _readRawSnapshot();

    if (raw != null) {
      // Не перезаписываем повреждённый новый снимок пустыми значениями:
      // декодирование бросает типизированную ошибку до миграции.
      return _decodeSnapshot(raw);
    }

    final GameProgressSnapshot migrated = _readLegacySnapshot();

    await _writeSnapshot(migrated);

    return migrated;
  }

  GameProgressSnapshot _readLegacySnapshot() {
    final int xp = _readNonNegativeInt(
      _profileStore.xp,
      fallback: 0,
    );

    final int coins = _readNonNegativeInt(
      _profileStore.coins,
      fallback: 0,
    );

    final Set<String> completedIds = _readStringSet(
      _profileStore.rawValue(ProfileKeys.completedLessonIds),
    );

    final Set<String> rewardEvents = _readStringSet(
      _profileStore.rawValue(ProfileKeys.processedRewardEvents),
    );

    final Object? rawGoal =
        _profileStore.rawValue(DailyGoalService.storageKey);

    final DailyGoalState dailyGoal = _readLegacyGoal(rawGoal);

    // В проекте никогда не было отдельного счётчика завершённых
    // уроков: счётчик всегда вычислялся из списка ID (шаг 34),
    // поэтому отдельное поле из примечания патча не требуется.

    return GameProgressSnapshot(
      xp: xp,
      coins: coins,
      completedLessonIds: completedIds,
      processedRewardEvents: rewardEvents,
      dailyGoal: dailyGoal,
      updatedAt: _clock().toUtc(),
    );
  }

  DailyGoalState _readLegacyGoal(Object? raw) {
    if (raw is Map) {
      final Object? day = raw['dayKey'];
      final Object? target = raw['target'];
      final Object? ids = raw['lessonIds'];

      if (day is int && target is int && ids is Iterable) {
        final Set<String>? lessonIds = _tryReadStringSet(ids);

        if (target > 0 && lessonIds != null) {
          return DailyGoalState(
            dayKey: day,
            target: target,
            lessonIds: lessonIds,
          );
        }
      }
    }

    return DailyGoalState(
      dayKey: CalendarPolicy.reviewDay(_clock()),
      target: _dailyGoalTarget,
      lessonIds: <String>{},
    );
  }

  DailyGoalState _goalForDate(
    DailyGoalState previous,
    DateTime now,
  ) {
    final int today = CalendarPolicy.reviewDay(now);

    if (previous.dayKey == today) {
      return previous;
    }

    if (today < previous.dayKey) {
      throw const GameFailure(
        type: GameFailureType.clockRollback,
        message: 'Проверьте дату и время на устройстве.',
      );
    }

    return DailyGoalState(
      dayKey: today,
      target: previous.target,
      lessonIds: <String>{},
    );
  }

  Future<void> _writeSnapshot(
    GameProgressSnapshot snapshot,
  ) async {
    // Сериализация выполняется отдельно, чтобы ошибки модели
    // не выдавались за ошибки физической записи.
    final Map<String, Object?> data = snapshot.toMap();

    try {
      await _profileStore.setRawValue(
        storageKey,
        data,
      );
    } on Exception catch (error, stackTrace) {
      throw GameFailureMapper.map(
        error,
        stackTrace,
        operation: GameOperation.writeProgress,
      );
    }
  }

  Future<T> _serialize<T>(
    Future<T> Function() operation,
  ) {
    final Completer<T> completer = Completer<T>();

    _queue = _queue.then((_) async {
      try {
        completer.complete(await operation());
      } catch (error, stackTrace) {
        completer.completeError(error, stackTrace);
      }
    });

    return completer.future;
  }

  void _trimEvents(Set<String> events) {
    if (events.length <= _maxRewardEventIds) return;

    final List<String> values = events.toList(growable: false);
    final int removeCount = values.length - _maxRewardEventIds;

    for (int index = 0; index < removeCount; index++) {
      events.remove(values[index]);
    }
  }

  static Set<String> _readStringSet(Object? raw) {
    if (raw is! Iterable) return <String>{};

    return raw
        .whereType<String>()
        .map((String value) => value.trim())
        .where((String value) => value.isNotEmpty)
        .toSet();
  }

  static Set<String>? _tryReadStringSet(Iterable raw) {
    final List<Object?> values = raw.toList(growable: false);

    if (values.any((Object? value) {
      return value is! String || value.trim().isEmpty;
    })) {
      return null;
    }

    return values.cast<String>().map((id) => id.trim()).toSet();
  }

  static int _readNonNegativeInt(
    Object? value, {
    required int fallback,
  }) {
    if (value is! num || !value.isFinite) return fallback;

    final int result = value.toInt();

    return result < 0 ? fallback : result;
  }

  static void _validateReward(int value, String name) {
    if (value < 0) {
      throw ArgumentError.value(
        value,
        name,
        'Награда не может быть отрицательной.',
      );
    }
  }

  static int _saturatingAdd(int current, int delta) {
    final int result = current + delta;

    return result < current ? 0x7fffffff : result;
  }

  static String _lessonRewardEventId(String lessonId) {
    return 'lesson:$lessonId:first-completion';
  }
}
