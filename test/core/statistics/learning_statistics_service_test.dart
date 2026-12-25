// Тест статистики (INC-054, пакет «№53–56»).
//
// Импорты модулей дописаны при адаптации.

import 'package:flutter_test/flutter_test.dart';
import 'package:portals/core/statistics/learning_activity_record.dart';
import 'package:portals/core/statistics/learning_statistics_service.dart';
import 'package:portals/core/statistics/statistics_period.dart';

void main() {
  test('считает точность и активные дни', () {
    const service = LearningStatisticsService();

    final now = DateTime(2026, 1, 10, 12);

    final statistics = service.calculate(
      period: StatisticsPeriod.allTime,
      now: now,
      records: <LearningActivityRecord>[
        LearningActivityRecord(
          id: 'session-1',
          startedAt: DateTime(2026, 1, 8, 10),
          completedAt: DateTime(2026, 1, 8, 10, 15),
          totalExercises: 10,
          correctAnswers: 8,
        ),
        LearningActivityRecord(
          id: 'session-2',
          startedAt: DateTime(2026, 1, 9, 10),
          completedAt: DateTime(2026, 1, 9, 10, 15),
          totalExercises: 5,
          correctAnswers: 3,
        ),
      ],
    );

    expect(statistics.sessionsCompleted, 2);
    expect(statistics.totalExercises, 15);
    expect(statistics.correctAnswers, 11);
    expect(statistics.wrongAnswers, 4);
    expect(statistics.activeDays, 2);
    expect(statistics.accuracy, closeTo(11 / 15, 0.001));
  });

  // Дополнительный тест: серия активных дней и фильтр периода.
  test('считает текущую и максимальную серии, фильтрует период', () {
    const service = LearningStatisticsService();
    final now = DateTime(2026, 1, 10, 12);

    LearningActivityRecord session(
      int day, {
      int total = 4,
      int correct = 3,
    }) =>
        LearningActivityRecord(
          id: 'session-$day',
          startedAt: DateTime(2026, 1, day, 10),
          completedAt: DateTime(2026, 1, day, 10, 15),
          totalExercises: total,
          correctAnswers: correct,
        );

    final statistics = service.calculate(
      period: StatisticsPeriod.last7Days,
      now: now,
      records: <LearningActivityRecord>[
        session(9),
        session(10),
        session(2), // вне периода (7 дней)
      ],
    );

    expect(statistics.sessionsCompleted, 2);
    expect(statistics.activeDays, 2);
    expect(statistics.currentStreak, 2);
    expect(statistics.longestStreak, 2);
  });

  LearningActivityRecord record(String id, DateTime completedAt) =>
      LearningActivityRecord(
        id: id,
        startedAt: completedAt.subtract(const Duration(minutes: 15)),
        completedAt: completedAt,
        totalExercises: 1,
        correctAnswers: 1,
      );

  // STABILIZATION-002 (FIX-C01): окна — календарные локальные дни.
  test('today — календарный день, а не скользящее окно 24 часов', () {
    const service = LearningStatisticsService();
    final now = DateTime(2026, 1, 10, 12);

    final statistics = service.calculate(
      period: StatisticsPeriod.today,
      now: now,
      records: <LearningActivityRecord>[
        record('today-early', DateTime(2026, 1, 10, 0, 5)),
        // Ночь прошлых суток: в скользящее окно 24 часов попала бы,
        // в календарный today — нет.
        record('yesterday-evening', DateTime(2026, 1, 9, 23, 30)),
      ],
    );

    expect(statistics.sessionsCompleted, 1);
    expect(statistics.activeDays, 1);
    expect(statistics.currentStreak, 1);
  });

  test('last7Days — ровно 7 календарных дней (7-й входит, 8-й нет)', () {
    const service = LearningStatisticsService();
    final now = DateTime(2026, 1, 10, 12);

    final statistics = service.calculate(
      period: StatisticsPeriod.last7Days,
      now: now,
      records: <LearningActivityRecord>[
        // 7-й день от today включительно: 2026-01-04.
        record('d4', DateTime(2026, 1, 4, 10, 15)),
        // 8-й день: 2026-01-03 — вне окна.
        record('d3', DateTime(2026, 1, 3, 10, 15)),
      ],
    );

    expect(statistics.sessionsCompleted, 1);
    expect(statistics.activeDays, 1);
  });

  test('last7Days переходит через границу месяца и года', () {
    const service = LearningStatisticsService();
    final now = DateTime(2026, 1, 5, 12);

    final statistics = service.calculate(
      period: StatisticsPeriod.last7Days,
      now: now,
      records: <LearningActivityRecord>[
        // Декабрьская запись на границе года: входит.
        record('dec30', DateTime(2025, 12, 30, 10, 15)),
        record('dec29', DateTime(2025, 12, 29, 10, 15)),
      ],
    );

    expect(statistics.sessionsCompleted, 1);
    expect(statistics.activeDays, 1);
  });

  test('last30Days — ровно 30 календарных дней (30-й входит, 31-й нет)', () {
    const service = LearningStatisticsService();
    final now = DateTime(2026, 1, 10, 12);

    final statistics = service.calculate(
      period: StatisticsPeriod.last30Days,
      now: now,
      records: <LearningActivityRecord>[
        // 30-й день от today включительно: 2025-12-12.
        record('d30', DateTime(2025, 12, 12, 10, 15)),
        // 31-й: 2025-12-11 — вне окна.
        record('d31', DateTime(2025, 12, 11, 10, 15)),
      ],
    );

    expect(statistics.sessionsCompleted, 1);
    expect(statistics.activeDays, 1);
  });

  test('allTime — будущая запись не попадает (верхняя граница — текущий день)',
      () {
    const service = LearningStatisticsService();
    final now = DateTime(2026, 1, 10, 12);

    final statistics = service.calculate(
      period: StatisticsPeriod.allTime,
      now: now,
      records: <LearningActivityRecord>[
        record('past', DateTime(2025, 12, 31, 23, 30)),
        record('future', DateTime(2026, 1, 11, 10)),
      ],
    );

    expect(statistics.sessionsCompleted, 1);
    expect(statistics.activeDays, 1);
  });

  test('last7Days — серия на границе окна: longest ограничен окном', () {
    const service = LearningStatisticsService();
    final now = DateTime(2026, 1, 10, 12);

    final statistics = service.calculate(
      period: StatisticsPeriod.last7Days,
      now: now,
      records: <LearningActivityRecord>[
        // Цепочка 10 дней: окно last7Days обрезает её до 4–10 января.
        for (int day = 1; day <= 10; day++)
          record('d$day', DateTime(2026, 1, day, 10, 15)),
      ],
    );

    expect(statistics.sessionsCompleted, 7);
    expect(statistics.activeDays, 7);
    expect(statistics.currentStreak, 7);
    expect(statistics.longestStreak, 7);
  });
}
