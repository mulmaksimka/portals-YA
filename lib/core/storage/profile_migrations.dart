import 'package:hive_flutter/hive_flutter.dart';

import '../../data/content/word_id.dart';
import '../time/calendar_policy.dart';
import 'profile_keys.dart';
import 'profile_migration_failure.dart';

/// Текущая версия схемы хранилища профиля.
///
/// Версия растёт, когда меняются ключи или форматы данных:
/// 1 — сборки до шага 20 (без метки версии);
/// 2 — шаг 20 (миграция уровня и рекордов, атомарные записи);
/// 3 — шаг 24 (строки по локальному дню: streakLastDay хранит
///     локальный индекс дня вместо UTC);
/// 4 — шаг 106/A3-06 (словарные ключи favorites, repeats, scout,
///     reviewCards и reviewQueue переезжают с написаний en на
///     детерминированные wordId `<уровень>:<en>`; см. word_id.dart).
const int kProfileSchemaVersion = 4;

/// Архивный ключ миграции v2 → v3: исходный UTC-день стрика.
///
/// Константы для него в [ProfileKeys] нет (файл не входит в границы
/// INC-041), поэтому строка закреплена здесь и не переименовывается.
const String kStreakLastDayUtcBackupKey = 'streakLastDayUtcBackup';

/// Архивные ключи миграции v3 → v4: исходные значения словарных ключей
/// сохраняются как есть, конвертированное значение пишется в обычный
/// ключ (правило «данные никогда не удаляются молча»). Не входят в
/// границы INC-041 — закреплены здесь.
const String kFavoritesV3BackupKey = 'favoritesV3Backup';
const String kRepeatsV3BackupKey = 'repeatsV3Backup';
const String kScoutV3BackupKey = 'scoutV3Backup';
const String kReviewCardsV3BackupKey = 'reviewCardsV3Backup';
const String kReviewQueueV3BackupKey = 'reviewQueueV3Backup';

/// Уровень, который назначается legacy-записям при миграции v3 → v4.
///
/// Старые словарные ключи хранят только написание en без уровня, а
/// wordId требует уровень. Всё текущее содержимое контента — уровень 1,
/// поэтому старые записи маппятся на уровень 1. Записи, не входящие в
/// контент (удалённые слова прошлых сборок), сохраняются в архивных
/// ключах с исходным написанием — их можно разрулить вручную позже.
const int kV4LegacyWordLevel = 1;

/// Конвертирует legacy-строку en в wordId. Строки, уже похожие на
/// wordId (после прерванной и возобновлённой миграции), возвращаются
/// как есть; пустые строки — повреждение данных.
String _migratedWordKey(String raw) {
  final String trimmed = raw.trim();
  if (trimmed.isEmpty) {
    throw const ProfileMigrationFailure(
      type: ProfileMigrationFailureType.corruptedWordKeys,
      message: 'Не удалось прочитать сохранённый профиль. Ваши данные не удалены.',
    );
  }
  return isWordIdLike(trimmed) ? trimmed : wordIdFor(kV4LegacyWordLevel, trimmed);
}

/// Возвращает true, если значение ключа уже в новой схеме (либо архив
/// уже создан) — конвертация не повторяется.
bool _alreadyMigrated(Object? value) {
  if (value == null) return true;
  if (value is List) {
    return value.every((Object? e) =>
        e is String && (e.trim().isEmpty ? false : isWordIdLike(e.trim())));
  }
  if (value is Map) {
    return value.keys.every((Object? e) =>
        e is String && (e.trim().isEmpty ? false : isWordIdLike(e.trim())));
  }
  return false;
}

