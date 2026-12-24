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
}
