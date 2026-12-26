// Запись попыток с экрана выбора (AUD-INTG-001, INC-051).
//
// Проверяем два контракта: с подменённой историей выбор варианта на
// Словоеде пишет ровно одну запись попытки с данными раунда; без подмены
// (composition root не настроен) экран рендерится и запись — no-op.
// Звук и речь подменяются фейками: платформенные каналы в тестах не
// поднимаются (как в session_result_recording_test).

import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:portals/core/sound/sound_service.dart';
import 'package:portals/core/speech/speech_service.dart';
import 'package:portals/core/storage/in_memory_profile_store.dart';
import 'package:portals/core/learning/error_review.dart';
import 'package:portals/core/storage/profile_store.dart';
import 'package:portals/data/content/village_content_provider.dart';
import 'package:portals/data/content/content_repository.dart';
import 'package:portals/features/statistics/learning_attempt_history.dart';
import 'package:portals/features/worlds/village/word_eater_screen.dart';
import 'package:portals/features/worlds/village/training_data.dart';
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

Future<void> _pumpWordEater(
  WidgetTester tester, {
  required List<Override> overrides,
}) async {
  await tester.pumpWidget(
    ProviderScope(
      overrides: overrides + <Override>[
        villageContentProvider.overrideWith((ref) => Future.value(villageContent)),
      ],
      child: MaterialApp(
        home: Scaffold(
          body: WordEaterScreen(
            world: worlds.first,
            level: 1,
            random: Random(7),
          ),
        ),
      ),
    ),
  );
  await tester.pump();
}

late final VillageContent villageContent;
late final List<VillageLevelWords> villageLevels;

void main() {
  setUpAll(() async {
    TestWidgetsFlutterBinding.ensureInitialized();
    villageContent = await loadVillageContent();
    villageLevels = villageContent.levels;
  });

  TrainingRound round0() => buildTrainingRounds(
    pool: villageLevels[0].allWords,
    count: 1,
    optionCount: 6,
    random: Random(7),
  ).first;

  testWidgets('выбор варианта записывает одну попытку',
      (WidgetTester tester) async {
    final InMemoryLearningAttemptHistory history =
        InMemoryLearningAttemptHistory();
    final InMemoryProfileStore profile = InMemoryProfileStore();

    await _pumpWordEater(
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

    // Тап по второму варианту первого раунда (индекс 1).
    await tester.tap(find.text(round0().options[1]).first);
    await tester.pump();
    await tester.pump(const Duration(seconds: 2));

    final List<LearningExerciseRecord> records = await history.getAll();
    expect(records, hasLength(1));
    final LearningExerciseRecord record = records.single;
    expect(record.exerciseId, round0().word.idFor(1));
    expect(record.prompt, round0().word.en);
    expect(record.answer, round0().options[1]);
    expect(record.expectedAnswers, <String>[round0().options[round0().correctIndex]]);
    expect(record.isCorrect, 1 == round0().correctIndex);
  });

  testWidgets('без подмены истории запись — no-op, экран жив',
      (WidgetTester tester) async {
    final InMemoryProfileStore profile = InMemoryProfileStore();

    await _pumpWordEater(
      tester,
      overrides: <Override>[
        profileStoreProvider.overrideWithValue(profile),
        soundServiceProvider
            .overrideWithValue(_FakeSoundService(profile)),
        speechServiceProvider
            .overrideWithValue(_FakeSpeechService(profile)),
      ],
    );

    await tester.tap(find.text(round0().options[1]).first);
    await tester.pump();
    await tester.pump(const Duration(seconds: 2));

    // Экран жив: ответ обработан без исключения, кнопки на месте.
    expect(tester.takeException(), isNull);
    expect(find.byType(WordEaterScreen), findsOneWidget);
  });
}
