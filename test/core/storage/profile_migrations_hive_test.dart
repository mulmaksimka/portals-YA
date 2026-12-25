import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:portals/core/storage/profile_keys.dart';
import 'package:portals/core/storage/profile_migration_failure.dart';
import 'package:portals/core/storage/profile_migrations.dart';
import 'package:portals/core/time/calendar_policy.dart';

/// Hive-интеграционные тесты миграции профиля (INC-041, раздел 13):
/// реальный box на диске, а не только in-memory подстановка.
///
/// Смещение зоны фиксировано (-10 часов): локальный день действительно
/// отличается от UTC-дня, конвертация проверяется по значению.
const Duration kWestOffset = Duration(hours: -10);
const int kUtcDay = 20455;

Map<String, Object?> _snapshotOf(Box box) => <String, Object?>{
      for (final dynamic key in box.keys) key as String: box.get(key),
    };

Future<Box> _openProfileBox() => Hive.openBox(ProfileKeys.profileBoxName);

Future<void> _seed(Box box, Map<String, Object?> values) async {
  for (final MapEntry<String, Object?> entry in values.entries) {
    await box.put(entry.key, entry.value);
  }
}

Future<void> _expectFailure(
  Box box,
  ProfileMigrationFailureType expectedType,
) async {
  try {
    await migrateProfileBox(box, timeZoneOffset: kWestOffset);
  } on ProfileMigrationFailure catch (error) {
    expect(error.type, expectedType);
    return;
  }
  fail('ожидался ProfileMigrationFailure, а миграция прошла успешно');
}

void main() {
  late Directory tempDir;

  setUp(() {
    tempDir = Directory.systemTemp.createTempSync('portals_profile_hive');
    Hive.init(tempDir.path);
  });

  tearDown(() async {
    await Hive.close();
    if (tempDir.existsSync()) {
      tempDir.deleteSync(recursive: true);
    }
  });

  test('M41-H-01: профиль v2 мигрирует; после закрытия и повторного открытия '
      'повторный запуск идемпотентен, конвертация не повторяется', () async {
    final Box box = await _openProfileBox();
    await _seed(box, <String, Object?>{
      ProfileKeys.schemaVersion: 2,
      ProfileKeys.streakCurrent: 3,
      ProfileKeys.streakBest: 5,
      ProfileKeys.streakLastDay: kUtcDay,
      ProfileKeys.xp: 120,
      ProfileKeys.coins: 42,
    });

    await migrateProfileBox(box, timeZoneOffset: kWestOffset);
    final Map<String, Object?> afterFirst = _snapshotOf(box);
    expect(afterFirst[ProfileKeys.schemaVersion], kProfileSchemaVersion);
    expect(afterFirst['streakLastDayUtcBackup'], kUtcDay);
    expect(
      afterFirst[ProfileKeys.streakLastDay],
      CalendarPolicy.localDayFromUtcDay(kUtcDay, offset: kWestOffset),
    );

    // Симуляция прерывания/перезапуска: закрыть и снова открыть реальный box.
    await Hive.close();
    final Box reopened = await _openProfileBox();

    await migrateProfileBox(reopened, timeZoneOffset: kWestOffset);
    final Map<String, Object?> afterSecond = _snapshotOf(reopened);
    // Ни один ключ не изменился: повторный запуск идемпотентен.
    expect(afterSecond, afterFirst);
    // Исходный UTC-день остался в backup, локальный день не «съехал».
    expect(afterSecond['streakLastDayUtcBackup'], kUtcDay);
    expect(
      afterSecond[ProfileKeys.streakLastDay],
      CalendarPolicy.localDayFromUtcDay(kUtcDay, offset: kWestOffset),
    );
  });

  test('M41-H-02: будущая версия — ошибка совместимости, ни одной записи',
      () async {
    final Box box = await _openProfileBox();
    await _seed(box, <String, Object?>{
      ProfileKeys.schemaVersion: kProfileSchemaVersion + 1,
      ProfileKeys.xp: 42,
    });
    final Map<String, Object?> before = _snapshotOf(box);

    await _expectFailure(box, ProfileMigrationFailureType.unsupportedSchemaVersion);
    // Будущая версия не перезаписана, профиль не изменён.
    expect(_snapshotOf(box), before);
  });

  test('M41-H-03: повреждённая версия — corruptedSchemaVersion, данные целы',
      () async {
    final Box box = await _openProfileBox();
    await _seed(box, <String, Object?>{
      ProfileKeys.schemaVersion: 'oops',
      ProfileKeys.xp: 77,
      ProfileKeys.coins: 12,
    });
    final Map<String, Object?> before = _snapshotOf(box);

    await _expectFailure(box, ProfileMigrationFailureType.corruptedSchemaVersion);
    expect(_snapshotOf(box), before);
  });

  test('M41-H-04: повреждённый backup — corruptedStreakBackup, данные целы',
      () async {
    final Box box = await _openProfileBox();
    await _seed(box, <String, Object?>{
      ProfileKeys.schemaVersion: 2,
      ProfileKeys.streakLastDay: kUtcDay,
      ProfileKeys.xp: 5,
    });
    await box.put('streakLastDayUtcBackup', 'not-a-day');
    final Map<String, Object?> before = _snapshotOf(box);

    await _expectFailure(box, ProfileMigrationFailureType.corruptedStreakBackup);
    expect(_snapshotOf(box), before);
  });

  test('M41-H-05: сохранность всех ключей после миграции', () async {
    final Box box = await _openProfileBox();
    final Map<String, Object?> seed = <String, Object?>{
      ProfileKeys.schemaVersion: 2,
      ProfileKeys.streakCurrent: 3,
      ProfileKeys.streakBest: 5,
      ProfileKeys.streakLastDay: kUtcDay,
      ProfileKeys.xp: 320,
      ProfileKeys.coins: 87,
      ProfileKeys.completedLessonIds: <String>['lesson_001', 'lesson_002'],
      ProfileKeys.processedRewardEvents: <String>['event_001'],
      ProfileKeys.gameProgressSnapshot: <String, Object?>{
        'schemaVersion': 1,
        'xp': 320,
        'coins': 87,
      },
      'customFutureKey': <String, Object?>{'enabled': true},
    };
    await _seed(box, seed);

    await migrateProfileBox(box, timeZoneOffset: kWestOffset);

    // Все исходные ключи на месте со значениями без изменений.
    for (final MapEntry<String, Object?> entry in seed.entries) {
      if (entry.key == ProfileKeys.streakLastDay ||
          entry.key == ProfileKeys.schemaVersion) {
        continue;
      }
      expect(box.get(entry.key), entry.value, reason: 'ключ: ${entry.key}');
    }
    // Изменились только три миграционных ключа.
    expect(box.get(ProfileKeys.schemaVersion), kProfileSchemaVersion);
    expect(box.get('streakLastDayUtcBackup'), kUtcDay);
    expect(
      box.get(ProfileKeys.streakLastDay),
      CalendarPolicy.localDayFromUtcDay(kUtcDay, offset: kWestOffset),
    );
    // Нет новых ключей, кроме миграционного архива.
    expect(_snapshotOf(box).keys.length, seed.keys.length + 1);
  });
}
