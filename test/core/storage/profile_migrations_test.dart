import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:portals/core/storage/profile_keys.dart';
import 'package:portals/core/storage/profile_migration_failure.dart';
import 'package:portals/core/storage/profile_migrations.dart';
import 'package:portals/core/time/calendar_policy.dart';

/// Подстановка вместо Box с возможностями ТЗ INC-041 (раздел 11):
/// containsKey, счётчик записей, порядок записей, моделирование сбоев
/// записи/чтения, снимок данных. Поле названо [data]: у Hive-бокса уже
/// есть геттер values.
class _MemoryBox extends Fake implements Box {
  _MemoryBox([Map<String, Object?>? initial])
      : data = <String, Object?>{...?initial};

  final Map<String, Object?> data;

  /// Порядок записанных ключей: проверка обязательного порядка записи
  /// (backup → streakLastDay → schemaVersion).
  final List<String> writeOrder = <String>[];

  int writeCount = 0;

  /// Запись с этим номером (с 1) падает до сохранения значения —
  /// моделирование сбоя после конкретной записи.
  int? failOnWriteNumber;

  /// Сбой чтения: containsKey и get выбрасывают исключение.
  bool failOnRead = false;

  @override
  bool containsKey(dynamic key) {
    if (failOnRead) {
      throw StateError('сбой чтения (test stub)');
    }
    return data.containsKey(key);
  }

  @override
  dynamic get(dynamic key, {dynamic defaultValue}) {
    if (failOnRead) {
      throw StateError('сбой чтения (test stub)');
    }
    return data.containsKey(key) ? data[key] : defaultValue;
  }

  @override
  Future<void> put(dynamic key, dynamic value) async {
    writeCount += 1;
    if (failOnWriteNumber != null && writeCount == failOnWriteNumber) {
      throw StateError('сбой записи (test stub)');
    }
    data[key] = value;
    writeOrder.add(key as String);
  }

  Map<String, Object?> snapshotData() => Map<String, Object?>.of(data);
}

const int kUtcDay = 20455;

/// Смещение, при котором локальный день отличается от UTC-дня
/// (западная зона): миграционная конвертация действительно видна.
const Duration kWestOffset = Duration(hours: -10);

final int kLocalDay =
    CalendarPolicy.localDayFromUtcDay(kUtcDay, offset: kWestOffset);

_MemoryBox _v2BoxWithStreak() => _MemoryBox(<String, Object?>{
      ProfileKeys.schemaVersion: 2,
      ProfileKeys.streakCurrent: 3,
      ProfileKeys.streakBest: 5,
      ProfileKeys.streakLastDay: kUtcDay,
      ProfileKeys.xp: 25,
      ProfileKeys.coins: 10,
    });

/// Запускает миграцию, ожидая ProfileMigrationFailure, и возвращает тип.
Future<ProfileMigrationFailureType> _migrateExpectFailure(
  _MemoryBox box, {
  Duration? offset,
}) async {
  try {
    await migrateProfileBox(box, timeZoneOffset: offset);
  } on ProfileMigrationFailure catch (error) {
    return error.type;
  }
  fail('ожидался ProfileMigrationFailure, а миграция прошла успешно');
}

