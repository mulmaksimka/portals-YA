// Тесты завершения уроков (файл №18 патча второго асистента;
// интеграция INC-046, файл №16).
//
// Адаптация под проект: package:portals, реальное хранилище —
// HiveProfileStore над Hive-боксом во временной директории (как в
// патче), опыт называется xp, счётчик завершённых уроков вычисляется
// из списка ID (отдельного геттера completedLessons нет).
//
// Изменения INC-046: сервис не захватывает очередь вокруг всего
// завершения (PATCH-043–045-01), прогресс сохраняется идемпотентно
// внутри очереди, награда выдаётся после освобождения очереди;
// повтор после сбоя начисления восстанавливает награду.

import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:portals/core/game/game_failure.dart';
import 'package:portals/core/game/lesson_completion_service.dart';
import 'package:portals/core/game/reward_config.dart';
import 'package:portals/core/game/reward_service.dart';
import 'package:portals/core/storage/in_memory_profile_store.dart';
import 'package:portals/core/storage/profile_keys.dart';
import 'package:portals/core/storage/profile_store.dart';

/// Класс сбоя хранилища для тестов точек отказа (INC-043/044).
class _TestStorageException implements Exception {
  const _TestStorageException(this.message);

  final String message;

  @override
  String toString() => '_TestStorageException($message)';
}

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
      storageIdentity: box,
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

  group('сбои и сериализация (INC-043/044)', () {
    late InMemoryProfileStore memoryStore;
    late RewardService memoryRewardService;
    late LessonCompletionService memoryService;

    setUp(() {
      memoryStore = InMemoryProfileStore();
      memoryRewardService = RewardService(memoryStore);
      memoryService = LessonCompletionService(
        profileStore: memoryStore,
        rewardService: memoryRewardService,
        storageIdentity: memoryStore.kv,
      );
    });

    test('Ошибка чтения до завершения не меняет профиль', () async {
      memoryStore.failOnGet = (key) => throw const _TestStorageException('read');

      await expectLater(
        memoryService.complete('a1_lesson_fail_read'),
        throwsA(isA<_TestStorageException>()),
      );

      // Имитация сбоя снята: хранилище не изменено.
      memoryStore.failOnGet = null;
      expect(memoryStore.xp, 0);
      expect(memoryStore.coins, 0);
      expect(memoryStore.rawValue(ProfileKeys.processedRewardEvents), isNull);
      expect(memoryStore.rawValue(ProfileKeys.completedLessonIds), isNull);
    });

    test('Ошибка записи награды возвращается вызывающему', () async {
      memoryStore.failOnPut = (key) {
        if (key == ProfileKeys.processedRewardEvents) {
          throw const _TestStorageException('write');
        }
      };

      await expectLater(
        memoryService.complete('a1_lesson_fail_write'),
        throwsA(isA<GameFailure>()),
      );

      // Награда не начислена.
      expect(memoryStore.xp, 0);
      expect(memoryStore.coins, 0);

      // Известный риск PRE-043-003 (сохраняется): идентификатор урока
      // записан до начисления награды, поэтому прерванная выдача
      // считается «уже завершённой» при повторе.
      final Object? ids = memoryStore.rawValue(ProfileKeys.completedLessonIds);
      expect(ids, contains('a1_lesson_fail_write'));
    });

    test('Повтор после сбоя начисления восстанавливает награду (INC-046)', () async {
      // PATCH-043–045-01: сервис больше не захватывает очередь целиком,
      // координатор (INC-046) выносит начисление награды за пределы
      // сохранения прогресса. Повтор после сбоя выдачи с тем же eventId
      // доначисляет награду — без дублирования (реестр). Прежнее
      // поведение «прогресс сохранён, награда потеряна навсегда» снято
      // пакетом INC-046 (ранний возврат по уже завершённому уроку
      // запрещён; ошибки RewardService не преобразуются в дубликат).
      final Reward reward = RewardConfig.lessonReward(firstCompletion: true);

      memoryStore.failOnPut = (key) {
        if (key == ProfileKeys.processedRewardEvents) {
          throw const _TestStorageException('write');
        }
      };

      await expectLater(
        memoryService.complete('a1_lesson_fail_retry'),
        throwsA(isA<GameFailure>()),
      );

      memoryStore.failOnPut = null;
      final LessonCompletionResult result = await memoryService.complete(
        'a1_lesson_fail_retry',
      );

      expect(result.wasAlreadyCompleted, isFalse);
      expect(result.rewardResult.wasApplied, isTrue);
      expect(memoryStore.xp, reward.xp);
      expect(memoryStore.coins, reward.coins);
    });

    test('Два конкурентных вызова одного урока не удваивают награду', () async {
      final Reward reward = RewardConfig.lessonReward(firstCompletion: true);

      final List<LessonCompletionResult> results = await Future.wait(
        <Future<LessonCompletionResult>>[
          lessonService.complete('a1_lesson_c1'),
          lessonService.complete('a1_lesson_c1'),
        ],
      );

      expect(results.where((r) => r.wasAlreadyCompleted).length, 1);
      expect(profileStore.xp, reward.xp);
      expect(profileStore.coins, reward.coins);
      expect(completedCount(), 1);
    });

    test('Два разных урока в одной очереди сохраняют оба результата', () async {
      final Reward reward = RewardConfig.lessonReward(firstCompletion: true);

      final List<LessonCompletionResult> results = await Future.wait(
        <Future<LessonCompletionResult>>[
          lessonService.complete('a1_lesson_c2'),
          lessonService.complete('a1_lesson_c3'),
        ],
      );

      expect(results.every((r) => r.rewardResult.wasApplied), isTrue);
      expect(profileStore.xp, reward.xp * 2);
      expect(profileStore.coins, reward.coins * 2);
      expect(completedCount(), 2);
    });
  });
}
