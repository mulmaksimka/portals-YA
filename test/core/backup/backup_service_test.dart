// Тесты ядра локального резервного копирования (A3-14, ТЗ 3.1.20,
// BKP-001). Настоящий Hive на диске — как в reward_service_hive_test:
// подстановка не проверяет фактическую сериализацию List/Map в Hive.

import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:portals/core/backup/backup_service.dart';
import 'package:portals/core/game/game_failure.dart';
import 'package:portals/core/storage/profile_keys.dart';
import 'package:portals/core/storage/profile_migrations.dart';

void main() {
  late Directory tempDir;

  setUp(() {
    tempDir = Directory.systemTemp.createTempSync('portals_backup');
    Hive.init(tempDir.path);
  });

  tearDown(() async {
    await Hive.close();
    if (tempDir.existsSync()) {
      tempDir.deleteSync(recursive: true);
    }
  });

  Future<Box> freshBox(String name, {int schemaVersion = 3}) async {
    final Box box = await Hive.openBox(name);
    await box.clear();
    if (schemaVersion > 0) {
      box.put(ProfileKeys.schemaVersion, schemaVersion);
    }
    return box;
  }

  BackupService service(Box box, {DateTime Function()? now}) {
    return BackupService(HiveBackupStore(box), now: now);
  }

  test('BKP-001: экспорт создаёт копию с метаданными и всеми данными',
      () async {
    final Box box = await freshBox('export_full');
    box.put(ProfileKeys.coins, 250);
    box.put(ProfileKeys.xp, 175);
    box.put(
        ProfileKeys.completedLessonIds, <String>['lesson_01', 'lesson_02']);
    box.put(ProfileKeys.inventory, <String>['loot:blue_flower']);
    box.put(ProfileKeys.scout, <String, dynamic>{
      'sunshine': <String, dynamic>{'n': 1, 'ef': 2.5, 'iv': 0.0, 'due': 4},
    });
    box.put(ProfileKeys.reviewCards, <String, dynamic>{
      'sunshine': <String, dynamic>{'interval': 2, 'dueDay': 4},
    });

    final BackupService srv = service(
      box,
      now: () => DateTime.utc(2026, 12, 26, 10),
    );
    final String json = await srv.exportJson(appVersion: '0.19.50');

    final Map<String, dynamic> parsed =
        Map<String, dynamic>.from(jsonDecode(json));
    expect(parsed['format'], 'portals-backup');
    expect(parsed['formatVersion'], 1);
    expect(parsed['schemaVersion'], 3);
    expect(parsed['appVersion'], '0.19.50');
    expect(parsed['createdAt'], '2026-12-26T10:00:00.000Z');
    expect(parsed['profileId'], isA<String>());
    expect((parsed['profileId'] as String).length, 32);

    final Map<String, dynamic> data =
        Map<String, dynamic>.from(parsed['data']);
    expect(data[ProfileKeys.coins], 250);
    expect(data[ProfileKeys.xp], 175);
    expect(data[ProfileKeys.completedLessonIds],
        <String>['lesson_01', 'lesson_02']);
    expect(data[ProfileKeys.scout], isA<Map>());
    expect(data[ProfileKeys.reviewCards], isA<Map>());
    // Копия содержит ВСЕ ключи профиля, включая версию схемы.
    expect(
      data.keys,
      containsAll(<String>[
        ProfileKeys.schemaVersion,
        ProfileKeys.coins,
        ProfileKeys.inventory,
      ]),
    );
  });

  test('BKP-002: profileId генерируется один раз и сохраняется в профиле',
      () async {
    final Box box = await freshBox('export_profile_id');
    final BackupService srv = service(box);
    final String first = await srv.exportJson(appVersion: '0.19.50');
    final String second = await srv.exportJson(appVersion: '0.19.50');

    final String idFirst =
        (jsonDecode(first) as Map)['profileId'] as String;
    final String idSecond =
        (jsonDecode(second) as Map)['profileId'] as String;
    expect(idFirst, idSecond);
    expect(box.get(ProfileKeys.profileId), idFirst);
  });

  test('BKP-003: суммаризатор не пишет в профиль', () async {
    final Box box = await freshBox('export_summary');
    box.put(ProfileKeys.coins, 100);
    box.put(ProfileKeys.xp, 60);
    box.put(ProfileKeys.completedLessonIds, <String>['lesson_01']);

    final BackupService srv = service(box);
    final String json = await srv.exportJson(appVersion: '0.19.50');
    final int keysBefore = box.length;

    final BackupSummary summary = srv.summarize(json);
    expect(summary.coins, 100);
    expect(summary.xp, 60);
    expect(summary.lessonsCompleted, 1);
    expect(summary.metadata.schemaVersion, 3);
    expect(summary.metadata.createdAt, isA<DateTime>());
    expect(box.length, keysBefore);
  });

  test('BKP-004: восстановление переносит всё состояние (roundtrip)',
      () async {
    final Box source = await freshBox('roundtrip_source');
    source.put(ProfileKeys.coins, 777);
    source.put(ProfileKeys.level, 'B1');
    source.put(ProfileKeys.repeats, <String, dynamic>{
      'hello': <String, dynamic>{'count': 3},
    });

    final String json =
        await service(source).exportJson(appVersion: '0.19.50');

    // Другое устройство: непустой «чужой» профиль.
    final Box target = await freshBox('roundtrip_target');
    target.put(ProfileKeys.coins, 1);
    target.put(ProfileKeys.legendary, <String>['old_loot']);

    final BackupMetadata metadata =
        await service(target).restoreFromJson(json);
    expect(metadata.schemaVersion, 3);

    expect(target.get(ProfileKeys.coins), 777);
    expect(target.get(ProfileKeys.level), 'B1');
    expect(
      target.get(ProfileKeys.repeats),
      <String, dynamic>{'hello': <String, dynamic>{'count': 3}},
    );
    // Полная замена: ключи, которых в копии не было, не остаются.
    expect(target.get(ProfileKeys.legendary), isNull);
  });

  test('BKP-005: копия со схемой новее текущей отклоняется без записи',
      () async {
    // Валидная копия схемы 9 — экспорт бокса с schemaVersion 9.
    final Box futureBox = await freshBox('restore_future_source',
        schemaVersion: 9);
    final String json =
        await service(futureBox).exportJson(appVersion: '0.19.99');
    expect(
      (jsonDecode(json) as Map)['schemaVersion'],
      9,
    );

    final Box target = await freshBox('restore_future_target');
    target.put(ProfileKeys.coins, 5);

    await expectLater(
      service(target).restoreFromJson(json),
      throwsA(
        predicate<GameFailure>(
          (GameFailure f) => f.type == GameFailureType.unsupportedSchema,
        ),
      ),
    );
    // Профиль не тронут: отказ до любой записи.
    expect(target.get(ProfileKeys.coins), 5);
  });

  test('BKP-006: не-JSON и чужой формат не портят профиль', () async {
    final Box box = await freshBox('restore_bad_format');
    box.put(ProfileKeys.coins, 42);

    final BackupService srv = service(box);
    await expectLater(
      srv.restoreFromJson('не json вообще {'),
      throwsA(isA<GameFailure>()),
    );
    await expectLater(
      srv.restoreFromJson('{"format": "other-app", "data": {}}'),
      throwsA(isA<GameFailure>()),
    );
    expect(box.get(ProfileKeys.coins), 42);
  });

  test('BKP-007: повреждённая контрольная сумма отклоняется', () async {
    final Box box = await freshBox('restore_checksum');
    box.put(ProfileKeys.coins, 30);
    final String json =
        await service(box).exportJson(appVersion: '0.19.50');

    final Map<String, dynamic> parsed =
        Map<String, dynamic>.from(jsonDecode(json));
    final Map<String, dynamic> data =
        Map<String, dynamic>.from(parsed['data']);
    data[ProfileKeys.coins] = 999;
    parsed['data'] = data;

    await expectLater(
      service(box).restoreFromJson(jsonEncode(parsed)),
      throwsA(
        predicate<GameFailure>(
          (GameFailure f) =>
              f.type == GameFailureType.corruptedProgress &&
              f.message.contains('контрольная сумма'),
        ),
      ),
    );
    expect(box.get(ProfileKeys.coins), 30);
  });

  test('BKP-008: копия старой схемы мигрируется после восстановления',
      () async {
    // Валидная копия схемы 2 — экспорт бокса со schemaVersion 2.
    final Box oldBox = await freshBox('restore_old_source',
        schemaVersion: 2);
    oldBox.put(ProfileKeys.coins, 500);
    // Схема 2 → 3: стрики переносятся из streakLastDay (UTC) в
    // локальный день; исходный UTC-день уходит в архив.
    oldBox.put(ProfileKeys.streakLastDay, 20468);
    oldBox.put(ProfileKeys.streakCurrent, 4);

    final String json =
        await service(oldBox).exportJson(appVersion: '0.19.40');
    expect(
      (jsonDecode(json) as Map)['schemaVersion'],
      2,
    );

    final Box target = await freshBox('restore_old_target');
    final BackupMetadata metadata =
        await service(target).restoreFromJson(json);
    expect(metadata.schemaVersion, 2);

    // Миграция применила актуальную версию схемы (2 → 3 → 4, A3-06)
    // и данные сохранила.
    expect(target.get(ProfileKeys.schemaVersion), kProfileSchemaVersion);
    expect(target.get(ProfileKeys.coins), 500);
    expect(target.get('streakLastDayUtcBackup'), 20468);
  });

  test('BKP-009: экспорт отклоняется при некорректной версии схемы',
      () async {
    final Box box = await Hive.openBox('export_corrupt');
    await box.clear();
    box.put(ProfileKeys.schemaVersion, 'broken');

    await expectLater(
      service(box).exportJson(appVersion: '0.19.50'),
      throwsA(
        predicate<GameFailure>(
          (GameFailure f) =>
              f.type == GameFailureType.corruptedProgress,
        ),
      ),
    );
  });

  test('BKP-010: суммаризатор отклоняет повреждённую копию', () async {
    final Box box = await freshBox('summary_corrupt');
    final String json =
        await service(box).exportJson(appVersion: '0.19.50');

    final Map<String, dynamic> parsed =
        Map<String, dynamic>.from(jsonDecode(json));
    parsed['profileId'] = 'не-идентификатор';

    expect(
      () => service(box).summarize(jsonEncode(parsed)),
      throwsA(isA<GameFailure>()),
    );
  });
}
