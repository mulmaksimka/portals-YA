// Hive-интеграционные тесты истории учебной активности (AUD-INTG-002).
//
// Реальный box на диске (как reward_service_hive_test): подстановка
// InMemory не проверяет фактическую сериализацию List<Map>, переживание
// close/reopen и пропуск повреждённых записей — это проверяем здесь.

import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:portals/core/statistics/learning_activity_record.dart';
import 'package:portals/core/storage/profile_keys.dart';
import 'package:portals/features/statistics/learning_activity_history.dart';

LearningActivityRecord recordAt(
  DateTime completedAt, {
  String? id,
  int total = 10,
  int correct = 8,
}) {
  return LearningActivityRecord(
    id: id ?? 'session:1:1:${completedAt.millisecondsSinceEpoch}',
    startedAt: completedAt,
    completedAt: completedAt,
    totalExercises: total,
    correctAnswers: correct,
  );
}

void main() {
  late Directory tempDir;

  setUp(() {
    tempDir = Directory.systemTemp.createTempSync('portals_learning_history');
    Hive.init(tempDir.path);
  });

  tearDown(() async {
    await Hive.close();
    if (tempDir.existsSync()) {
      tempDir.deleteSync(recursive: true);
    }
  });

  test('запись и чтение: append/getAll переживает close/reopen', () async {
    final Box box = await Hive.openBox(ProfileKeys.profileBoxName);
    final HiveLearningActivityHistory history =
        HiveLearningActivityHistory(box);

    final DateTime day1 = DateTime(2026, 12, 26, 10);
    final DateTime day2 = DateTime(2026, 12, 26, 18);

    await history.append(recordAt(day1, id: 'session:1:1:1'));
    await history.append(recordAt(day2, id: 'session:1:2:2'));

    final List<LearningActivityRecord> before = await history.getAll();
    expect(before.length, 2);
    expect(before[0].id, 'session:1:1:1');
    expect(before[1].totalExercises, 10);
    expect(before[1].correctAnswers, 8);

    await Hive.close();

    final Box reopened = await Hive.openBox(ProfileKeys.profileBoxName);
    final HiveLearningActivityHistory revived =
        HiveLearningActivityHistory(reopened);
    final List<LearningActivityRecord> after = await revived.getAll();
    expect(after.length, 2);
    expect(after[0].id, 'session:1:1:1');
    expect(after[1].completedAt, day2);
  });

  test('повреждённые записи пропускаются, валидные сохраняются', () async {
    final Box box = await Hive.openBox(ProfileKeys.profileBoxName);
    final HiveLearningActivityHistory history =
        HiveLearningActivityHistory(box);
    final DateTime day1 = DateTime(2026, 12, 26, 10);
    final LearningActivityRecord valid = recordAt(day1, id: 'session:1:1:1');

    await history.append(valid);
    final List<Object?> encoded = List<Object?>.of(
      (await box.get(ProfileKeys.learningActivityHistory) as List<Object?>),
    );

    await box.put(
      ProfileKeys.learningActivityHistory,
      <Object?>[
        'not-a-map',
        <String, Object?>{'id': 'broken'}, // нет обязательных полей
        <String, Object?>{
          // correct > total — валидация конструктора отбрасывает запись.
          'id': 'session:bad:1:2',
          'startedAt': day1.millisecondsSinceEpoch,
          'completedAt': day1.millisecondsSinceEpoch,
          'totalExercises': 5,
          'correctAnswers': 7,
        },
        ...encoded,
      ],
    );

    final List<LearningActivityRecord> records = await history.getAll();
    expect(records.length, 1);
    expect(records.single.id, 'session:1:1:1');
  });

  test('отсутствующий ключ и не-List значение — пустая история', () async {
    final Box box = await Hive.openBox(ProfileKeys.profileBoxName);
    final HiveLearningActivityHistory history =
        HiveLearningActivityHistory(box);

    expect(await history.getAll(), isEmpty);

    await box.put(ProfileKeys.learningActivityHistory, 'garbage');
    expect(await history.getAll(), isEmpty);
  });

  test('лимит: хранятся самые свежие maxRecords записей', () async {
    final Box box = await Hive.openBox(ProfileKeys.profileBoxName);
    final HiveLearningActivityHistory history =
        HiveLearningActivityHistory(box, maxRecords: 3);

    for (int i = 1; i <= 5; i++) {
      await history.append(
        recordAt(DateTime(2026, 12, 16 + i), id: 'session:1:1:$i'),
      );
    }

    final List<LearningActivityRecord> records = await history.getAll();
    expect(records.length, 3);
    // Старейшие (17 и 18 декабря) выброшены, остаются 19–21 декабря.
    expect(records[0].id, 'session:1:1:3');
    expect(records[2].id, 'session:1:1:5');
  });
}
