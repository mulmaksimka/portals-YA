// Тесты репозитория игрового прогресса (файл №26 патча второго
// асистента).
//
// Адаптация под проект: package:portals, HiveProfileStore, xp-имена,
// dayKey — int через CalendarPolicy. Добавлен тест миграции со старых
// ключей (правила миграции из примечания к №25).

import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:portals/core/game/game_failure.dart';
import 'package:portals/core/game/game_progress_repository.dart';
import 'package:portals/core/game/reward_service.dart';
import 'package:portals/core/storage/profile_keys.dart';
import 'package:portals/core/storage/profile_store.dart';
import 'package:portals/core/time/calendar_policy.dart';

void main() {
  late Directory temporaryDirectory;
  late Box<dynamic> box;
  late ProfileStore profileStore;
  late GameProgressRepository repository;

  const String boxName = 'test_game_progress_repository';

  Future<void> openStorage() async {
    box = await Hive.openBox<dynamic>(
      boxName,
      path: temporaryDirectory.path,
    );

    profileStore = HiveProfileStore(box);

    repository = GameProgressRepository(
      profileStore,
      clock: () => DateTime.utc(2026, 1, 15, 12),
    );
  }

  setUp(() async {
    temporaryDirectory = await Directory.systemTemp.createTemp(
      'portals_game_progress_test_',
    );
    await openStorage();
  });

  tearDown(() async {
    if (box.isOpen) {
      await box.close();
    }

    if (await temporaryDirectory.exists()) {
      await temporaryDirectory.delete(recursive: true);
    }
  });

  test('первое завершение сохраняет прогресс и награду', () async {
    final snapshot = await repository.completeLesson(
      lessonId: 'lesson_001',
      xpReward: 25,
      coinsReward: 10,
    );

    expect(snapshot.xp, 25);
    expect(snapshot.coins, 10);
    expect(snapshot.completedLessonIds, contains('lesson_001'));
    expect(snapshot.completedLessons, 1);
    expect(snapshot.dailyGoal.lessonIds, contains('lesson_001'));
  });

  test('повторное завершение урока не выдаёт награду повторно', () async {
    await repository.completeLesson(
      lessonId: 'lesson_001',
      xpReward: 25,
      coinsReward: 10,
    );

    final snapshot = await repository.completeLesson(
      lessonId: 'lesson_001',
      xpReward: 25,
      coinsReward: 10,
    );

    expect(snapshot.xp, 25);
    expect(snapshot.coins, 10);
    expect(snapshot.completedLessons, 1);
  });

  test('операции одного экземпляра выполняются последовательно', () async {
    await Future.wait(
      List<Future<void>>.generate(20, (int index) async {
        await repository.completeLesson(
          lessonId: 'lesson_$index',
          xpReward: 1,
          coinsReward: 1,
        );
      }),
    );

    final snapshot = await repository.load();

    expect(snapshot.completedLessons, 20);
    expect(snapshot.xp, 20);
    expect(snapshot.coins, 20);
  });

  test('повторное событие награды не начисляется', () async {
    await repository.grantReward(
      eventId: 'daily:2026-01-15',
      xp: 20,
      coins: 5,
    );

    final snapshot = await repository.grantReward(
      eventId: 'daily:2026-01-15',
      xp: 20,
      coins: 5,
    );

    expect(snapshot.xp, 20);
    expect(snapshot.coins, 5);
    expect(
      snapshot.processedRewardEvents,
      contains('daily:2026-01-15'),
    );
  });

  test('пустой ID урока отклоняется', () async {
    await expectLater(
      repository.completeLesson(
        lessonId: ' ',
        xpReward: 10,
        coinsReward: 2,
      ),
      throwsArgumentError,
    );
  });

  test('отрицательная награда отклоняется', () async {
    await expectLater(
      repository.completeLesson(
        lessonId: 'lesson_001',
        xpReward: -1,
        coinsReward: 2,
      ),
      throwsArgumentError,
    );
  });

  test('данные переживают повторное открытие Hive', () async {
    await repository.completeLesson(
      lessonId: 'lesson_001',
      xpReward: 25,
      coinsReward: 10,
    );

    await box.close();
    await openStorage();

    final snapshot = await repository.load();

    expect(snapshot.xp, 25);
    expect(snapshot.coins, 10);
    expect(snapshot.completedLessonIds, contains('lesson_001'));
  });

  test('повреждённый новый снимок не затирается пустым', () async {
    await profileStore.setRawValue(
      GameProgressRepository.storageKey,
      <String, Object?>{
        'xp': 'not-a-number',
      },
    );

    await expectLater(
      repository.load(),
      throwsA(
        isA<GameFailure>().having(
          (failure) => failure.type,
          'type',
          GameFailureType.corruptedProgress,
        ),
      ),
    );
  });

  test('ежедневная цель сбрасывается при переходе UTC-дня', () async {
    await repository.recordDailyGoalLesson(
      lessonId: 'lesson_001',
      at: DateTime.utc(2026, 1, 15, 23, 59),
    );

    final snapshot = await repository.recordDailyGoalLesson(
      lessonId: 'lesson_002',
      at: DateTime.utc(2026, 1, 16, 0, 1),
    );

    expect(
      snapshot.dailyGoal.dayKey,
      CalendarPolicy.reviewDay(DateTime.utc(2026, 1, 16, 0, 1)),
    );
    expect(snapshot.dailyGoal.completed, 1);
    expect(snapshot.dailyGoal.lessonIds, contains('lesson_002'));
    expect(snapshot.dailyGoal.lessonIds, isNot(contains('lesson_001')));
  });

  test('миграция собирает снимок из старых ключей и сохраняет их', () async {
    // Готовим профиль в «старом» формате: отдельные ключи, снимка нет.
    await profileStore.setRawValue(ProfileKeys.xp, 100);
    await profileStore.setRawValue(ProfileKeys.coins, 50);
    await profileStore.setRawValue(ProfileKeys.completedLessonIds,
        <String>['old_lesson_1', 'old_lesson_2']);
    await profileStore.setRawValue(ProfileKeys.processedRewardEvents,
        <String>['lesson:old_lesson_1:first-completion']);

    final snapshot = await repository.load();

    expect(snapshot.xp, 100);
    expect(snapshot.coins, 50);
    expect(snapshot.completedLessonIds, containsAll(<String>[
      'old_lesson_1',
      'old_lesson_2',
    ]));
    expect(
      snapshot.processedRewardEvents,
      contains('lesson:old_lesson_1:first-completion'),
    );

    // Старые ключи не удаляются при миграции.
    expect(profileStore.rawValue(ProfileKeys.completedLessonIds),
        isNotNull);
    expect(profileStore.rawValue(ProfileKeys.processedRewardEvents),
        isNotNull);
    expect(profileStore.rawValue(ProfileKeys.xp), 100);

    // Снимок сохранён под новым ключом.
    expect(profileStore.rawValue(GameProgressRepository.storageKey),
        isNotNull);

    // Повторная миграция не дублирует данные: продолжаем работу
    // с уже сохранённым снимком.
    final updated = await repository.completeLesson(
      lessonId: 'old_lesson_1',
      xpReward: 25,
      coinsReward: 10,
    );

    // old_lesson_1 уже завершён — награда не начисляется.
    expect(updated.xp, 100);
    expect(updated.completedLessons, 2);
  });
  group('INC-040: версионирование снимка', () {
    Map<String, Object?> historicalSnapshotMap({
      int xp = 100,
      int coins = 50,
    }) {
      return <String, Object?>{
        'xp': xp,
        'coins': coins,
        'completedLessonIds': <String>['lesson_001'],
        'processedRewardEvents': <String>[
          'lesson:lesson_001:first-completion',
        ],
        'dailyGoal': <String, Object?>{
          'dayKey':
              CalendarPolicy.reviewDay(DateTime.utc(2026, 1, 15, 12)),
          'target': 3,
          'lessonIds': <String>['lesson_001'],
        },
        'updatedAt': '2026-01-15T12:00:00.000Z',
      };
    }

    test('R40-01: чтение исторического снимка не подменяет его legacy-данными',
        () async {
      await profileStore.setRawValue(ProfileKeys.xp, 999);
      await profileStore.setRawValue(ProfileKeys.coins, 999);
      await profileStore.setRawValue(
        GameProgressRepository.storageKey,
        historicalSnapshotMap(),
      );

      final snapshot = await repository.load();

      expect(snapshot.xp, 100);
      expect(snapshot.coins, 50);
    });

    test('R40-02: простое чтение исторического снимка не записывает версию',
        () async {
      final Map<String, Object?> historical = historicalSnapshotMap();

      await profileStore.setRawValue(
        GameProgressRepository.storageKey,
        historical,
      );

      await repository.load();

      final Object? raw = profileStore.rawValue(
        GameProgressRepository.storageKey,
      );

      expect(raw, isA<Map>());
      expect((raw as Map).containsKey('schemaVersion'), isFalse);
      expect(raw, equals(historical));
    });

    test('R40-03: изменяющая операция записывает v1 с прогрессом и расширениями',
        () async {
      final Map<String, Object?> historical = historicalSnapshotMap()
        ..['futureFeature'] = <String, Object?>{'enabled': true};

      await profileStore.setRawValue(
        GameProgressRepository.storageKey,
        historical,
      );

      await repository.load();

      final snapshot = await repository.grantReward(
        eventId: 'daily:2026-01-15',
        xp: 20,
        coins: 5,
      );

      expect(snapshot.xp, 120);
      expect(snapshot.coins, 55);

      final Object? raw = profileStore.rawValue(
        GameProgressRepository.storageKey,
      );

      expect(raw, isA<Map>());
      final Map rawMap = raw as Map;
      expect(rawMap['schemaVersion'], 1);
      expect(rawMap['xp'], 120);
      expect(rawMap['coins'], 55);
      expect(rawMap['completedLessonIds'], <String>['lesson_001']);
      expect(
        rawMap['processedRewardEvents'],
        containsAll(<String>[
          'lesson:lesson_001:first-completion',
          'daily:2026-01-15',
        ]),
      );
      expect(
        rawMap['futureFeature'],
        <String, Object?>{'enabled': true},
      );
      final Map goal = rawMap['dailyGoal'] as Map;
      expect(goal['dayKey'], isA<int>());
      expect(goal['target'], 3);
      expect(goal['lessonIds'], <String>['lesson_001']);
    });

    test('R40-04: будущая схема отклоняется, данные не изменяются', () async {
      await profileStore.setRawValue(ProfileKeys.xp, 999);
      await profileStore.setRawValue(ProfileKeys.coins, 999);

      final Map<String, Object?> future = historicalSnapshotMap()
        ..['schemaVersion'] = 2;

      await profileStore.setRawValue(
        GameProgressRepository.storageKey,
        future,
      );

      await expectLater(
        repository.load(),
        throwsA(
          isA<GameFailure>().having(
            (failure) => failure.type,
            'type',
            GameFailureType.unsupportedSchema,
          ),
        ),
      );

      // Карта снимка и legacy-ключи остаются неизменными.
      final Object? raw = profileStore.rawValue(
        GameProgressRepository.storageKey,
      );

      expect(raw, isA<Map>());
      expect((raw as Map)['schemaVersion'], 2);
      expect(profileStore.rawValue(ProfileKeys.xp), 999);
      expect(profileStore.rawValue(ProfileKeys.coins), 999);
    });

    test('INC-040: повреждённый снимок не заменяется legacy-снимком и не записывается',
        () async {
      await profileStore.setRawValue(ProfileKeys.xp, 999);
      await profileStore.setRawValue(ProfileKeys.coins, 999);
      await profileStore.setRawValue(
        ProfileKeys.completedLessonIds,
        <String>['legacy_lesson'],
      );

      final Map<String, Object?> corrupted = historicalSnapshotMap()
        ..['futureFeature'] = <String, Object?>{'enabled': true}
        ..['xp'] = 'not-a-number';

      await profileStore.setRawValue(
        GameProgressRepository.storageKey,
        corrupted,
      );

      await expectLater(
        repository.load(),
        throwsA(
          isA<GameFailure>().having(
            (failure) => failure.type,
            'type',
            GameFailureType.corruptedProgress,
          ),
        ),
      );

      await expectLater(
        repository.grantReward(
          eventId: 'daily:2026-01-15',
          xp: 20,
          coins: 5,
        ),
        throwsA(
          isA<GameFailure>().having(
            (failure) => failure.type,
            'type',
            GameFailureType.corruptedProgress,
          ),
        ),
      );

      // Повреждённый снимок не был перезаписан.
      final Object? raw = profileStore.rawValue(
        GameProgressRepository.storageKey,
      );

      expect(raw, equals(corrupted));
      expect(profileStore.rawValue(ProfileKeys.xp), 999);
      expect(
        profileStore.rawValue(ProfileKeys.completedLessonIds),
        <String>['legacy_lesson'],
      );
    });

    test('INC-040: повторное завершение завершённого урока не пишет снимок',
        () async {
      final Map<String, Object?> historical = historicalSnapshotMap();

      await profileStore.setRawValue(
        GameProgressRepository.storageKey,
        historical,
      );

      final snapshot = await repository.completeLesson(
        lessonId: 'lesson_001',
        xpReward: 25,
        coinsReward: 10,
      );

      expect(snapshot.xp, 100);

      // Карта осталась без версии: записи не было.
      final Object? raw = profileStore.rawValue(
        GameProgressRepository.storageKey,
      );

      expect((raw as Map).containsKey('schemaVersion'), isFalse);
    });

    test('INC-040: отсутствующий снимок при legacy-миграции сохраняется как v1',
        () async {
      await profileStore.setRawValue(ProfileKeys.xp, 100);
      await profileStore.setRawValue(ProfileKeys.coins, 50);
      await profileStore.setRawValue(
        ProfileKeys.completedLessonIds,
        <String>['old_lesson_1'],
      );

      final snapshot = await repository.load();

      expect(snapshot.xp, 100);

      final Object? raw = profileStore.rawValue(
        GameProgressRepository.storageKey,
      );

      expect(raw, isA<Map>());
      expect((raw as Map)['schemaVersion'], 1);
    });
  });

  group('INC-042: снимок и легаси-реестр наград (M42-27/M42-30)', () {
    test('выдача через RewardService не трогает снимок; реестры не '
        'объединяются автоматически', () async {
      // Событие A живёт в реестре снимка (ядро), событие B — в легаси-
      // реестре (авторитетный, R42-05). Объединение запрещено: снимок
      // не читается выдачей наград и не заменяет легаси-реестр.
      await repository.grantReward(
        eventId: 'snapshot:A',
        xp: 5,
        coins: 0,
      );
      await profileStore.setRawValue(
        ProfileKeys.processedRewardEvents,
        <String>['legacy:B'],
      );

      final Object? rawBefore = profileStore.rawValue(
        GameProgressRepository.storageKey,
      );

      final RewardService service = RewardService(profileStore);

      // Событие из снимка, но не из легаси-реестра, применяется заново —
      // это документированная политика текущей архитектуры (R42-06):
      // легаси-реестр единственный источник для выдачи. Предотвращение
      // повторной выдачи при будущей миграции на снимок — явное
      // объединение реестров в самой миграции (INC-045).
      final RewardResult resultA = await service.grant(
        eventId: 'snapshot:A',
        reward: const Reward(xp: 5, coins: 0),
      );
      expect(resultA.status, RewardGrantStatus.applied);

      final RewardResult resultB = await service.grant(
        eventId: 'legacy:B',
        reward: const Reward(xp: 3, coins: 0),
      );
      expect(resultB.status, RewardGrantStatus.alreadyProcessed);

      // Легаси-реестр вырос ровно на один ID, снимок не изменён.
      expect(
        profileStore.rawValue(ProfileKeys.processedRewardEvents),
        containsAll(<String>['legacy:B', 'snapshot:A']),
      );
      expect(
        profileStore.rawValue(GameProgressRepository.storageKey),
        rawBefore,
      );
    });
  });
}