void main() {
  group('версии схемы (M41-01..15)', () {
    test('M41-01: новый пустой профиль — версия установлена в 3', () async {
      final _MemoryBox box = _MemoryBox();
      await migrateProfileBox(box, timeZoneOffset: kWestOffset);
      expect(box.data[ProfileKeys.schemaVersion], kProfileSchemaVersion);
      // На пустом профиле записана только версия: фиктивных дней нет.
      expect(box.writeOrder, <String>[ProfileKeys.schemaVersion]);
    });

    test('M41-02: отсутствует schemaVersion — миграция до 3', () async {
      final _MemoryBox box = _MemoryBox(<String, Object?>{
        ProfileKeys.coins: 42,
      });
      await migrateProfileBox(box, timeZoneOffset: kWestOffset);
      expect(box.data[ProfileKeys.schemaVersion], kProfileSchemaVersion);
      expect(box.data[ProfileKeys.coins], 42);
    });

    test('M41-03: версия 1 — миграция до 3, стрик конвертирован', () async {
      final _MemoryBox box = _MemoryBox(<String, Object?>{
        ProfileKeys.schemaVersion: 1,
        ProfileKeys.streakLastDay: kUtcDay,
        ProfileKeys.xp: 100,
      });
      await migrateProfileBox(box, timeZoneOffset: kWestOffset);
      expect(box.data[ProfileKeys.schemaVersion], kProfileSchemaVersion);
      expect(box.data['streakLastDayUtcBackup'], kUtcDay);
      expect(box.data[ProfileKeys.streakLastDay], kLocalDay);
      expect(box.data[ProfileKeys.xp], 100);
    });

    test('M41-04: версия 2 — миграция до 3', () async {
      final _MemoryBox box = _MemoryBox(<String, Object?>{
        ProfileKeys.schemaVersion: 2,
        ProfileKeys.coins: 7,
      });
      await migrateProfileBox(box, timeZoneOffset: kWestOffset);
      expect(box.data[ProfileKeys.schemaVersion], kProfileSchemaVersion);
      expect(box.data[ProfileKeys.coins], 7);
    });

    test('M41-05: версия 3 — миграция завершается без записей', () async {
      final _MemoryBox box = _MemoryBox(<String, Object?>{
        ProfileKeys.schemaVersion: kProfileSchemaVersion,
        ProfileKeys.streakCurrent: 3,
        ProfileKeys.streakBest: 5,
        ProfileKeys.streakLastDay: 20468,
        ProfileKeys.xp: 50,
      });
      final Map<String, Object?> before = box.snapshotData();
      await migrateProfileBox(box, timeZoneOffset: kWestOffset);
      // schemaVersion не перезаписан, streakLastDay/backup не тронуты.
      expect(box.writeCount, 0);
      expect(box.snapshotData(), before);
    });

    test('M41-06: версия 4 — unsupportedSchemaVersion, без записей', () async {
      final _MemoryBox box = _MemoryBox(<String, Object?>{
        ProfileKeys.schemaVersion: kProfileSchemaVersion + 1,
        ProfileKeys.xp: 42,
      });
      final ProfileMigrationFailureType type = await _migrateExpectFailure(box);
      expect(type, ProfileMigrationFailureType.unsupportedSchemaVersion);
      expect(box.writeCount, 0);
      expect(box.data[ProfileKeys.schemaVersion], kProfileSchemaVersion + 1);
      expect(box.data[ProfileKeys.xp], 42);
    });

    test('M41-07: версия 999 — unsupportedSchemaVersion', () async {
      final _MemoryBox box = _MemoryBox(<String, Object?>{
        ProfileKeys.schemaVersion: 999,
      });
      final ProfileMigrationFailureType type = await _migrateExpectFailure(box);
      expect(type, ProfileMigrationFailureType.unsupportedSchemaVersion);
      expect(box.writeCount, 0);
    });

    test('M41-08: версия-строка — corruptedSchemaVersion', () async {
      final _MemoryBox box = _MemoryBox(<String, Object?>{
        ProfileKeys.schemaVersion: '3',
        ProfileKeys.xp: 5,
      });
      final ProfileMigrationFailureType type = await _migrateExpectFailure(box);
      expect(type, ProfileMigrationFailureType.corruptedSchemaVersion);
      expect(box.writeCount, 0);
      expect(box.data[ProfileKeys.xp], 5);
    });

    test('M41-09: сохранённый null — corruptedSchemaVersion', () async {
      // Сохранённый null должен отличаться от отсутствующего ключа:
      // containsKey вернёт true, значение — не int.
      final _MemoryBox box = _MemoryBox(<String, Object?>{
        ProfileKeys.schemaVersion: null,
        ProfileKeys.xp: 5,
      });
      final ProfileMigrationFailureType type = await _migrateExpectFailure(box);
      expect(type, ProfileMigrationFailureType.corruptedSchemaVersion);
      expect(box.writeCount, 0);
      expect(box.data[ProfileKeys.xp], 5);
    });

    test('M41-10: отрицательная версия — corruptedSchemaVersion', () async {
      final _MemoryBox box = _MemoryBox(<String, Object?>{
        ProfileKeys.schemaVersion: -2,
      });
      final ProfileMigrationFailureType type = await _migrateExpectFailure(box);
      expect(type, ProfileMigrationFailureType.corruptedSchemaVersion);
      expect(box.writeCount, 0);
    });

    test('M41-11: версия 0 — corruptedSchemaVersion', () async {
      final _MemoryBox box = _MemoryBox(<String, Object?>{
        ProfileKeys.schemaVersion: 0,
      });
      final ProfileMigrationFailureType type = await _migrateExpectFailure(box);
      expect(type, ProfileMigrationFailureType.corruptedSchemaVersion);
      expect(box.writeCount, 0);
    });

    test('M41-12: double (включая 2.0) — corruptedSchemaVersion', () async {
      final _MemoryBox box = _MemoryBox(<String, Object?>{
        ProfileKeys.schemaVersion: 2.0,
      });
      final ProfileMigrationFailureType type = await _migrateExpectFailure(box);
      expect(type, ProfileMigrationFailureType.corruptedSchemaVersion);
      expect(box.writeCount, 0);
    });

    test('M41-13: NaN — corruptedSchemaVersion', () async {
      final _MemoryBox box = _MemoryBox(<String, Object?>{
        ProfileKeys.schemaVersion: double.nan,
      });
      final ProfileMigrationFailureType type = await _migrateExpectFailure(box);
      expect(type, ProfileMigrationFailureType.corruptedSchemaVersion);
      expect(box.writeCount, 0);
    });

    test('M41-14: Infinity — corruptedSchemaVersion', () async {
      final _MemoryBox box = _MemoryBox(<String, Object?>{
        ProfileKeys.schemaVersion: double.infinity,
      });
      final ProfileMigrationFailureType type = await _migrateExpectFailure(box);
      expect(type, ProfileMigrationFailureType.corruptedSchemaVersion);
      expect(box.writeCount, 0);
    });

    test('M41-15: bool — corruptedSchemaVersion', () async {
      final _MemoryBox box = _MemoryBox(<String, Object?>{
        ProfileKeys.schemaVersion: true,
      });
      final ProfileMigrationFailureType type = await _migrateExpectFailure(box);
      expect(type, ProfileMigrationFailureType.corruptedSchemaVersion);
      expect(box.writeCount, 0);
    });
  });

  group('миграция стрика (M41-16..24)', () {
    test('M41-16: стрик отсутствует — фиктивный день не создаётся', () async {
      final _MemoryBox box = _MemoryBox(<String, Object?>{
        ProfileKeys.schemaVersion: 2,
        ProfileKeys.streakCurrent: 0,
        ProfileKeys.streakBest: 0,
      });
      await migrateProfileBox(box, timeZoneOffset: kWestOffset);
      // Только версия: нет backup и нет записи streakLastDay = 0.
      expect(box.writeOrder, <String>[ProfileKeys.schemaVersion]);
      expect(box.data.containsKey('streakLastDayUtcBackup'), isFalse);
      expect(box.data.containsKey(ProfileKeys.streakLastDay), isFalse);
      expect(box.data[ProfileKeys.schemaVersion], kProfileSchemaVersion);
    });

    test('M41-17: валидный UTC-день — корректный локальный день', () async {
      // Западная зона: локальный день отличается от UTC-дня.
      final _MemoryBox west = _v2BoxWithStreak();
      await migrateProfileBox(west, timeZoneOffset: kWestOffset);
      expect(west.data[ProfileKeys.streakLastDay], kLocalDay);
      expect(kLocalDay, kUtcDay - 1);

      // Самарская зона (+04:00): день сохраняется.
      final _MemoryBox samara = _v2BoxWithStreak();
      await migrateProfileBox(samara, timeZoneOffset: const Duration(hours: 4));
      expect(samara.data[ProfileKeys.streakLastDay], kUtcDay);
      expect(samara.data['streakLastDayUtcBackup'], kUtcDay);
    });

    test('M41-18: backup отсутствует — backup создаётся', () async {
      final _MemoryBox box = _v2BoxWithStreak();
      await migrateProfileBox(box, timeZoneOffset: kWestOffset);
      expect(box.data['streakLastDayUtcBackup'], kUtcDay);
    });

    test('M41-19: backup существует — backup не перезаписывается', () async {
      final _MemoryBox box = _v2BoxWithStreak();
      const int existingBackup = 20440;
      box.data['streakLastDayUtcBackup'] = existingBackup;
      await migrateProfileBox(box, timeZoneOffset: kWestOffset);
      // Источник истины — существующий backup.
      expect(box.data['streakLastDayUtcBackup'], existingBackup);
      expect(
        box.data[ProfileKeys.streakLastDay],
        CalendarPolicy.localDayFromUtcDay(existingBackup, offset: kWestOffset),
      );
      // Записи backup не было: порядок — streakLastDay, затем версия.
      expect(box.writeOrder, <String>[
        ProfileKeys.streakLastDay,
        ProfileKeys.schemaVersion,
      ]);
    });

    test('M41-20: backup повреждён — контролируемая ошибка, без записей',
        () async {
      // Каждый случай проверяется явно (параметризация через список).
      const List<Object?> corruptValues = <Object?>[
        'x', // строка
        0, // ноль — не может быть днём backup
        -5, // отрицательное
        2.5, // double
        double.nan,
        double.infinity,
      ];
      for (final Object? value in corruptValues) {
        final _MemoryBox box = _v2BoxWithStreak();
        box.data['streakLastDayUtcBackup'] = value;
        final ProfileMigrationFailureType type = await _migrateExpectFailure(box);
        expect(type, ProfileMigrationFailureType.corruptedStreakBackup,
            reason: 'значение: $value');
        // Повреждение не стирается и не перезаписывается.
        expect(box.writeCount, 0, reason: 'значение: $value');
        expect(box.data['streakLastDayUtcBackup'], value, reason: 'значение: $value');
        expect(
          box.data[ProfileKeys.schemaVersion],
          2,
          reason: 'значение: $value',
        );
      }
    });

    test('M41-21: streakLastDay повреждён — контролируемая ошибка, без записей',
        () async {
      const List<Object?> corruptValues = <Object?>[
        'x',
        -7,
        2.5,
        double.nan,
        double.infinity,
        true,
      ];
      for (final Object? value in corruptValues) {
        final _MemoryBox box = _v2BoxWithStreak();
        box.data[ProfileKeys.streakLastDay] = value;
        final ProfileMigrationFailureType type = await _migrateExpectFailure(box);
        expect(type, ProfileMigrationFailureType.corruptedStreakDay,
            reason: 'значение: $value');
        expect(box.writeCount, 0, reason: 'значение: $value');
        expect(box.data.containsKey('streakLastDayUtcBackup'), isFalse,
            reason: 'значение: $value');
      }
    });

    test('M41-22: повторный запуск — результат не меняется', () async {
      final _MemoryBox box = _v2BoxWithStreak();
      await migrateProfileBox(box, timeZoneOffset: kWestOffset);
      final Map<String, Object?> afterFirst = box.snapshotData();
      await migrateProfileBox(box, timeZoneOffset: kWestOffset);
      // Профиль уже v3: ни одной записи, данные идентичны.
      expect(box.writeCount, 3);
      expect(box.snapshotData(), afterFirst);
    });

    test('M41-23: streakCurrent сохраняется', () async {
      final _MemoryBox box = _v2BoxWithStreak();
      await migrateProfileBox(box, timeZoneOffset: kWestOffset);
      expect(box.data[ProfileKeys.streakCurrent], 3);
    });

    test('M41-24: streakBest сохраняется', () async {
      final _MemoryBox box = _v2BoxWithStreak();
      await migrateProfileBox(box, timeZoneOffset: kWestOffset);
      expect(box.data[ProfileKeys.streakBest], 5);
    });
  });

  group('прерывание (M41-25..30)', () {
    test('M41-25: сбой до записи backup — повторная миграция безопасна',
        () async {
      final _MemoryBox box = _v2BoxWithStreak();
      box.failOnWriteNumber = 1;
      final ProfileMigrationFailureType type = await _migrateExpectFailure(box);
      expect(type, ProfileMigrationFailureType.storageWrite);
      // Данные не изменены: нет ни backup, ни локального дня, ни версии.
      expect(box.data.containsKey('streakLastDayUtcBackup'), isFalse);
      expect(box.data[ProfileKeys.streakLastDay], kUtcDay);
      expect(box.data.containsKey(ProfileKeys.schemaVersion), isTrue);
      expect(box.data[ProfileKeys.schemaVersion], 2);

      // Повторный запуск без сбоя: миграция от исходного UTC-дня.
      // failOnWriteNumber — абсолютный счётчик записей бокса, а не на прогон:
      // перед повтором сбрасываем, иначе повтор снова упадёт на записи.
      box.failOnWriteNumber = null;
      await migrateProfileBox(box, timeZoneOffset: kWestOffset);
      expect(box.data[ProfileKeys.schemaVersion], kProfileSchemaVersion);
      expect(box.data['streakLastDayUtcBackup'], kUtcDay);
      expect(box.data[ProfileKeys.streakLastDay], kLocalDay);
    });

    test('M41-26: сбой после записи backup — используется исходный backup',
        () async {
      final _MemoryBox box = _v2BoxWithStreak();
      box.failOnWriteNumber = 2; // backup записан, streakLastDay — нет
      final ProfileMigrationFailureType type = await _migrateExpectFailure(box);
      expect(type, ProfileMigrationFailureType.storageWrite);
      expect(box.data['streakLastDayUtcBackup'], kUtcDay);
      expect(box.data[ProfileKeys.streakLastDay], kUtcDay); // ещё UTC
      expect(box.data.containsKey(ProfileKeys.schemaVersion), isTrue);
      expect(box.data[ProfileKeys.schemaVersion], 2);

      // Повторный запуск: источник истины — backup, не «уже локальный» день.
      box.failOnWriteNumber = null;
      await migrateProfileBox(box, timeZoneOffset: kWestOffset);
      expect(box.data[ProfileKeys.schemaVersion], kProfileSchemaVersion);
      expect(box.data['streakLastDayUtcBackup'], kUtcDay);
      expect(box.data[ProfileKeys.streakLastDay], kLocalDay);
      // Переписывать backup не нужно: в повторе записаны только
      // streakLastDay и версия.
      expect(box.writeOrder, <String>[
        'streakLastDayUtcBackup',
        ProfileKeys.streakLastDay,
        ProfileKeys.schemaVersion,
      ]);
    });

    test('M41-27: сбой после записи streakLastDay — повторной конвертации нет',
        () async {
      final _MemoryBox box = _v2BoxWithStreak();
      box.failOnWriteNumber = 3; // backup и локальный день записаны, версия нет
      // Первый прогон тоже с kWestOffset: без явного offset на CI-раннере
      // (таймзона UTC) локальный день совпал бы с UTC-днём и ожидание
      // kLocalDay было бы ложным.
      final ProfileMigrationFailureType type =
          await _migrateExpectFailure(box, offset: kWestOffset);
      expect(type, ProfileMigrationFailureType.storageWrite);
      expect(box.data['streakLastDayUtcBackup'], kUtcDay);
      expect(box.data[ProfileKeys.streakLastDay], kLocalDay);
      expect(box.data[ProfileKeys.schemaVersion], 2);

      // Повторный запуск: локальный день не конвертируется повторно.
      box.failOnWriteNumber = null;
      await migrateProfileBox(box, timeZoneOffset: kWestOffset);
      expect(box.data[ProfileKeys.schemaVersion], kProfileSchemaVersion);
      expect(box.data['streakLastDayUtcBackup'], kUtcDay);
      expect(box.data[ProfileKeys.streakLastDay], kLocalDay);
    });

    test('M41-28: сбой до записи версии — миграция возобновляется', () async {
      final _MemoryBox box = _MemoryBox(<String, Object?>{
        ProfileKeys.schemaVersion: 2,
        ProfileKeys.coins: 9,
      });
      box.failOnWriteNumber = 1;
      final ProfileMigrationFailureType type = await _migrateExpectFailure(box);
      expect(type, ProfileMigrationFailureType.storageWrite);
      expect(box.data.containsKey(ProfileKeys.schemaVersion), isTrue);
      expect(box.data[ProfileKeys.schemaVersion], 2);

      await migrateProfileBox(box, timeZoneOffset: kWestOffset);
      expect(box.data[ProfileKeys.schemaVersion], kProfileSchemaVersion);
      expect(box.data[ProfileKeys.coins], 9);
    });

    test('M41-29: сбой записи Hive — storageWrite', () async {
      final _MemoryBox box = _v2BoxWithStreak();
      box.failOnWriteNumber = 1;
      final ProfileMigrationFailureType type = await _migrateExpectFailure(box);
      expect(type, ProfileMigrationFailureType.storageWrite);
    });

    test('M41-30: сбой чтения Hive — storageRead', () async {
      final _MemoryBox box = _v2BoxWithStreak();
      box.failOnRead = true;
      final ProfileMigrationFailureType type = await _migrateExpectFailure(box);
      expect(type, ProfileMigrationFailureType.storageRead);
      // Данные не изменены.
      expect(box.writeCount, 0);
    });
  });

  group('сохранность данных (M41-31..38)', () {
    _MemoryBox boxWithManyKeys() {
      final _MemoryBox box = _MemoryBox(<String, Object?>{
        ProfileKeys.schemaVersion: 2,
        ProfileKeys.xp: 320,
        ProfileKeys.coins: 87,
        ProfileKeys.completedLessonIds: <String>['lesson_001', 'lesson_002'],
        ProfileKeys.processedRewardEvents: <String>['event_001'],
        ProfileKeys.streakCurrent: 3,
        ProfileKeys.streakBest: 5,
        ProfileKeys.streakLastDay: kUtcDay,
        'customFutureKey': <String, Object?>{'enabled': true},
      });
      box.data[ProfileKeys.gameProgressSnapshot] = <String, Object?>{
        'schemaVersion': 1,
        'xp': 320,
        'coins': 87,
        'completedLessonIds': <String>['lesson_001', 'lesson_002'],
        'processedRewardEvents': <String>['event_001'],
        'dailyGoal': <String, Object?>{
          'dayKey': 20455,
          'target': 3,
          'lessonIds': <String>['lesson_001'],
        },
      };
      return box;
    }

    test('M41-31: XP не изменяется', () async {
      final _MemoryBox box = boxWithManyKeys();
      await migrateProfileBox(box, timeZoneOffset: kWestOffset);
      expect(box.data[ProfileKeys.xp], 320);
    });

    test('M41-32: монеты не изменяются', () async {
      final _MemoryBox box = boxWithManyKeys();
      await migrateProfileBox(box, timeZoneOffset: kWestOffset);
      expect(box.data[ProfileKeys.coins], 87);
    });

    test('M41-33: завершённые уроки не изменяются', () async {
      final _MemoryBox box = boxWithManyKeys();
      await migrateProfileBox(box, timeZoneOffset: kWestOffset);
      expect(
        box.data[ProfileKeys.completedLessonIds],
        <String>['lesson_001', 'lesson_002'],
      );
    });

    test('M41-34: события наград не изменяются', () async {
      final _MemoryBox box = boxWithManyKeys();
      await migrateProfileBox(box, timeZoneOffset: kWestOffset);
      expect(
        box.data[ProfileKeys.processedRewardEvents],
        <String>['event_001'],
      );
    });

    test('M41-35: неизвестные ключи не изменяются', () async {
      final _MemoryBox box = boxWithManyKeys();
      await migrateProfileBox(box, timeZoneOffset: kWestOffset);
      expect(
        box.data['customFutureKey'],
        <String, Object?>{'enabled': true},
      );
    });

    test('M41-36: snapshot INC-040 не изменяется', () async {
      final _MemoryBox box = boxWithManyKeys();
      await migrateProfileBox(box, timeZoneOffset: kWestOffset);
      final Object? snapshot = box.data[ProfileKeys.gameProgressSnapshot];
      expect(snapshot, isA<Map<String, Object?>>());
      final Map<String, Object?> map = snapshot! as Map<String, Object?>;
      expect(map['schemaVersion'], 1);
      expect(map['xp'], 320);
      expect(map['dailyGoal'], isA<Map<String, Object?>>());
    });

    test('M41-37: будущая версия — никаких записей вообще', () async {
      final _MemoryBox box = boxWithManyKeys();
      box.data[ProfileKeys.schemaVersion] = kProfileSchemaVersion + 1;
      final Map<String, Object?> before = box.snapshotData();
      final ProfileMigrationFailureType type = await _migrateExpectFailure(box);
      expect(type, ProfileMigrationFailureType.unsupportedSchemaVersion);
      expect(box.writeCount, 0);
      expect(box.snapshotData(), before);
    });

    test('M41-38: ошибка миграции при старте — профиль не сбрасывается',
        () async {
      final _MemoryBox box = _MemoryBox(<String, Object?>{
        ProfileKeys.schemaVersion: 'oops',
        ProfileKeys.xp: 77,
      });
      final ProfileMigrationFailureType type = await _migrateExpectFailure(box);
      expect(type, ProfileMigrationFailureType.corruptedSchemaVersion);
      // Профиль не сброшен и не заменён пустым.
      expect(box.data[ProfileKeys.xp], 77);
      expect(box.data[ProfileKeys.schemaVersion], 'oops');
      // Повтор не предлагается для повреждения данных.
      expect(
        const ProfileMigrationFailure(
          type: ProfileMigrationFailureType.corruptedSchemaVersion,
          message: 'тест',
        ).canRetry,
        isFalse,
      );
    });
  });

  group('обязательный порядок записи', () {
    test('v2 → v3: backup, затем streakLastDay, затем версия', () async {
      final _MemoryBox box = _v2BoxWithStreak();
      await migrateProfileBox(box, timeZoneOffset: kWestOffset);
      expect(box.writeOrder, <String>[
        'streakLastDayUtcBackup',
        ProfileKeys.streakLastDay,
        ProfileKeys.schemaVersion,
      ]);
    });

    test('пустой профиль: записана только версия', () async {
      final _MemoryBox box = _MemoryBox();
      await migrateProfileBox(box);
      expect(box.writeOrder, <String>[ProfileKeys.schemaVersion]);
    });
  });
}
