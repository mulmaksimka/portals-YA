// Экран «Повторение ошибок» (этап 3 AUD-INTG-001).
//
// Три контракта: без подменённой истории — пустое состояние (no-op
// семантика провайдера истории, INC-051); с подменённой историей —
// список собирается builder-ом и исправленные слова не показываются;
// кнопка «Тренировать» открывает тренировку по ошибкам. Звук и речь
// подменяются фейками: платформенные каналы в тестах не поднимаются.

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:portals/core/learning/error_review.dart';
import 'package:portals/core/sound/sound_service.dart';
import 'package:portals/core/speech/speech_service.dart';
import 'package:portals/core/storage/in_memory_profile_store.dart';
import 'package:portals/core/storage/profile_store.dart';
import 'package:portals/features/statistics/error_review_screen.dart';
import 'package:portals/features/worlds/village/village_level_screen.dart';
import 'package:portals/features/statistics/learning_attempt_history.dart';
import 'package:portals/features/worlds/world_info.dart';

class _FakeSoundService extends SoundService {
  _FakeSoundService(super.profile);

  @override
  Future<void> play(SoundEffect effect) async {}
}

class _FakeSpeechService extends SpeechService {
  _FakeSpeechService(super.profile);

  @override
  Future<void> speak(String text, {bool respectVoiceSetting = true}) async {}
}

LearningExerciseRecord _record({
  required String en,
  required String answer,
  required bool isCorrect,
  required DateTime at,
}) {
  return LearningExerciseRecord(
    exerciseId: en,
    prompt: en,
    answer: answer,
    expectedAnswers: <String>['кот'],
    isCorrect: isCorrect,
    attemptedAt: at,
  );
}

Future<void> _pumpErrorReview(
  WidgetTester tester, {
  required List<Override> overrides,
}) async {
  await tester.pumpWidget(
    ProviderScope(
      overrides: overrides,
      child: MaterialApp(
        home: ErrorReviewScreen(world: worlds.first),
      ),
    ),
  );
  await tester.pump();
  await tester.pump();
}

void main() {
  testWidgets(
    'без подменённой истории — пустое состояние',
    (WidgetTester tester) async {
      await _pumpErrorReview(tester, overrides: const <Override>[]);

      expect(find.textContaining('Ошибок нет'), findsOneWidget);
      expect(find.text('Тренировать ошибки'), findsNothing);
    },
  );

  testWidgets(
    'список ошибок: неверные попытки показаны, исправленное слово скрыто',
    (WidgetTester tester) async {
      final InMemoryLearningAttemptHistory history =
          InMemoryLearningAttemptHistory();
      final DateTime now = DateTime(2026, 12, 26, 12);
      await history.append(_record(
        en: 'cat',
        answer: 'собака',
        isCorrect: false,
        at: now.subtract(const Duration(hours: 2)),
      ));
      await history.append(_record(
        en: 'cat',
        answer: 'пёс',
        isCorrect: false,
        at: now.subtract(const Duration(hours: 1)),
      ));
      await history.append(_record(
        en: 'dog',
        answer: 'кот',
        isCorrect: false,
        at: now.subtract(const Duration(minutes: 30)),
      ));
      await history.append(_record(
        en: 'dog',
        answer: 'собака',
        isCorrect: true,
        at: now,
      ));

      await _pumpErrorReview(
        tester,
        overrides: <Override>[
          learningAttemptHistoryProvider.overrideWithValue(history),
        ],
      );

      expect(find.text('Ошибок: 1'), findsOneWidget);
      expect(find.text('cat'), findsOneWidget);
      expect(find.text('Перевод: кот'), findsOneWidget);
      expect(find.textContaining('Неверных попыток: 2'), findsOneWidget);
      expect(find.text('dog'), findsNothing);
    },
  );

  testWidgets(
    'кнопка «Тренировать» открывает тренировку по ошибкам',
    (WidgetTester tester) async {
      final InMemoryLearningAttemptHistory history =
          InMemoryLearningAttemptHistory();
      await history.append(_record(
        en: 'cat',
        answer: 'собака',
        isCorrect: false,
        at: DateTime(2026, 12, 26, 12),
      ));
      final InMemoryProfileStore profile = InMemoryProfileStore();

      await _pumpErrorReview(
        tester,
        overrides: <Override>[
          profileStoreProvider.overrideWithValue(profile),
          soundServiceProvider
              .overrideWithValue(_FakeSoundService(profile)),
          speechServiceProvider
              .overrideWithValue(_FakeSpeechService(profile)),
          learningAttemptHistoryProvider.overrideWithValue(history),
        ],
      );

      await tester.tap(find.text('Тренировать ошибки'));
      await tester.pump(const Duration(milliseconds: 400));
      await tester.pump();
      await tester.pump();

      // Заголовок «Повторение ошибок» есть у обоих маршрутов (список и
      // тренировка), поэтому уникальность не проверяем — по счётчику
      // раундов отличаем экран тренировки.
      expect(find.text('Слово 1 из 1'), findsOneWidget);
    },
  );

  testWidgets(
    'экран уровня Деревни: карточка повторения ошибок со счётчиком',
    (WidgetTester tester) async {
      final InMemoryLearningAttemptHistory history =
          InMemoryLearningAttemptHistory();
      await history.append(_record(
        en: 'cat',
        answer: 'собака',
        isCorrect: false,
        at: DateTime(2026, 12, 26, 12),
      ));

      tester.view.physicalSize = const Size(1200, 6400);
      tester.view.devicePixelRatio = 3.0;
      addTearDown(tester.view.reset);

      await tester.pumpWidget(
        ProviderScope(
          overrides: <Override>[
            profileStoreProvider
                .overrideWithValue(InMemoryProfileStore()),
            learningAttemptHistoryProvider.overrideWithValue(history),
          ],
          child: MaterialApp(
            home: VillageLevelScreen(world: worlds.first),
          ),
        ),
      );
      await tester.pump();
      await tester.pump();
      await tester.pump();

      expect(find.text('Повторение ошибок'), findsOneWidget);
      expect(
        find.textContaining('Ошибок: 1 · тренируйся и исправляй'),
        findsOneWidget,
      );
    },
  );


  testWidgets(
    'история с wordId и legacy exerciseId — одна группа, показ en',
    (WidgetTester tester) async {
      final InMemoryLearningAttemptHistory history =
          InMemoryLearningAttemptHistory();
      final DateTime now = DateTime(2026, 12, 26, 12);
      await history.append(LearningExerciseRecord(
        exerciseId: '1:cat',
        prompt: 'cat',
        answer: 'собака',
        expectedAnswers: const <String>['кот'],
        isCorrect: false,
        attemptedAt: now.subtract(const Duration(hours: 1)),
      ));
      await history.append(LearningExerciseRecord(
        exerciseId: 'cat',
        prompt: 'cat',
        answer: 'пёс',
        expectedAnswers: const <String>['кот'],
        isCorrect: false,
        attemptedAt: now,
      ));

      await _pumpErrorReview(
        tester,
        overrides: <Override>[
          learningAttemptHistoryProvider.overrideWithValue(history),
        ],
      );

      expect(find.text('Ошибок: 1'), findsOneWidget);
      expect(find.text('cat'), findsOneWidget);
      expect(find.text('1:cat'), findsNothing);
    },
  );
}
