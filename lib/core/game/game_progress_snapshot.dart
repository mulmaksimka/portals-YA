// Согласованный снимок игрового прогресса (файл №24 патча второго
// асистента; INC-040 — версионирование схемы снимка).
//
// Адаптация под проект: опыт называется xp (не experience), день
// ежедневной цели — int epoch-day через CalendarPolicy (не строка).
//
// С INC-040 снимок версионирован собственным ключом schemaVersion
// (GameProgressSnapshot.currentSchemaVersion = 1), независимым от
// версии профиля Hive и версии приложения. Контракт декодирования:
//
// 1. Исторические снимки без ключа schemaVersion (условная v0)
//    читаются, если все обязательные поля корректны.
// 2. Более новая схема отклоняется типизированной ошибкой
//    GameFailureType.unsupportedSchema БЕЗ изменения данных.
// 3. Повреждённые данные отклоняются: fromMap() возвращает null,
//    нулевой прогресс не подставляется.
// 4. XP и монеты принимаются только как int >= 0: дробные (включая
//    25.0), NaN и бесконечность отклоняются без приведения через
//    toInt().
// 5. Неизвестные поля сохраняются на верхнем уровне и внутри
//    dailyGoal и переживают чтение, copyWith() и повторную запись.
//
// Снимок пока не заменяет старые ключи Hive автоматически: это новая
// внутренняя модель для репозитория игрового прогресса (файл №25).
// Репозиторий обязан искать сначала новый ключ, при отсутствии —
// собрать снимок из старых ключей, сохранить его и не удалять старые
// ключи до успешного чтения нового снимка; при повреждённом снимке —
// безопасное восстановление вместо молчаливого обнуления баланса.

import '../time/calendar_policy.dart';
import 'daily_goal_service.dart';
import 'game_failure.dart';

/// Атомарно сохраняемый снимок игрового прогресса.
class GameProgressSnapshot {
  /// Актуальная версия схемы снимка. Не смешивать с версией профиля
  /// Hive (kProfileSchemaVersion) и версией приложения (AppVersion).
  static const int currentSchemaVersion = 1;

  /// Ключи, известные верхней схеме v1. Всё остальное — расширения.
  static const Set<String> _knownKeys = <String>{
    'schemaVersion',
    'xp',
    'coins',
    'completedLessonIds',
    'processedRewardEvents',
    'dailyGoal',
    'updatedAt',
  };

  /// Ключи, известные вложенной схеме dailyGoal.
  static const Set<String> _knownDailyGoalKeys = <String>{
    'dayKey',
    'target',
    'lessonIds',
  };

  // Публичный конструктор сохраняет прежнюю сигнатуру (совместимость
  // вызовов, раздел 1 ТЗ INC-040) и создаёт снимок без расширений.
  GameProgressSnapshot({
    required int xp,
    required int coins,
    required Set<String> completedLessonIds,
    required Set<String> processedRewardEvents,
    required DailyGoalState dailyGoal,
    required DateTime updatedAt,
  }) : this._internal(
          xp: xp,
          coins: coins,
          completedLessonIds: completedLessonIds,
          processedRewardEvents: processedRewardEvents,
          dailyGoal: dailyGoal,
          updatedAt: updatedAt,
          unknownFields: const <String, Object?>{},
          dailyGoalUnknownFields: const <String, Object?>{},
        );

