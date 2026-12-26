// Сквозной тест основного сценария (этап 4 аудита, шаг 92).
//
// Проверяет ядро игрового цикла на реальных хранилищах (Hive в
// временном каталоге) и реальном контенте Деревни (assets/data JSON):
// сессия урока -> проверка ответов AnswerChecker'ом -> завершение урока
// координатором -> награда -> ежедневная цель -> перезапуск приложения
// (закрытие и повторное открытие бокса) сохраняет и прогресс, и историю.
//
// Уровень test(), а не testWidgets: реальный Hive-ввод-вывод допустим
// вне fake-async зоны (прецедент game_providers_test). Даты — только
// реальные (часы), фиксированные даты запрещены уроком шага 42:
// dayKey в прошлом трактуется репозиторием как откат системных часов.
//
// Контент читается через ContentRepository.loadVillageContent() —
// rootBundle в flutter test загружает assets проекта (прецедент
// content_parity_test). Сборщики раундов не зависят от Dart-литералов:
// buildScoutRounds принимает пул параметром.

import 'dart:io';
import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:portals/core/game/game_progress_repository.dart';
import 'package:portals/core/game/game_progress_snapshot.dart';
import 'package:portals/core/game/game_session_coordinator.dart';
import 'package:portals/core/learning/answer_checker.dart';
import 'package:portals/core/statistics/learning_activity_record.dart';
import 'package:portals/core/storage/profile_keys.dart';
import 'package:portals/core/storage/profile_store.dart';
import 'package:portals/data/content/content_repository.dart';
import 'package:portals/data/content/village_models.dart' show SprintWord;
import 'package:portals/features/statistics/learning_activity_history.dart';
import 'package:portals/features/worlds/village/training_data.dart';

