// D-03 / DEC-019 (принято владельцем 26.12.2026): этот файл — ИГРОВОЕ ЯДРО
// ежедневной цели (запись dailyGoal в профиль; начисление наград — только через
// RewardService, один раз на epoch-day). Вторая система (lib/core/goals/,
// LearningDailyGoalService) — учебный контур целей: вычисление прогресса без
// записи и наград. Объединение контуров (В2) — отдельное решение после
// стабилизации B (D-02). День продукта — CalendarPolicy.reviewDay (UTC epoch-day);
// normalizedDay (локальная полночь) на UI и в награды не выводить. Новые поля
// dailyGoal — только nullable с safe-default, без смены версии схемы Hive.

// Ежедневная цель (файл №21 патча второго асистента).
//
// Адаптация под проект: GameDays из патча в проекте заменён на
// CalendarPolicy — дни хранятся как int epoch-day, цель считается
// по UTC-дню (как повторения и босс). Отдельного ключа-строки нет:
// повреждённый день ловится проверкой типа.

import '../storage/profile_keys.dart';
import '../storage/profile_store.dart';
import '../time/calendar_policy.dart';

/// Состояние ежедневной цели.
class DailyGoalState {
  DailyGoalState({
    required this.dayKey,
    required this.target,
    required Set<String> lessonIds,
  }) : lessonIds = Set<String>.unmodifiable(lessonIds) {
    if (target <= 0) {
      throw ArgumentError.value(target, 'target');
    }
  }

  /// UTC-день (epoch-day), к которому относится цель.
  final int dayKey;
  final int target;
  final Set<String> lessonIds;

  int get completed => lessonIds.length;

  bool get isCompleted => completed >= target;

  int get remaining =>
      completed >= target ? 0 : target - completed;

  double get progress =>
      (completed / target).clamp(0.0, 1.0).toDouble();

  Map<String, Object> toMap() => <String, Object>{
        'dayKey': dayKey,
        'target': target,
        'lessonIds': lessonIds.toList(growable: false),
      };
}

/// Управляет ежедневной целью пользователя.
///
/// Для MVP цель — три разных успешно пройденных урока за UTC-день.
/// Награда за цель (файл №16) выдаётся координатором игрового цикла.
class DailyGoalService {
  DailyGoalService(
    this._profileStore, {
    this.target = 3,
  }) {
    if (target <= 0) {
      throw ArgumentError.value(target, 'target');
    }
  }

  final ProfileStore _profileStore;
  final int target;

  static const String storageKey = ProfileKeys.dailyGoalState;

  DailyGoalState current({DateTime? at}) {
    final int today =
        CalendarPolicy.reviewDay(at ?? DateTime.now());

    final Object? raw = _profileStore.rawValue(storageKey);

    if (raw == null) {
      return _empty(today);
    }

    if (raw is! Map) {
      throw const FormatException('Повреждены данные цели.');
    }

    final day = raw['dayKey'];
    final ids = raw['lessonIds'];
    final savedTarget = raw['target'];

    if (day is! int ||
        ids is! List ||
        savedTarget is! int ||
        savedTarget <= 0 ||
        ids.any((id) => id is! String || id.trim().isEmpty)) {
      throw const FormatException('Некорректная структура цели.');
    }

    if (day < today) {
      return _empty(today);
    }

    if (day > today) {
      throw StateError(
        'Дата устройства раньше сохранённого игрового дня.',
      );
    }

    return DailyGoalState(
      dayKey: today,
      target: savedTarget,
      lessonIds: ids.cast<String>().toSet(),
    );
  }

  /// Регистрирует успешно пройденный урок.
  Future<DailyGoalState> recordLesson(
    String lessonId, {
    DateTime? at,
  }) async {
    final id = lessonId.trim();
    if (id.isEmpty) {
      throw ArgumentError.value(lessonId, 'lessonId');
    }

    final DailyGoalState previous = current(at: at);

    if (previous.lessonIds.contains(id)) {
      return previous;
    }

    final DailyGoalState updated = DailyGoalState(
      dayKey: previous.dayKey,
      target: previous.target,
      lessonIds: <String>{...previous.lessonIds, id},
    );

    await _profileStore.setRawValue(
      storageKey,
      updated.toMap(),
    );

    return updated;
  }

  DailyGoalState _empty(int dayKey) {
    return DailyGoalState(
      dayKey: dayKey,
      target: target,
      lessonIds: <String>{},
    );
  }
}
