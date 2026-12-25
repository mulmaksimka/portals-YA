import 'package:hive_flutter/hive_flutter.dart';

import '../time/calendar_policy.dart';
import 'profile_keys.dart';
import 'profile_migration_failure.dart';

/// Текущая версия схемы хранилища профиля.
///
/// Версия растёт, когда меняются ключи или форматы данных:
/// 1 — сборки до шага 20 (без метки версии);
/// 2 — шаг 20 (миграция уровня и рекордов, атомарные записи);
/// 3 — шаг 24 (строки по локальному дню: streakLastDay хранит
///     локальный индекс дня вместо UTC).
const int kProfileSchemaVersion = 3;

/// Архивный ключ миграции v2 → v3: исходный UTC-день стрика.
///
/// Константы для него в [ProfileKeys] нет (файл не входит в границы
/// INC-041), поэтому строка закреплена здесь и не переименовывается.
const String kStreakLastDayUtcBackupKey = 'streakLastDayUtcBackup';

/// Миграция старых ключей при обновлении приложения.
///
/// Запускается в main() сразу после открытия box, до начала игры.
/// Правила миграции:
/// 1. данные никогда не удаляются молча: если содержимое ключа
///    переезжает в новый формат, старое значение остаётся в box как архив;
/// 2. каждый перенос оформляется отдельным блоком `if (version < N)`,
///    чтобы обновление с любой старой версии шло последовательно;
/// 3. версия не понижается: если данные уже новой схемы, миграции не
///    запускаются и номер версии не перезаписывается меньшим;
/// 4. INC-041: чтение версии строго типизировано. Отсутствующий ключ —
///    это исторический профиль v1, а не повреждение. Сохранённый null,
///    строка, bool, double (включая 2.0), NaN и Infinity — повреждение
///    метки версии и дают corruptedSchemaVersion без записи; версия
///    больше текущей — unsupportedSchemaVersion без записи;
/// 5. INC-041: миграция стрика возобновляема. Источник истины —
///    kStreakLastDayUtcBackupKey; существующий корректный backup не
///    перезаписывается, повторный запуск идемпотентен;
/// 6. INC-041: версия схемы записывается последней. Hive не
///    транзакционен — box.put не атомарны, гарантируется только
///    безопасный повторный запуск (STORAGE_SCHEMA, раздел 2).
Future<void> migrateProfileBox(Box box, {Duration? timeZoneOffset}) async {
  final int storedVersion = _readStoredVersion(box);
  // Версия не понижается и не перезаписывается: профиль уже v3.
  if (storedVersion == kProfileSchemaVersion) return;
  // Не запускаем миграции старой сборки поверх данных новой схемы.
  if (storedVersion > kProfileSchemaVersion) {
    throw const ProfileMigrationFailure(
      type: ProfileMigrationFailureType.unsupportedSchemaVersion,
      message:
          'Профиль создан в более новой версии приложения. '
          'Обновите приложение, чтобы продолжить.',
    );
  }

  if (storedVersion < 2) {
    // Версия 1 → 2: имена ключей не менялись — переносить нечего.
  }

  if (storedVersion < 3) {
    // Версия 2 → 3: стрики перешли на локальный календарный день.
    await _migrateStreakDayToLocal(box, timeZoneOffset: timeZoneOffset);
  }

  // Версия пишется последней: если прерваться раньше, повторный запуск
  // корректно возобновит миграцию (см. 5 и 6).
  await _put(box, ProfileKeys.schemaVersion, kProfileSchemaVersion);
}