/// Миграция словарных ключей v3 → v4 (A3-06).
///
/// Каждое значение: 1) если архив уже существует — конвертация пропускается
/// (возобновляемость, прецедент streakLastDayUtcBackup); 2) если значение
/// уже в новой схеме — конвертация пропускается; 3) иначе архив исходного
/// значения, затем запись конвертированного. Повреждённые значения
/// (не список/не карта, нестроковые или пустые элементы) дают
/// [ProfileMigrationFailure] с типом corruptedWordKeys и НЕ записывают
/// новых значений: данные остаются как есть.
Future<void> _migrateWordKeys(Box box) async {
  final List<MapEntry<String, Object?>> jobs = <MapEntry<String, Object?>>[
    MapEntry(kFavoritesV3BackupKey, box.get(ProfileKeys.favorites)),
    MapEntry(kRepeatsV3BackupKey, box.get(ProfileKeys.repeats)),
    MapEntry(kScoutV3BackupKey, box.get(ProfileKeys.scout)),
    MapEntry(kReviewCardsV3BackupKey, box.get(ProfileKeys.reviewCards)),
    MapEntry(kReviewQueueV3BackupKey, box.get(ProfileKeys.reviewQueue)),
  ];
  final List<String> keys = <String>[
    ProfileKeys.favorites,
    ProfileKeys.repeats,
    ProfileKeys.scout,
    ProfileKeys.reviewCards,
    ProfileKeys.reviewQueue,
  ];

  for (int i = 0; i < jobs.length; i++) {
    final String key = keys[i];
    final String backupKey = jobs[i].key;
    final Object? raw = jobs[i].value;
    if (raw == null) continue; // ключ не существовал — конвертировать нечего.

    final Object? existingBackup;
    try {
      existingBackup = box.containsKey(backupKey) ? box.get(backupKey) : null;
    } catch (error, stackTrace) {
      throw ProfileMigrationFailure(
        type: ProfileMigrationFailureType.storageRead,
        message: 'Не удалось прочитать архив миграции словарных ключей.',
        cause: error,
        stackTrace: stackTrace,
      );
    }
    if (existingBackup != null) continue; // миграция уже начата — не конвертируем.

    // Валидация: List<String> или Map со строковыми ключами.
    if (raw is List) {
      for (final Object? e in raw) {
        if (e is! String) {
          throw const ProfileMigrationFailure(
            type: ProfileMigrationFailureType.corruptedWordKeys,
            message:
                'Не удалось прочитать сохранённый профиль. Ваши данные не удалены.',
          );
        }
      }
    } else if (raw is Map) {
      for (final Object? k in raw.keys) {
        if (k is! String) {
          throw const ProfileMigrationFailure(
            type: ProfileMigrationFailureType.corruptedWordKeys,
            message:
                'Не удалось прочитать сохранённый профиль. Ваши данные не удалены.',
          );
        }
      }
    } else {
      throw const ProfileMigrationFailure(
        type: ProfileMigrationFailureType.corruptedWordKeys,
        message:
            'Не удалось прочитать сохранённый профиль. Ваши данные не удалены.',
      );
    }

    if (_alreadyMigrated(raw)) {
      // Значение уже конвертировано (прерванная миграция) — оставляем как есть.
      continue;
    }

    // Пустые элементы/ключи — повреждение (после общей проверки типов).
    if (raw is List && raw.any((Object? e) => e is String && e.trim().isEmpty)) {
      throw const ProfileMigrationFailure(
        type: ProfileMigrationFailureType.corruptedWordKeys,
        message:
            'Не удалось прочитать сохранённый профиль. Ваши данные не удалены.',
      );
    }
    if (raw is Map &&
        raw.keys.any((Object? k) => k is String && k.trim().isEmpty)) {
      throw const ProfileMigrationFailure(
        type: ProfileMigrationFailureType.corruptedWordKeys,
        message:
            'Не удалось прочитать сохранённый профиль. Ваши данные не удалены.',
      );
    }

    // Обязательный порядок записи: 1) архив исходного значения,
    // 2) конвертированное значение (версию пишет вызывающий код).
    await _put(box, backupKey, raw);

    if (raw is List) {
      final List<String> migrated = <String>[
        for (final String e in raw) _migratedWordKey(e),
      ];
      await _put(box, key, migrated);
    } else if (raw is Map) {
      final Map<String, Object?> migrated = <String, Object?>{};
      for (final MapEntry<Object?, Object?> e in raw.entries) {
        final String newId = _migratedWordKey(e.key as String);
        if (key == ProfileKeys.reviewCards && e.value is Map) {
          // Внутреннее поле wordId карточки синхронизируем с новым ключом.
          migrated[newId] = <String, Object?>{
            ...(e.value as Map).cast<String, Object?>(),
            'wordId': newId,
          };
        } else {
          migrated[newId] = e.value;
        }
      }
      await _put(box, key, migrated);
    }
  }
}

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

  if (storedVersion < 4) {
    // Версия 3 → 4: словарные ключи переезжают с написаний en на wordId.
    await _migrateWordKeys(box);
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
