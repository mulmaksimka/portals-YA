// Тренировка по ошибкам (этап 3 AUD-INTG-001).
//
// Контракты: пустой/несловарный список — заглушка вместо игры;
// верный ответ в одиночном раунде доводит до экрана результата,
// начисляет награду через RewardService (D-01), пишет SM-2
// (scoutAnswer) и снимает ошибку из истории попыток (запись
// isCorrect=true тем же exerciseId). Сборка раундов детерминирована
// seed-ом Random, как в widget_test.dart.

import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:portals/core/learning/error_review.dart';
import 'package:portals/core/sound/sound_service.dart';
import 'package:portals/core/speech/speech_service.dart';
import 'package:portals/core/storage/in_memory_profile_store.dart';
import 'package:portals/core/storage/profile_store.dart';
import 'package:portals/features/statistics/learning_attempt_history.dart';
import 'package:portals/features/worlds/village/error_review_training_screen.dart';
import 'package:portals/features/worlds/village/training_data.dart';
import 'package:portals/data/content/village_content_provider.dart';
import 'package:portals/data/content/content_repository.dart';
import 'package:portals/features/worlds/world_info.dart';

late final VillageContent villageContent;
late final List<VillageLevelWords> villageLevels;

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

TrainingRound _roundOf(String en, {required int seed}) {
  return buildScoutRounds(
    dueWords: <String>[en],
    optionPool: <SprintWord>[
      for (final VillageLevelWords level in villageLevels) ...level.allWords,
    ],
    optionCount: 4,
    random: Random(seed),
  ).first;
}

Future<void> _pumpTraining(
  WidgetTester tester, {
  required List<Override> overrides,
  required List<String> words,
  required int seed,
}) async {
  await tester.pumpWidget(
    ProviderScope(
      overrides: overrides + <Override>[
        villageContentProvider.overrideWith((ref) => Future.value(villageContent)),
      ],
      child: MaterialApp(
        home: ErrorReviewTrainingScreen(
          world: worlds.first,
          words: words,
          random: Random(seed),
        ),
      ),
    ),
  );
  await tester.pump();
  await tester.pump();
}

void main() {
  setUpAll(() async {
    TestWidgetsFlutterBinding.ensureInitialized();
    villageContent = await loadVillageContent();
    villageLevels = villageContent.levels;
  });

  testWidgets(
    'слова вне словаря — заглушка вместо игры',
    (WidgetTester tester) async {
      final InMemoryProfileStore profile = InMemoryProfileStore();
      await _pumpTraining(
        tester,
        overrides: <Override>[
          profileStoreProvider.overrideWithValue(profile),
          soundServiceProvider
              .overrideWithValue(_FakeSoundService(profile)),
          speechServiceProvider
              .overrideWithValue(_FakeSpeechService(profile)),
        ],
        words: <String>['not_in_dictionary'],
        seed: 7,
      );

      expect(find.textContaining('Здесь нечего тренировать'),
          findsOneWidget);
      expect(find.text('Слово 1 из 1'), findsNothing);
    },
  );

  testWidgets(
    'верный ответ: награда, SM-2 и попытка с isCorrect=true',
    (WidgetTester tester) async {
      final InMemoryProfileStore profile = InMemoryProfileStore();
      final InMemoryLearningAttemptHistory history =
          InMemoryLearningAttemptHistory();
      const int seed = 7;
      final TrainingRound round = _roundOf('cat', seed: seed);

      await _pumpTraining(
        tester,
        overrides: <Override>[
          profileStoreProvider.overrideWithValue(profile),
          soundServiceProvider
              .overrideWithValue(_FakeSoundService(profile)),
          speechServiceProvider
              .overrideWithValue(_FakeSpeechService(profile)),
          learningAttemptHistoryProvider.overrideWithValue(history),
        ],
        words: <String>['cat'],
        seed: seed,
      );

      expect(find.text('Слово 1 из 1'), findsOneWidget);
      await tester.tap(find.text(round.word.ru).first);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 1500));
      await tester.pump();
      await tester.pump();
      await tester.pump();

      // Экран результата: заголовок тренировки и счёт раундов.
      expect(find.text('Повторение ошибок'), findsOneWidget);

      // D-01: монеты и опыт — только через RewardService.
      expect(profile.coins, 10 + 20);
      expect(profile.xp, 5);

      // DEC-020: слово возвращается в единый контур SM-2.
      expect(profile.scoutStats['cat']!['n'], 1);

      // INC-051: попытка записана как верная тем же exerciseId —
      // ошибка снимается из списка повторения.
      final List<LearningExerciseRecord> records = await history.getAll();
      expect(records, hasLength(1));
      expect(records.single.exerciseId, 'cat');
      expect(records.single.isCorrect, isTrue);
    },
  );
}
