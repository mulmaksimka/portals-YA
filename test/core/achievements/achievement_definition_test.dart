// Регрессионные тесты конструктора и каталога (PRE-CI-001, FIX-A01/A02).
//
// REVIEW-001: генеративный const-конструктор не мог иметь исполняемое
// тело; const снят, runtime-валидация сохранена. Каталог достижений
// стал runtime-неизменяемым (List.unmodifiable) — контракт фиксируется
// тестами ниже.

import 'package:flutter_test/flutter_test.dart';
import 'package:portals/core/achievements/achievement_definition.dart';
import 'package:portals/core/achievements/default_achievements.dart';

AchievementDefinition _valid({String id = 'first_session', int threshold = 1}) {
  return AchievementDefinition(
    id: id,
    title: 'Первый шаг',
    description: 'Завершите первую учебную сессию',
    conditionType: AchievementConditionType.completedSessions,
    threshold: threshold,
  );
}

void main() {
  group('AchievementDefinition: валидация конструктора', () {
    test('PRE-001: принимает корректный ID и положительный порог', () {
      final AchievementDefinition definition = _valid();

      expect(definition.id, 'first_session');
      expect(definition.threshold, 1);
    });

    test('PRE-002: пустой ID отклоняется', () {
      expect(() => _valid(id: ''), throwsArgumentError);
    });

    test('PRE-003: ID из пробелов отклоняется', () {
      expect(() => _valid(id: '   '), throwsArgumentError);
    });

    test('PRE-004: нулевой порог отклоняется', () {
      expect(() => _valid(threshold: 0), throwsArgumentError);
    });

    test('PRE-005: отрицательный порог отклоняется', () {
      expect(() => _valid(threshold: -1), throwsArgumentError);
    });
  });

  group('defaultAchievements: каталог', () {
    test('PRE-006: содержит пять существующих достижений', () {
      expect(
        defaultAchievements.map((AchievementDefinition item) => item.id),
        <String>[
          'first_session',
          'ten_sessions',
          'hundred_correct',
          'seven_active_days',
          'seven_day_streak',
        ],
      );
    });

    test('PRE-007: каталог не допускает модификации', () {
      expect(
        () => defaultAchievements.add(
          _valid(id: 'temporary'),
        ),
        throwsUnsupportedError,
      );
    });

    test('PRE-007b: каталог не допускает удаления', () {
      expect(
        () => defaultAchievements.removeAt(0),
        throwsUnsupportedError,
      );
    });

    // Каталог — именно List.unmodifiable (runtime-неизменяемый), а не
    // const-литерал: запись по индексу кидает UnsupportedError во время
    // выполнения, а не ошибку компиляции.
    test('PRE-007c: каталог не допускает записи по индексу', () {
      expect(
        () => defaultAchievements[0] = _valid(id: 'temporary'),
        throwsUnsupportedError,
      );
    });

    test('PRE-008: идентификаторы каталога уникальны', () {
      final List<String> ids = <String>[
        for (final AchievementDefinition item in defaultAchievements) item.id,
      ];
      expect(ids.toSet().length, ids.length);
    });
  });
}
