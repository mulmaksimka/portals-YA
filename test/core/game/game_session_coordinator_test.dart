// Тесты координатора (файл №28 патча второго асистента).
//
// Адаптация под проект: package:portals, HiveProfileStore, xp-имена.

import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:portals/core/game/game_failure.dart';
import 'package:portals/core/game/game_progress_repository.dart';
import 'package:portals/core/game/game_session_coordinator.dart';
import 'package:portals/core/storage/profile_store.dart';

void main() {
  group('LessonSessionResult', () {
    test('очищает идентификатор урока от внешних пробелов', () {
      final result = LessonSessionResult(
        lessonId: ' lesson_001 ',
        totalQuestions: 10,
        answeredQuestions: 10,
        correctAnswers: 8,
      );

      expect(result.lessonId, 'lesson_001');
    });

    test('отклоняет пустой идентификатор', () {
      expect(
        () => LessonSessionResult(
          lessonId: ' ',
          totalQuestions: 10,
          answeredQuestions: 10,
          correctAnswers: 8,
        ),
        throwsArgumentError,
      );
    });

    test('отклоняет урок без заданий', () {
      expect(
        () => LessonSessionResult(
          lessonId: 'lesson_001',
          totalQuestions: 0,
          answeredQuestions: 0,
          correctAnswers: 0,
        ),
        throwsArgumentError,
      );
    });

    test('отклоняет противоречивые счётчики', () {
      expect(
        () => LessonSessionResult(
          lessonId: 'lesson_001',
          totalQuestions: 10,
          answeredQuestions: 11,
          correctAnswers: 8,
        ),
        throwsArgumentError,
      );

      expect(
        () => LessonSessionResult(
          lessonId: 'lesson_001',
          totalQuestions: 10,
          answeredQuestions: 5,
          correctAnswers: 6,
        ),
        throwsArgumentError,
      );

      expect(
        () => LessonSessionResult(
          lessonId: 'lesson_001',
          totalQuestions: 10,
          answeredQuestions: -1,
          correctAnswers: 0,
        ),
        throwsArgumentError,
      );

      expect(
        () => LessonSessionResult(
          lessonId: 'lesson_001',
          totalQuestions: 10,
          answeredQuestions: 10,
          correctAnswers: -1,
        ),
        throwsArgumentError,
      );
    });

    test('учитывает точную границу порога', () {
      final result = LessonSessionResult(
        lessonId: 'lesson_001',
        totalQuestions: 5,
        answeredQuestions: 5,
        correctAnswers: 4,
      );

      expect(result.passes(80), isTrue);
      expect(result.passes(81), isFalse);
    });

    test('не округляет результат вверх до порога', () {
      final result = LessonSessionResult(
        lessonId: 'lesson_001',
        totalQuestions: 3,
        answeredQuestions: 3,
        correctAnswers: 2,
      );

      expect(result.passes(66), isTrue);
      expect(result.passes(67), isFalse);
    });

    test('незавершённая сессия не проходит даже нулевой порог', () {
      final result = LessonSessionResult(
        lessonId: 'lesson_001',
        totalQuestions: 5,
        answeredQuestions: 4,
        correctAnswers: 4,
      );

      expect(result.isFinished, isFalse);
      expect(result.passes(0), isFalse);
    });
  });

  group('LessonCompletionPolicy', () {
    test('отклоняет некорректные настройки', () {
      expect(
        () => LessonCompletionPolicy(
          minimumCorrectPercent: 101,
          xpReward: 25,
          coinsReward: 10,
        ),
        throwsArgumentError,
      );

      expect(
        () => LessonCompletionPolicy(
          minimumCorrectPercent: 80,
          xpReward: -1,
          coinsReward: 10,
        ),
        throwsArgumentError,
      );

      expect(
        () => LessonCompletionPolicy(
          minimumCorrectPercent: 80,
          xpReward: 25,
          coinsReward: -1,
        ),
        throwsArgumentError,
      );
    });
  });

  group('GameSessionCoordinator', () {
    late Directory directory;
    late Box<dynamic> box;
    late GameProgressRepository repository;
    late GameSessionCoordinator coordinator;

    setUp(() async {
      directory = await Directory.systemTemp.createTemp(
        'portals_session_coordinator_',
      );

      box = await Hive.openBox<dynamic>(
        'session_coordinator_test',
        path: directory.path,
      );

      repository = GameProgressRepository(
        HiveProfileStore(box),
        clock: () => DateTime.utc(2026, 1, 15, 12),
      );

      coordinator = GameSessionCoordinator(
        repository: repository,
        policy: LessonCompletionPolicy(
          minimumCorrectPercent: 80,
          xpReward: 25,
          coinsReward: 10,
        ),
      );
    });

    tearDown(() async {
      if (box.isOpen) {
        await box.close();
      }

      if (await directory.exists()) {
        await directory.delete(recursive: true);
      }
    });

    LessonSessionResult session({
      int answered = 10,
      int correct = 8,
    }) {
      return LessonSessionResult(
        lessonId: 'lesson_001',
        totalQuestions: 10,
        answeredQuestions: answered,
        correctAnswers: correct,
      );
    }

    test('успешная сессия сохраняет награду и цель', () async {
      final outcome = await coordinator.finishLesson(session());

      expect(outcome.status, LessonCompletionStatus.passed);
      expect(outcome.progress.xp, 25);
      expect(outcome.progress.coins, 10);
      expect(outcome.progress.completedLessons, 1);
      expect(
        outcome.progress.dailyGoal.lessonIds,
        contains('lesson_001'),
      );
    });

    test('неуспешная сессия не меняет прогресс', () async {
      final before = await repository.load();

      final outcome = await coordinator.finishLesson(
        session(correct: 7),
      );

      expect(outcome.status, LessonCompletionStatus.failed);
      expect(outcome.progress.toMap(), equals(before.toMap()));
    });

    test('незавершённая сессия не меняет прогресс', () async {
      final before = await repository.load();

      final outcome = await coordinator.finishLesson(
        session(answered: 8, correct: 8),
      );

      expect(outcome.status, LessonCompletionStatus.unfinished);
      expect(outcome.progress.toMap(), equals(before.toMap()));
    });

    test('повторное завершение не удваивает награду', () async {
      await coordinator.finishLesson(session());

      final outcome = await coordinator.finishLesson(session());

      expect(outcome.status, LessonCompletionStatus.passed);
      expect(outcome.progress.xp, 25);
      expect(outcome.progress.coins, 10);
      expect(outcome.progress.completedLessons, 1);
    });

    test('параллельные вызовы не удваивают награду', () async {
      await Future.wait(
        List.generate(
          10,
          (_) => coordinator.finishLesson(session()),
        ),
      );

      final progress = await repository.load();

      expect(progress.xp, 25);
      expect(progress.coins, 10);
      expect(progress.completedLessons, 1);
    });

    test('ошибка чтения передаётся вызывающему коду', () async {
      await box.put(
        GameProgressRepository.storageKey,
        <String, Object?>{
          'xp': 'invalid',
        },
      );

      await expectLater(
        coordinator.finishLesson(session()),
        throwsA(
          isA<GameFailure>().having(
            (failure) => failure.type,
            'type',
            GameFailureType.corruptedProgress,
          ),
        ),
      );

      expect(
        box.get(GameProgressRepository.storageKey),
        equals(<String, Object?>{
          'xp': 'invalid',
        }),
      );
    });
  });
}