  GameProgressSnapshot._internal({
    required this.xp,
    required this.coins,
    required Set<String> completedLessonIds,
    required Set<String> processedRewardEvents,
    required this.dailyGoal,
    required DateTime updatedAt,
    required Map<String, Object?> unknownFields,
    required Map<String, Object?> dailyGoalUnknownFields,
  })  : completedLessonIds = Set<String>.unmodifiable(
          completedLessonIds,
        ),
        processedRewardEvents = Set<String>.unmodifiable(
          processedRewardEvents,
        ),
        updatedAt = updatedAt.toUtc(),
        // Копии хранятся неизменяемыми: мутация исходных карт не
        // затрагивает модель (раздел 8.3 INC-040).
        _unknownFields = Map<String, Object?>.unmodifiable(
          Map<String, Object?>.of(unknownFields),
        ),
        _dailyGoalUnknownFields = Map<String, Object?>.unmodifiable(
          Map<String, Object?>.of(dailyGoalUnknownFields),
        ) {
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

  /// Неизвестные поля верхнего уровня (расширения схемы).
  final Map<String, Object?> _unknownFields;

  /// Неизвестные поля внутри dailyGoal. Хранятся на уровне снимка,
  /// поэтому переживают замену dailyGoal через copyWith().
  final Map<String, Object?> _dailyGoalUnknownFields;

  int get completedLessons => completedLessonIds.length;

  Map<String, Object?> toMap() {
    // Каждая сериализация создаёт новые структуры: изменение
    // результата toMap() не затрагивает модель и не влияет на
    // следующий результат toMap() (разделы 8.3, 10.1 INC-040).
    final Map<String, Object?> result =
        _copyExtensionMap(_unknownFields);

    // Известные поля имеют приоритет над расширениями.
    result['schemaVersion'] = currentSchemaVersion;
    result['xp'] = xp;
    result['coins'] = coins;
    result['completedLessonIds'] =
        completedLessonIds.toList(growable: false);
    result['processedRewardEvents'] =
        processedRewardEvents.toList(growable: false);

    final Map<String, Object?> goalExtensions =
        _copyExtensionMap(_dailyGoalUnknownFields);

    goalExtensions.addAll(dailyGoal.toMap());

    result['dailyGoal'] = goalExtensions;
    result['updatedAt'] = updatedAt.toIso8601String();

    return result;
  }

  /// Декодирует снимок. Возвращает null для повреждённых данных,
  /// бросает GameFailure(type: unsupportedSchema) для схемы новее
  /// текущей. null при любом отклонении — без исключений.
  static GameProgressSnapshot? fromMap(Object? raw) {
    if (raw is! Map) return null;

    if (!raw.containsKey('schemaVersion')) {
      // Исторический формат: условная v0 определяется исключительно
      // отсутствием поля. Явный 0 допустимой версией не считается.
      return _decodeKnown(raw);
    }

    final Object? rawVersion = raw['schemaVersion'];

    // Строка, bool, double (включая 1.0, NaN, бесконечность), null —
    // повреждение, а не «старая версия».
    if (rawVersion is! int) return null;

    if (rawVersion <= 0) return null;

    if (rawVersion > currentSchemaVersion) {
      // Отклоняем до чтения содержимого снимка: данные остаются в
      // хранилище неизменными, сброс не предлагается.
      throw GameFailure(
        type: GameFailureType.unsupportedSchema,
        message: 'Снимок прогресса сохранён более новой версией '
            'приложения (schema v$rawVersion). Обновите приложение, '
            'чтобы продолжить. Данные не будут изменены.',
        cause: rawVersion,
      );
    }

    return _decodeKnown(raw);
  }

  GameProgressSnapshot copyWith({
    int? xp,
    int? coins,
    Set<String>? completedLessonIds,
    Set<String>? processedRewardEvents,
    DailyGoalState? dailyGoal,
    DateTime? updatedAt,
  }) {
    return GameProgressSnapshot._internal(
      xp: xp ?? this.xp,
      coins: coins ?? this.coins,
      completedLessonIds:
          completedLessonIds ?? this.completedLessonIds,
      processedRewardEvents:
          processedRewardEvents ?? this.processedRewardEvents,
      dailyGoal: dailyGoal ?? this.dailyGoal,
      updatedAt: updatedAt ?? this.updatedAt,
      // Расширения обоих уровней переживают copyWith(); при замене
      // dailyGoal его неизвестные поля тоже сохраняются, потому что
      // хранятся на уровне снимка.
      unknownFields: _unknownFields,
      dailyGoalUnknownFields: _dailyGoalUnknownFields,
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

  /// Проверяет известные поля известной версии. Каждая проверка
  /// явная: никакой широкий catch с подстановкой значений по
  /// умолчанию не используется.
  static GameProgressSnapshot? _decodeKnown(Map raw) {
    final Object? rawXp = raw['xp'];
    final Object? rawCoins = raw['coins'];
    final Object? rawCompletedLessons = raw['completedLessonIds'];
    final Object? rawRewardEvents = raw['processedRewardEvents'];
    final Object? rawDailyGoal = raw['dailyGoal'];
    final Object? rawUpdatedAt = raw['updatedAt'];

    // Только int >= 0: дробные значения (включая 25.0), NaN и
    // бесконечность отклоняются без приведения через toInt().
    if (rawXp is! int || rawXp < 0) return null;

    if (rawCoins is! int || rawCoins < 0) return null;

    if (rawUpdatedAt is! String) return null;

    final DateTime? updatedAt = DateTime.tryParse(rawUpdatedAt);

    if (updatedAt == null) return null;

    if (rawCompletedLessons is! Iterable) return null;

    if (rawRewardEvents is! Iterable) return null;

    if (rawDailyGoal is! Map) return null;

    final Set<String>? completedLessonIds =
        _readStringSet(rawCompletedLessons);

    final Set<String>? processedRewardEvents =
        _readStringSet(rawRewardEvents);

    if (completedLessonIds == null ||
        processedRewardEvents == null) {
      return null;
    }

    final DailyGoalState? dailyGoal =
        _dailyGoalFromMap(rawDailyGoal);

    if (dailyGoal == null) return null;

    // Неизвестные поля проверяются и защитно копируются на обоих
    // уровнях. Неподдерживаемый тип расширения — повреждение всего
    // снимка: молча отбрасывать расширение нельзя.
    final Map<String, Object?>? topExtensions =
        _extractExtensions(raw, _knownKeys);

    if (topExtensions == null) return null;

    final Map<String, Object?>? goalExtensions =
        _extractExtensions(rawDailyGoal, _knownDailyGoalKeys);

    if (goalExtensions == null) return null;

    return GameProgressSnapshot._internal(
      xp: rawXp,
      coins: rawCoins,
      completedLessonIds: completedLessonIds,
      processedRewardEvents: processedRewardEvents,
      dailyGoal: dailyGoal,
      updatedAt: updatedAt,
      unknownFields: topExtensions,
      dailyGoalUnknownFields: goalExtensions,
    );
  }

  /// Читает коллекцию строковых ID. Каждый элемент обязан быть
  /// непустой строкой после trim(). Непустой ID сохраняется
  /// буквально (пробелы по краям не удаляются). Дубликаты
  /// сворачиваются в множество, как в существующей реализации.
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

    // dayKey — int любой, включая отрицательные исторические
    // epoch-day; target — строго int > 0.
    if (rawDayKey is! int) return null;

    if (rawTarget is! int || rawTarget <= 0) return null;

    if (rawLessonIds is! Iterable) return null;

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

  /// Отбирает неизвестные поля карты и защитно копирует их.
  /// Возвращает null при нестроковом ключе или неподдерживаемом
  /// значении расширения.
  static Map<String, Object?>? _extractExtensions(
    Map raw,
    Set<String> knownKeys,
  ) {
    final Map<String, Object?> extensions = <String, Object?>{};

    for (final Object? key in raw.keys) {
      if (key is! String) return null;

      if (knownKeys.contains(key)) continue;

      final Object? value = raw[key];

      final Object? copied =
          _copyExtensionValue(value, <Object>{});

      if (copied == null && !_isSupportedExtension(value)) {
        return null;
      }

      extensions[key] = copied;
    }

    return extensions;
  }

  /// Глубокая копия значения расширения. Возвращает null только для
  /// неподдерживаемых значений: нестроковых ключей карт, бесконечных
  /// и нечисловых double, посторонних типов и циклов.
  static Object? _copyExtensionValue(
    Object? value,
    Set<Object> visiting,
  ) {
    if (value == null) return null;

    if (value is bool || value is String || value is int) {
      return value;
    }

    if (value is double) {
      if (!value.isFinite) return null;

      return value;
    }

    if (value is List) {
      if (visiting.contains(value)) return null;

      visiting.add(value);

      final List<Object?> result = <Object?>[];

      for (final Object? element in value) {
        final Object? copied =
            _copyExtensionValue(element, visiting);

        if (copied == null &&
            element != null &&
            !_isSupportedExtension(element)) {
          return null;
        }

        result.add(copied);
      }

      visiting.remove(value);

      return result;
    }

    if (value is Map) {
      if (visiting.contains(value)) return null;

      visiting.add(value);

      final Map<String, Object?> result = <String, Object?>{};

      for (final Object? rawKey in value.keys) {
        if (rawKey is! String) return null;

        final Object? rawElement = value[rawKey];

        final Object? copied =
            _copyExtensionValue(rawElement, visiting);

        if (copied == null &&
            rawElement != null &&
            !_isSupportedExtension(rawElement)) {
          return null;
        }

        result[rawKey] = copied;
      }

      visiting.remove(value);

      return result;
    }

    // Посторонний тип (не поддерживаемое значение) — отклонение.
    return null;
  }

  /// Проверяет поддержку значения без копирования. Используется для
  /// различения «копия = null, потому что значение null» и «копия
  /// = null, потому что значение не поддерживается».
  static bool _isSupportedExtension(Object? value) {
    if (value == null) return true;

    if (value is bool || value is String || value is int) {
      return true;
    }

    if (value is double) return value.isFinite;

    if (value is List) {
      return value.every(_isSupportedExtension);
    }

    if (value is Map) {
      return value.keys.every((Object? key) => key is String) &&
          value.values.every(_isSupportedExtension);
    }

    return false;
  }

  /// Свежая глубокая копия карты расширений для сериализации.
  /// Хранимые расширения всегда валидны по определению (проверены
  /// при чтении), поэтому копирование здесь не может отклониться.
  static Map<String, Object?> _copyExtensionMap(
    Map<String, Object?> source,
  ) {
    final Map<String, Object?> result = <String, Object?>{};

    for (final MapEntry<String, Object?> entry in source.entries) {
      result[entry.key] = _copyValidExtension(entry.value, <Object>{});
    }

    return result;
  }

  static Object? _copyValidExtension(
    Object? value,
    Set<Object> visiting,
  ) {
    if (value == null) return null;

    if (value is bool || value is String || value is int) {
      return value;
    }

    if (value is double) return value;

    if (value is List) {
      final List<Object?> result = <Object?>[];

      for (final Object? element in value) {
        result.add(_copyValidExtension(element, visiting));
      }

      return result;
    }

    if (value is Map<String, Object?>) {
      final Map<String, Object?> result = <String, Object?>{};

      for (final MapEntry<String, Object?> entry in value.entries) {
        result[entry.key] =
            _copyValidExtension(entry.value, visiting);
      }

      return result;
    }

    throw StateError('Недопустимое расширение снимка: $value');
  }
}