/// Читает сохранённую версию схемы по правилам ТЗ INC-041 (раздел 4):
/// наличие ключа, затем тип, затем диапазон. Запрещённые записи вида
/// `box.get('schemaVersion') ?? 1` не используются: сохранённый null
/// должен отличаться от отсутствующего ключа.
int _readStoredVersion(Box box) {
  final bool hasVersion;
  try {
    hasVersion = box.containsKey(ProfileKeys.schemaVersion);
  } catch (error, stackTrace) {
    throw ProfileMigrationFailure(
      type: ProfileMigrationFailureType.storageRead,
      message: 'Не удалось прочитать версию схемы профиля.',
      cause: error,
      stackTrace: stackTrace,
    );
  }
  // Отсутствующий ключ — это не повреждение: исторический профиль v1.
  if (!hasVersion) return 1;

  final Object? rawVersion;
  try {
    rawVersion = box.get(ProfileKeys.schemaVersion);
  } catch (error, stackTrace) {
    throw ProfileMigrationFailure(
      type: ProfileMigrationFailureType.storageRead,
      message: 'Не удалось прочитать версию схемы профиля.',
      cause: error,
      stackTrace: stackTrace,
    );
  }

  // Строка, null, bool, double (включая 2.0), NaN и Infinity —
  // повреждение метки версии. num.toInt() не используется.
  if (rawVersion is! int) {
    throw const ProfileMigrationFailure(
      type: ProfileMigrationFailureType.corruptedSchemaVersion,
      message: 'Не удалось прочитать сохранённый профиль. Ваши данные не удалены.',
    );
  }
  // 0 и отрицательные значения не могут быть результатом записи —
  // это повреждение данных.
  if (rawVersion < 1) {
    throw const ProfileMigrationFailure(
      type: ProfileMigrationFailureType.corruptedSchemaVersion,
      message: 'Не удалось прочитать сохранённый профиль. Ваши данные не удалены.',
    );
  }
  return rawVersion;
}

/// Перенос стрика с UTC-дня на локальный день (миграция v2 → v3) с
/// возобновлением: исходный UTC-день сохраняется в архив, поэтому
/// прерванная миграция не конвертирует уже локальный день повторно.
Future<void> _migrateStreakDayToLocal(Box box, {Duration? timeZoneOffset}) async {
  final int sourceUtcDay;
  final Object? backup;
  try {
    backup = box.containsKey(kStreakLastDayUtcBackupKey)
        ? box.get(kStreakLastDayUtcBackupKey)
        : null;
  } catch (error, stackTrace) {
    throw ProfileMigrationFailure(
      type: ProfileMigrationFailureType.storageRead,
      message: 'Не удалось прочитать архив миграции стрика.',
      cause: error,
      stackTrace: stackTrace,
    );
  }

  if (backup != null) {
    // Источник истины — уже сохранённый backup. Существующий корректный
    // backup запрещено перезаписывать (ТЗ INC-041, раздел 7.2).
    if (backup is! int || backup <= 0) {
      throw const ProfileMigrationFailure(
        type: ProfileMigrationFailureType.corruptedStreakBackup,
        message: 'Не удалось прочитать сохранённый профиль. Ваши данные не удалены.',
      );
    }
    sourceUtcDay = backup;
  } else {
    final Object? stored;
    try {
      stored = box.containsKey(ProfileKeys.streakLastDay)
          ? box.get(ProfileKeys.streakLastDay)
          : null;
    } catch (error, stackTrace) {
      throw ProfileMigrationFailure(
        type: ProfileMigrationFailureType.storageRead,
        message: 'Не удалось прочитать день стрика.',
        cause: error,
        stackTrace: stackTrace,
      );
    }

    if (stored == null) {
      // Стрик отсутствовал: фиктивный день не создаётся и значение 0
      // не записывается (контракт StreakState: 0 — «тренировок ещё не было»).
      // Обновится только версия схемы — в migrateProfileBox.
      return;
    }
    if (stored is! int || stored < 0) {
      throw const ProfileMigrationFailure(
        type: ProfileMigrationFailureType.corruptedStreakDay,
        message: 'Не удалось прочитать сохранённый профиль. Ваши данные не удалены.',
      );
    }
    if (stored == 0) {
      // 0 по контракту StreakState — «тренировок ещё не было»:
      // конвертировать нечего, фиктивный день не создаётся.
      return;
    }

    // Обязательный порядок записи: 1) backup исходного UTC-дня,
    // 2) локальное значение streakLastDay, 3) версия схемы (в вызывающем).
    await _put(box, kStreakLastDayUtcBackupKey, stored);
    sourceUtcDay = stored;
  }

  final int localDay =
      CalendarPolicy.localDayFromUtcDay(sourceUtcDay, offset: timeZoneOffset);
  await _put(box, ProfileKeys.streakLastDay, localDay);
}

/// Запись с классификацией сбоя записи как storageWrite.
Future<void> _put(Box box, String key, Object? value) async {
  try {
    await box.put(key, value);
  } catch (error, stackTrace) {
    throw ProfileMigrationFailure(
      type: ProfileMigrationFailureType.storageWrite,
      message: 'Не удалось завершить обновление профиля. Повторите попытку.',
      cause: error,
      stackTrace: stackTrace,
    );
  }
}
