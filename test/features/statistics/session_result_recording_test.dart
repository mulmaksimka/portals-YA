// Запись учебной активности на экране результата (AUD-INTG-002).
//
// Проверяем два контракта записи: с подменённой историей экран пишет
// одну запись с данными сессии; без подмены (composition root не
// настроен или тест без истории) экран рендерится и запись пропускается.
// Словарь подменяется фейком: реальный HTTP внутри testWidgets не
// выполняется.

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:portals/core/dictionary/dictionary_service.dart';
import 'package:portals/core/statistics/learning_activity_record.dart';
import 'package:portals/core/storage/in_memory_profile_store.dart';
import 'package:portals/core/storage/profile_store.dart';
import 'package:portals/features/statistics/learning_activity_history.dart';
import 'package:portals/features/worlds/village/session_outcome.dart';
import 'package:portals/features/worlds/village/session_result_screen.dart';
import 'package:portals/features/worlds/world_info.dart';

class _FakeDictionaryService extends DictionaryService {
  _FakeDictionaryService(super.profile);

  @override
  Future<DictionaryEntry?> lookup(String word) async => null;

  @override
  Future<bool> playPronunciation(String word) async => false;
}

SessionOutcome _outcome({int total = 10, int correct = 8}) {
  return SessionOutcome(
    level: 1,
    session: 1,
    isCheck: false,
    score: 500,
    previousBest: 400,
    correctCount: correct,
    totalCount: total,
    bestCombo: 5,
    coins: 0,
    xp: 0,
    stars: null,
    rounds: <RoundLog>[
      const RoundLog(en: 'bread', ru: 'хлеб', isNew: true, correct: true),
    ],
  );
}

void main() {
  testWidgets('с подменённой историей записывается одна сессия',
      (WidgetTester tester) async {
    final InMemoryProfileStore profile = InMemoryProfileStore();
    final InMemoryLearningActivityHistory history =
        InMemoryLearningActivityHistory();

    await tester.pumpWidget(
      ProviderScope(
        overrides: <Override>[
          profileStoreProvider.overrideWithValue(profile),
          dictionaryServiceProvider
              .overrideWithValue(_FakeDictionaryService(profile)),
          activityHistoryProvider.overrideWithValue(history),
        ],
        child: MaterialApp(
          home: Scaffold(
            body: SessionResultScreen(
              world: worlds.first,
              outcome: _outcome(),
            ),
          ),
        ),
      ),
    );
    await tester.pump();
    await tester.pump();

    final List<LearningActivityRecord> records = await history.getAll();
    expect(records.length, 1);
    expect(records.single.totalExercises, 10);
    expect(records.single.correctAnswers, 8);
    expect(records.single.id, startsWith('session:1:1:'));
  });

  testWidgets('без подмены истории экран рендерится, запись пропускается',
      (WidgetTester tester) async {
    final InMemoryProfileStore profile = InMemoryProfileStore();

    await tester.pumpWidget(
      ProviderScope(
        overrides: <Override>[
          profileStoreProvider.overrideWithValue(profile),
          dictionaryServiceProvider
              .overrideWithValue(_FakeDictionaryService(profile)),
        ],
        child: MaterialApp(
          home: Scaffold(
            body: SessionResultScreen(
              world: worlds.first,
              outcome: _outcome(),
            ),
          ),
        ),
      ),
    );
    await tester.pump();
    await tester.pump();

    // Экран результата отрисовался (нет ошибки сборки) — запись не
    // была попытана: провайдер null, ветка no-op.
    expect(find.byType(SessionResultScreen), findsOneWidget);
  });
}
