// Тесты миграции v3 → v4 (A3-06 этап 2): словарные ключи переезжают
// с написаний en на детерминированные wordId '<уровень>:<en>'.
// Контракт: архив исходников, возобновляемость, повреждение без записи.
// Реальный Hive box на диске (прецедент M41-H тестов), а не подстановка.
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:portals/core/storage/profile_keys.dart';
import 'package:portals/core/storage/profile_migration_failure.dart';
import 'package:portals/core/storage/profile_migrations.dart';
import 'package:portals/data/content/word_id.dart';

Map<String, Object?> _snapshotOf(Box box) => <String, Object?>{
      for (final dynamic key in box.keys) key as String: box.get(key),
    };

Future<Box> _openProfileBox() => Hive.openBox(ProfileKeys.profileBoxName);

Future<void> _seed(Box box, Map<String, Object?> values) async {
  for (final MapEntry<String, Object?> entry in values.entries) {
    await box.put(entry.key, entry.value);
  }
}

void main() {
  late Directory tempDir;

  setUp(() {
    tempDir = Directory.systemTemp.createTempSync('portals_wordid_v3v4');
    Hive.init(tempDir.path);
  });

  tearDown(() async {
    await Hive.close();
    if (tempDir.existsSync()) {
      tempDir.deleteSync(recursive: true);
    }
  });

  test('MAGV4-01: мигрирует словарные ключи на wordId и сохраняет архивы',
      () async {
    final Box box = await _openProfileBox();
    await _seed(box, <String, Object?>{
      ProfileKeys.schemaVersion: 3,
      ProfileKeys.favorites: <String>['cat', 'house'],
      ProfileKeys.repeats: <String>['dog'],
      ProfileKeys.scout: <String, dynamic>{
        'cat': <String, dynamic>{'n': 2, 'ef': 2.6, 'iv': 3, 'due': 100},
      },
      ProfileKeys.reviewCards: <String, dynamic>{
        'cat': <String, dynamic>{
          'wordId': 'cat',
          'repetitions': 1,
          'intervalDays': 3,
          'easeFactor': 2.6,
          'due': 100,
          'lastReviewed': 97,
        },
      },
      ProfileKeys.reviewQueue: <String>['cat', 'dog'],
    });

    await migrateProfileBox(box);

    expect(_snapshotOf(box)[ProfileKeys.schemaVersion], kProfileSchemaVersion);
    expect(box.get(ProfileKeys.favorites), <String>['1:cat', '1:house']);
    expect(box.get(ProfileKeys.repeats), <String>['1:dog']);
    expect(
      box.get(ProfileKeys.scout),
      <String, dynamic>{
        '1:cat': <String, dynamic>{'n': 2, 'ef': 2.6, 'iv': 3, 'due': 100},
      },
    );
    final Map<String, dynamic> card =
        (box.get(ProfileKeys.reviewCards) as Map).cast<String, dynamic>();
    expect(card.keys, <String>['1:cat']);
    expect((card['1:cat'] as Map)['wordId'], '1:cat');
    expect((card['1:cat'] as Map)['repetitions'], 1);
    expect(box.get(ProfileKeys.reviewQueue), <String>['1:cat', '1:dog']);

    // Архивы исходников сохранены как есть (данные не удаляются молча).
    expect(box.get(kFavoritesV3BackupKey), <String>['cat', 'house']);
    expect(box.get(kRepeatsV3BackupKey), <String>['dog']);
    expect(box.get(kScoutV3BackupKey), isA<Map>());
    expect(box.get(kReviewCardsV3BackupKey), isA<Map>());
    expect(box.get(kReviewQueueV3BackupKey), <String>['cat', 'dog']);
  });

  test('MAGV4-02: идемпотентна — повторный запуск не перезаписывает данные',
      () async {
    final Box box = await _openProfileBox();
    await _seed(box, <String, Object?>{
      ProfileKeys.schemaVersion: 3,
      ProfileKeys.favorites: <String>['cat', 'house'],
      ProfileKeys.repeats: <String>['dog'],
      ProfileKeys.scout: <String, dynamic>{
        'cat': <String, dynamic>{'n': 2, 'ef': 2.6, 'iv': 3, 'due': 100},
      },
      ProfileKeys.reviewCards: <String, dynamic>{
        'cat': <String, dynamic>{'wordId': 'cat', 'intervalDays': 3},
      },
      ProfileKeys.reviewQueue: <String>['cat', 'dog'],
    });

    await migrateProfileBox(box);
    final Map<String, Object?> afterFirst = _snapshotOf(box);
    await migrateProfileBox(box);
    expect(_snapshotOf(box), afterFirst);
  });

  test('MAGV4-03: возобновляемость — архив есть, ключи уже конвертированы; '
      'повторная конвертация не даёт «1:1:cat»', () async {
    final Box box = await _openProfileBox();
    await _seed(box, <String, Object?>{
      // Версия не дописана: прерванная миграция после записи значений.
      ProfileKeys.schemaVersion: 3,
      ProfileKeys.favorites: <String>['1:cat'],
      kFavoritesV3BackupKey: <String>['cat'],
      ProfileKeys.repeats: <String>['1:dog'],
      kRepeatsV3BackupKey: <String>['dog'],
    });

    await migrateProfileBox(box);
    expect(_snapshotOf(box)[ProfileKeys.schemaVersion], kProfileSchemaVersion);
    expect(box.get(ProfileKeys.favorites), <String>['1:cat']);
    expect(box.get(kFavoritesV3BackupKey), <String>['cat']);
    expect(box.get(ProfileKeys.repeats), <String>['1:dog']);
  });

  test('MAGV4-04: ключи без значений не получают архивов', () async {
    final Box box = await _openProfileBox();
    await _seed(box, <String, Object?>{ProfileKeys.schemaVersion: 3});

    await migrateProfileBox(box);
    expect(_snapshotOf(box)[ProfileKeys.schemaVersion], kProfileSchemaVersion);
    expect(box.containsKey(kFavoritesV3BackupKey), isFalse);
    expect(box.containsKey(kRepeatsV3BackupKey), isFalse);
    expect(box.containsKey(kScoutV3BackupKey), isFalse);
    expect(box.containsKey(kReviewCardsV3BackupKey), isFalse);
    expect(box.containsKey(kReviewQueueV3BackupKey), isFalse);
  });

  test('MAGV4-05: повреждённое значение — corruptedWordKeys, данные целы',
      () async {
    final Box box = await _openProfileBox();
    await _seed(box, <String, Object?>{
      ProfileKeys.schemaVersion: 3,
      ProfileKeys.favorites: <dynamic>[42],
    });
    final Map<String, Object?> before = _snapshotOf(box);

    try {
      await migrateProfileBox(box);
      fail('ожидался ProfileMigrationFailure, а миграция прошла успешно');
    } on ProfileMigrationFailure catch (error) {
      expect(error.type, ProfileMigrationFailureType.corruptedWordKeys);
    }
    // Данные не перезаписаны, архив не создан, версия схемы не дописана.
    expect(_snapshotOf(box), before);
  });

  test('MAGV4-06: пустая строка в списке — corruptedWordKeys', () async {
    final Box box = await _openProfileBox();
    await _seed(box, <String, Object?>{
      ProfileKeys.schemaVersion: 3,
      ProfileKeys.repeats: <String>['  '],
    });
    final Map<String, Object?> before = _snapshotOf(box);

    try {
      await migrateProfileBox(box);
      fail('ожидался ProfileMigrationFailure, а миграция прошла успешно');
    } on ProfileMigrationFailure catch (error) {
      expect(error.type, ProfileMigrationFailureType.corruptedWordKeys);
    }
    expect(_snapshotOf(box), before);
  });

  test('MAGV4-07: контракты wordId-функций, на которых построен мост', () {
    expect(isWordIdLike('1:cat'), isTrue);
    expect(isWordIdLike('cat'), isFalse);
    expect(enFromWordId('1:cat'), 'cat');
    expect(enFromWordId('cat'), isNull);
    expect(wordIdFor(1, '  Cat '), '1:cat');
  });
}
