// Hive-интеграционные тесты истории попыток (AUD-INTG-001, INC-051).
//
// Реальный box на диске (как reward_service_hive_test): подстановка
// InMemory не проверяет фактическую сериализацию List<Map>, переживание
// close/reopen, пропуск повреждённых записей и лимит 1000 — это
// проверяем здесь.

import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:portals/core/learning/error_review.dart';
import 'package:portals/core/storage/profile_keys.dart';
import 'package:portals/features/statistics/learning_attempt_history.dart';

LearningExerciseRecord recordAt(
  DateTime attemptedAt, {
  String exerciseId = 'bread',
  String answer = 'хлеб',
  bool correct = true,
  List<String> expected = const <String>['хлеб'],
}) {
  return LearningExerciseRecord(
    exerciseId: exerciseId,
    prompt: 'bread',
    answer: answer,
    expectedAnswers: expected,
    isCorrect: correct,
    attemptedAt: attemptedAt,
  );
}

void main() {
  late Directory tempDir;

  setUp(() {
    tempDir = Directory.systemTemp.createTempSync('portals_learning_attempts');
    Hive.init(tempDir.path);
  });

  tearDown(() async {
    await Hive.close();
    if (tempDir.existsSync()) {
      tempDir.deleteSync(recursive: true);
    }
  });

  Future<Box> openProfileBox() => Hive.openBox(ProfileKeys.profileBoxName);

  test('запись и перечитывание после reopen', () async {
    final Box box = await openProfileBox();
    final HiveLearningAttemptHistory history =
        HiveLearningAttemptHistory(box);

    final DateTime base = DateTime(2026, 12, 26, 12);
    await history.append(recordAt(base, exerciseId: 'bread'));
    await history.append(
      recordAt(
        base.add(const Duration(minutes: 1)),
        exerciseId: 'river',
        answer: 'река',
        correct: false,
        expected: <String>['река'],
      ),
    );

    await Hive.close();
    final Box reopened = await openProfileBox();
    final HiveLearningAttemptHistory second = HiveLearningAttemptHistory(
      reopened,
    );

    final List<LearningExerciseRecord> records = await second.getAll();
    expect(records, hasLength(2));
    expect(records.map((LearningExerciseRecord r) => r.exerciseId),
        containsAll(<String>['bread', 'river']));
    expect(
      records.firstWhere((LearningExerciseRecord r) => r.exerciseId == 'river')
          .isCorrect,
      isFalse,
    );
    expect(
      records.firstWhere((LearningExerciseRecord r) => r.exerciseId == 'river')
          .attemptedAt,
      base.add(const Duration(minutes: 1)),
    );
  });

  test('отсутствующий ключ — пустая история', () async {
    final Box box = await openProfileBox();
    final HiveLearningAttemptHistory history =
        HiveLearningAttemptHistory(box);

    expect(await history.getAll(), isEmpty);
  });

  test('повреждённые записи пропускаются', () async {
    final Box box = await openProfileBox();
    await box.put(ProfileKeys.learningAttemptHistory, <Map<String, Object?>>[
      <String, Object?>{
        'exerciseId': 'bread',
        'prompt': 'bread',
        'answer': 'хлеб',
        'expectedAnswers': <String>['хлеб'],
        'isCorrect': true,
        'attemptedAt': DateTime(2026, 12, 26, 12).millisecondsSinceEpoch,
      },
      // Битая: isCorrect не bool.
      <String, Object?>{
        'exerciseId': 'river',
        'prompt': 'river',
        'answer': 'река',
        'expectedAnswers': <String>['река'],
        'isCorrect': 'yes',
        'attemptedAt': DateTime(2026, 12, 26, 13).millisecondsSinceEpoch,
      },
      // Битая: expectedAnswers содержит не строку.
      <String, Object?>{
        'exerciseId': 'moon',
        'prompt': 'moon',
        'answer': 'луна',
        'expectedAnswers': <Object>['луна', 42],
        'isCorrect': false,
        'attemptedAt': DateTime(2026, 12, 26, 14).millisecondsSinceEpoch,
      },
      // Не Map вовсе.
      'garbage',
    ]);

    final HiveLearningAttemptHistory history = HiveLearningAttemptHistory(box);
    final List<LearningExerciseRecord> records = await history.getAll();

    expect(records, hasLength(1));
    expect(records.single.exerciseId, 'bread');
  });

  test('лимит: старейшие записи удаляются', () async {
    final Box box = await openProfileBox();
    final HiveLearningAttemptHistory history = HiveLearningAttemptHistory(box);

    final DateTime base = DateTime(2026, 12, 26, 12);
    for (int i = 0; i < HiveLearningAttemptHistory.maxRecords + 10; i++) {
      await history.append(
        recordAt(base.add(Duration(seconds: i)), exerciseId: 'word$i'),
      );
    }

    final List<LearningExerciseRecord> records = await history.getAll();
    expect(records, hasLength(HiveLearningAttemptHistory.maxRecords));
    expect(
      records.first.exerciseId,
      'word10',
    );
    expect(records.last.exerciseId, 'word${HiveLearningAttemptHistory.maxRecords + 9}');
  });
}
