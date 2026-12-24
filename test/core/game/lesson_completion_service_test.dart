// Тесты завершения уроков (файл №18 патча второго асистента).
//
// Адаптация под проект: package:portals, реальное хранилище —
// HiveProfileStore над Hive-боксом во временной директории (как в
// патче), опыт называется xp, счётчик завершённых уроков вычисляется
// из списка ID (отдельного геттера completedLessons нет).

import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:portals/core/game/lesson_completion_service.dart';
import 'package:portals/core/game/reward_config.dart';
import 'package:portals/core/game/reward_service.dart';
import 'package:portals/core/storage/profile_keys.dart';
import 'package:portals/core/storage/profile_store.dart';

void main() {
  late Directory temporaryDirectory;
  late Box<dynamic> box;
  late ProfileStore profileStore;
  late RewardService rewardService;
  late LessonCompletionService lessonService;

  const String boxName = 'test_lesson_completion';

  Future<void> openStorage() async {
    box = await Hive.openBox<dynamic>(
      boxName,
      path: temporaryDirectory.path,
    );

    profileStore = HiveProfileStore(box);
    rewardService = RewardService(profileStore);
    lessonService = LessonCompletionService(
      profileStore: profileStore,
      rewardService: rewardService,
    );
  }

  /// Счётчик завершённых уроков из списка ID (источник истины).
  int completedCount() {
    final Object? raw =
        profileStore.rawValue(ProfileKeys.completedLessonIds);

    if (raw is! Iterable) return 0;

    return raw.whereType<String>().length;
  }

  setUp(() async {
    temporaryDirectory = await Directory.systemTemp
        .createTemp('portals_lesson_test_');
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

  group('LessonCompletionService', () {
    test('Первое прохождение выдаёт награду', () async {
      final result = await lessonService.complete(
        'a1_lesson_001',
      );

      final reward = RewardConfig.lessonReward(
        firstCompletion: true,
      );

      expect(result.wasAlreadyCompleted, isFalse);
      expect(result.rewardResult.wasApplied, isTrue);
      expect(result.completedLessonCount, 1);

      expect(completedCount(), 1);
      expect(profileStore.xp, reward.xp);
      expect(profileStore.coins, reward.coins);
    });

    test('Повторное прохождение не выдаёт награду', () async {
      await lessonService.complete('a1_lesson_001');

      final int initialXp = profileStore.xp;
      final int initialCoins = profileStore.coins;

      final result = await lessonService.complete(
        'a1_lesson_001',
      );

      expect(result.wasAlreadyCompleted, isTrue);
      expect(result.rewardResult.wasApplied, isFalse);

      expect(profileStore.xp, initialXp);
      expect(profileStore.coins, initialCoins);
      expect(completedCount(), 1);
    });

    test('Разные уроки увеличивают прогресс', () async {
      await lessonService.complete('a1_lesson_001');
      await lessonService.complete('a1_lesson_002');
      await lessonService.complete('a1_lesson_003');

      final reward = RewardConfig.lessonReward(
        firstCompletion: true,
      );

      expect(completedCount(), 3);
      expect(profileStore.xp, reward.xp * 3);
      expect(profileStore.coins, reward.coins * 3);
    });

    test('Пустой ID отклоняется', () async {
      await expectLater(
        lessonService.complete('   '),
        throwsArgumentError,
      );

      expect(completedCount(), 0);
      expect(profileStore.xp, 0);
      expect(profileStore.coins, 0);
    });

    test('Пробелы вокруг ID не создают новый урок', () async {
      await lessonService.complete('a1_lesson_001');

      final result = await lessonService.complete(
        '  a1_lesson_001  ',
      );

      expect(result.wasAlreadyCompleted, isTrue);
      expect(completedCount(), 1);
    });

    test('Прогресс сохраняется после перезапуска', () async {
      await lessonService.complete('a1_lesson_001');

      final int savedXp = profileStore.xp;
      final int savedCoins = profileStore.coins;

      await box.close();
      await openStorage();

      expect(completedCount(), 1);
      expect(profileStore.xp, savedXp);
      expect(profileStore.coins, savedCoins);

      final result = await lessonService.complete(
        'a1_lesson_001',
      );

      expect(result.wasAlreadyCompleted, isTrue);
      expect(result.rewardResult.wasApplied, isFalse);

      expect(profileStore.xp, savedXp);
      expect(profileStore.coins, savedCoins);
    });

    test('Урок сохраняет существующий баланс', () async {
      await profileStore.addXp(500);
      await profileStore.addCoins(100);

      await lessonService.complete('a1_lesson_001');

      final reward = RewardConfig.lessonReward(
        firstCompletion: true,
      );

      expect(profileStore.xp, 500 + reward.xp);
      expect(profileStore.coins, 100 + reward.coins);
    });
  });
}