void main() {
  // rootBundle (контент Деревни) требует инициализированного binding.
  TestWidgetsFlutterBinding.ensureInitialized();

  late Directory directory;
  late Box<dynamic> box;
  late GameProgressRepository repository;
  late GameSessionCoordinator coordinator;

  setUp(() async {
    directory = await Directory.systemTemp.createTemp('portals_e2e_flow_');
    box = await Hive.openBox<dynamic>(
      ProfileKeys.profileBoxName,
      path: directory.path,
    );

    repository = GameProgressRepository(HiveProfileStore(box));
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

  /// Проводит сессию из 10 вопросов по контенту Деревни: 8 верных
  /// ответов (точный перевод) и 2 неверных (чужой вариант из опций).
  /// Возвращают счёт верных ответов после проверки AnswerChecker'ом.
  Future<int> playVillageLevelOne() async {
    final VillageContent content = await loadVillageContent();
    final List<SprintWord> pool = content.levels[0].allWords;
    final List<String> dues = <String>[
      ...{for (final SprintWord w in pool) w.en}.take(10),
    ];

    final List<TrainingRound> rounds = buildScoutRounds(
      dueWords: dues,
      optionPool: pool,
      optionCount: 4,
      random: Random(42),
    );
    expect(rounds.length, 10);

    const AnswerChecker checker = AnswerChecker(AnswerNormalizer());
    int correct = 0;
    for (int i = 0; i < rounds.length; i++) {
      final TrainingRound round = rounds[i];
      final String correctAnswer = round.options[round.correctIndex];
      final String wrongAnswer = round.options
          .firstWhere((String option) => option != correctAnswer);

      final AnswerCheckResult result = i < 8
          ? checker.check(
              answer: correctAnswer,
              acceptedAnswers: <String>[round.word.ru],
            )
          : checker.check(
              answer: wrongAnswer,
              acceptedAnswers: <String>[round.word.ru],
            );

      expect(result.isCorrect, i < 8,
          reason: 'раунд $i: ответ должен совпадать с проверкой ответов');
      if (result.isCorrect) {
        correct++;
      }
    }
    return correct;
  }

  test(
    'основной сценарий: урок -> ответы -> награда -> сохранение на диск',
    () async {
      final GameProgressSnapshot before = await repository.load();
      expect(before.xp, 0);
      expect(before.coins, 0);
      expect(before.completedLessonIds, isEmpty);
      expect(before.dailyGoal.lessonIds, isEmpty);

      final int correct = await playVillageLevelOne();
      expect(correct, 8);

      final LessonCompletionOutcome outcome = await coordinator.finishLesson(
        LessonSessionResult(
          lessonId: 'village_level_1_session_1',
          totalQuestions: 10,
          answeredQuestions: 10,
          correctAnswers: correct,
        ),
      );

      expect(outcome.status, LessonCompletionStatus.passed);
      expect(outcome.progress.xp, 25);
      expect(outcome.progress.coins, 10);
      expect(outcome.progress.completedLessonIds, contains('village_level_1_session_1'));
      expect(outcome.progress.dailyGoal.lessonIds, contains('village_level_1_session_1'));

      // Перезагрузка тем же репозиторием: данные выжили в боксе.
      final GameProgressSnapshot reloaded = await repository.load();
      expect(reloaded.xp, 25);
      expect(reloaded.coins, 10);
      expect(reloaded.completedLessonIds, contains('village_level_1_session_1'));
    },
  );

  test('повторное завершение того же урока не удваивает награду', () async {
    await playVillageLevelOne();
    final LessonSessionResult session = LessonSessionResult(
      lessonId: 'village_level_1_session_1',
      totalQuestions: 10,
      answeredQuestions: 10,
      correctAnswers: 8,
    );

    final LessonCompletionOutcome first = await coordinator.finishLesson(session);
    expect(first.status, LessonCompletionStatus.passed);
    expect(first.progress.xp, 25);
    expect(first.progress.coins, 10);

    final LessonCompletionOutcome second = await coordinator.finishLesson(session);
    expect(second.status, LessonCompletionStatus.passed);
    expect(second.progress.xp, 25, reason: 'награда выдаётся только один раз');
    expect(second.progress.coins, 10, reason: 'награда выдаётся только один раз');
    expect(second.progress.dailyGoal.lessonIds.length, 1);
  });

  test(
    'полный перезапуск приложения: прогресс и история переживают закрытие бокса',
    () async {
      await playVillageLevelOne();
      await coordinator.finishLesson(
        LessonSessionResult(
          lessonId: 'village_level_1_session_1',
          totalQuestions: 10,
          answeredQuestions: 10,
          correctAnswers: 8,
        ),
      );

      final HiveLearningActivityHistory history =
          HiveLearningActivityHistory(box);
      final DateTime startedAt = DateTime.now();
      await history.append(
        LearningActivityRecord(
          id: 'village_level_1_session_1',
          startedAt: startedAt,
          completedAt: startedAt.add(const Duration(minutes: 3)),
          totalExercises: 10,
          correctAnswers: 8,
        ),
      );

      // «Перезапуск приложения»: бокс закрывается и открывается заново.
      await box.close();
      box = await Hive.openBox<dynamic>(
        ProfileKeys.profileBoxName,
        path: directory.path,
      );

      final GameProgressSnapshot snapshot = await GameProgressRepository(
        HiveProfileStore(box),
      ).load();
      expect(snapshot.xp, 25);
      expect(snapshot.coins, 10);
      expect(snapshot.completedLessonIds, contains('village_level_1_session_1'));

      final List<LearningActivityRecord> records =
          await HiveLearningActivityHistory(box).getAll();
      expect(records.length, 1);
      expect(records.single.id, 'village_level_1_session_1');
      expect(records.single.correctAnswers, 8);
      expect(records.single.totalExercises, 10);
      expect(records.single.accuracy, closeTo(0.8, 1e-9));
    },
  );

  test('проверка ответов: нормализация верного ввода, чужой вариант неверен',
      () async {
    final VillageContent content = await loadVillageContent();
    final SprintWord word = content.levels[0].allWords.first;

    const AnswerChecker checker = AnswerChecker(AnswerNormalizer());

    expect(
      checker.check(
        answer: '  ${word.ru.toUpperCase()}  ',
        acceptedAnswers: <String>[word.ru],
      ).isCorrect,
      isTrue,
    );
    expect(
      checker.check(
        answer: 'полностью чужой ответ',
        acceptedAnswers: <String>[word.ru],
      ).isCorrect,
      isFalse,
    );
    expect(
      checker.check(
        answer: '   ',
        acceptedAnswers: <String>[word.ru],
      ).isCorrect,
      isFalse,
    );
  });
}
