import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:flutter_test/flutter_test.dart';

import 'package:hive/hive.dart';

import 'package:portals/core/game/game_progress_controller.dart';

import 'package:portals/core/game/game_providers.dart';
import 'package:portals/core/storage/profile_store.dart';

import 'package:portals/core/game/game_session_coordinator.dart';

// Тесты контроллера игрового прогресса (Файл № 32).
//
// Адаптация патча: package:portals, поле xp (в патче experience),
// LessonCompletionPolicy с xpReward/coinsReward, фиксированные даты
// убраны — провайдеры по умолчанию используют реальные часы, а дата
// в прошлом интерпретируется репозиторием как откат системных часов.
void main() {
  late Directory directory;
  late Box<dynamic> box;
  late ProviderContainer container;

  setUp(() async {
    directory = await Directory.systemTemp.createTemp(
      'portals_game_controller_',
    );

    box = await Hive.openBox<dynamic>(
      'game_progress_controller_test',
      path: directory.path,
    );

    container = ProviderContainer(
      overrides: [
        profileBoxProvider.overrideWithValue(box),
        lessonCompletionPolicyProvider.overrideWithValue(
          LessonCompletionPolicy(
            minimumCorrectPercent: 80,
            xpReward: 25,
            coinsReward: 10,
          ),
        ),
      ],
    );
  });

  tearDown(() async {
    container.dispose();

    if (box.isOpen) {
      await box.close();
    }

    if (await directory.exists()) {
      await directory.delete(recursive: true);
    }
  });

  LessonSessionResult passedSession() {
    return LessonSessionResult(
      lessonId: 'lesson_001',
      totalQuestions: 10,
      answeredQuestions: 10,
      correctAnswers: 8,
    );
  }

  test('начальное состояние загружается из репозитория', () async {
    final snapshot = await container.read(
      gameProgressControllerProvider.future,
    );

    expect(snapshot.xp, 0);
    expect(snapshot.coins, 0);
    expect(snapshot.completedLessonIds, isEmpty);
  });

  test('завершение урока обновляет состояние контроллера', () async {
    final controller = container.read(
      gameProgressControllerProvider.notifier,
    );

    final outcome = await controller.finishLesson(
      passedSession(),
    );

    expect(outcome.status, LessonCompletionStatus.passed);

    final snapshot = container.read(
      gameProgressControllerProvider,
    ).requireValue;

    expect(snapshot.xp, 25);
    expect(snapshot.coins, 10);
    expect(snapshot.completedLessonIds, contains('lesson_001'));
  });

  test('неуспешная сессия обновляет состояние без награды', () async {
    final controller = container.read(
      gameProgressControllerProvider.notifier,
    );

    final failedSession = LessonSessionResult(
      lessonId: 'lesson_002',
      totalQuestions: 10,
      answeredQuestions: 10,
      correctAnswers: 7,
    );

    final outcome = await controller.finishLesson(
      failedSession,
    );

    expect(outcome.status, LessonCompletionStatus.failed);

    final snapshot = container.read(
      gameProgressControllerProvider,
    ).requireValue;

    expect(snapshot.xp, 0);
    expect(snapshot.coins, 0);
    expect(snapshot.completedLessonIds, isEmpty);
  });

  test('reload возвращает сохранённое состояние', () async {
    final controller = container.read(
      gameProgressControllerProvider.notifier,
    );

    await controller.finishLesson(
      passedSession(),
    );

    final snapshot = await controller.reload();

    expect(snapshot.xp, 25);
    expect(snapshot.completedLessonIds, contains('lesson_001'));
  });
}
