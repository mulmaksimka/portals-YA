// Регрессионные тесты валидации записи статистики (PRE-CI-001, FIX-A03).
//
// REVIEW-002: генеративный const-конструктор не мог иметь исполняемое
// тело; const снят, runtime-валидация сохранена и фиксируется тестами.

import 'package:flutter_test/flutter_test.dart';
import 'package:portals/core/statistics/learning_activity_record.dart';

LearningActivityRecord _valid({String id = 'record_01'}) {
  return LearningActivityRecord(
    id: id,
    startedAt: DateTime(2026, 12, 25, 10),
    completedAt: DateTime(2026, 12, 25, 11),
    totalExercises: 10,
    correctAnswers: 8,
  );
}

void main() {
  group('LearningActivityRecord: валидация конструктора', () {
    test('PRE-009: принимает корректные данные', () {
      final LearningActivityRecord record = _valid();

      expect(record.id, 'record_01');
      expect(record.wrongAnswers, 2);
      expect(record.accuracy, closeTo(0.8, 0.0001));
    });

    test('PRE-015: пустой ID отклоняется', () {
      expect(() => _valid(id: ''), throwsArgumentError);
    });

    test('PRE-010: отрицательное количество упражнений отклоняется', () {
      expect(
        () => LearningActivityRecord(
          id: 'record_01',
          startedAt: DateTime(2026, 12, 25, 10),
          completedAt: DateTime(2026, 12, 25, 11),
          totalExercises: -1,
          correctAnswers: 0,
        ),
        throwsArgumentError,
      );
    });

    test('PRE-011: отрицательное количество правильных ответов отклоняется', () {
      expect(
        () => LearningActivityRecord(
          id: 'record_01',
          startedAt: DateTime(2026, 12, 25, 10),
          completedAt: DateTime(2026, 12, 25, 11),
          totalExercises: 10,
          correctAnswers: -1,
        ),
        throwsArgumentError,
      );
    });

    test(
      'PRE-012: правильных больше общего количества упражнений отклоняется',
      () {
        expect(
          () => LearningActivityRecord(
            id: 'record_01',
            startedAt: DateTime(2026, 12, 25, 10),
            completedAt: DateTime(2026, 12, 25, 11),
            totalExercises: 10,
            correctAnswers: 11,
          ),
          throwsArgumentError,
        );
      },
    );

    test('PRE-013: completedAt раньше startedAt отклоняется', () {
      expect(
        () => LearningActivityRecord(
          id: 'record_01',
          startedAt: DateTime(2026, 12, 25, 11),
          completedAt: DateTime(2026, 12, 25, 10),
          totalExercises: 10,
          correctAnswers: 8,
        ),
        throwsArgumentError,
      );
    });

    test('PRE-014: нулевая активность возвращает accuracy = 0', () {
      final LearningActivityRecord record = LearningActivityRecord(
        id: 'record_01',
        startedAt: DateTime(2026, 12, 25, 10),
        completedAt: DateTime(2026, 12, 25, 11),
        totalExercises: 0,
        correctAnswers: 0,
      );

      expect(record.accuracy, 0);
    });
  });
}
