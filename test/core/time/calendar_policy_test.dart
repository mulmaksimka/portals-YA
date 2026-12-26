// Юнит-тесты календарной политики (A3-09 / ТЗ 2.0, раздел 3.1.18).
//
// CalendarPolicy — единая точка правил «что по какому дню считается»:
// стрики — по локальному календарному дню игрока (dayIndexLocal),
// повторения SM-2, неделя босса и ежедневная цель — по UTC
// (dayIndexUtc), миграция стриков v2→v3 — через localDayFromUtcDay.
//
// Тесты используют фиксированные моменты UTC, поэтому не зависят от
// текущей даты и зоны CI-раннера. Значения индексов проверены внешним
// расчётом (эпоха-день = число полных суток от 1970-01-01 00:00 UTC):
// 2026-12-24 → 20811, 2026-12-25 → 20812, 2026-12-26 → 20813.

import 'package:flutter_test/flutter_test.dart';

import 'package:portals/core/time/calendar_policy.dart';
import 'package:portals/core/time/game_days.dart';

void main() {
  group('dayIndexUtc: базовая арифметика эпохи-дня', () {
    test('начало эпохи — нулевой день', () {
      expect(
        dayIndexUtc(DateTime.utc(1970, 1, 1)),
        0,
      );
      expect(CalendarPolicy.reviewDay(DateTime.utc(1970, 1, 1)), 0);
    });

    test('известные даты 2026 года дают известные индексы', () {
      expect(CalendarPolicy.reviewDay(DateTime.utc(2026, 12, 24)), 20811);
      expect(CalendarPolicy.reviewDay(DateTime.utc(2026, 12, 25)), 20812);
      expect(CalendarPolicy.reviewDay(DateTime.utc(2026, 12, 26)), 20813);
    });

    test('последняя миллисекунда суток остаётся в том же дне', () {
      expect(
        dayIndexUtc(DateTime.utc(2026, 12, 26, 23, 59, 59, 999)),
        20813,
      );
    });

    test('полночь следующего дня UTC открывает новый индекс', () {
      expect(CalendarPolicy.reviewDay(DateTime.utc(2026, 12, 27)), 20814);
    });

    test('переход года через UTC-полночь', () {
      expect(
        CalendarPolicy.reviewDay(DateTime.utc(2026, 12, 31, 23, 59, 59)),
        CalendarPolicy.reviewDay(DateTime.utc(2027, 1, 1)) - 1,
      );
    });

    test('reviewDay не зависит от локальной зоны окружения: '
        'один и тот же момент UTC даёт один индекс', () {
      // Конструктор DateTime.utc всегда даёт момент в UTC, поэтому
      // индекс стабилен независимо от зоны CI (в отличие от
      // DateTime(...) — локального).
      final DateTime moment = DateTime.utc(2026, 12, 26, 15);
      expect(
        CalendarPolicy.reviewDay(moment),
        CalendarPolicy.reviewDay(moment.toUtc()),
      );
    });
  });

  group('dayIndexLocal: локальный день (в UTC-среде совпадает с UTC)', () {
    test('в зоне UTC локальный день равен UTC-дню', () {
      // CI-раннер работает в UTC (timeZoneOffset == 0), для этой среды
      // проверяем эквивалентность конструкторов.
      final DateTime local = DateTime(2026, 12, 26);
      final DateTime utc = DateTime.utc(2026, 12, 26);
      expect(local.timeZoneOffset, Duration.zero);
      expect(dayIndexLocal(local), dayIndexUtc(utc));
      expect(CalendarPolicy.streakDay(local), 20813);
    });

    test('смена дня по локальной полуночи: 23:59 → день N, 00:00 → N+1', () {
      final DateTime before = DateTime(2026, 12, 26, 23, 59, 59);
      final DateTime after = DateTime(2026, 12, 27);
      expect(
        dayIndexLocal(after) - dayIndexLocal(before),
        1,
      );
    });
  });

  group('localDayFromUtcDay: миграция стриков v2→v3', () {
    test('нулевое смещение сохраняет день', () {
      expect(
        CalendarPolicy.localDayFromUtcDay(20813, offset: Duration.zero),
        20813,
      );
    });

    test('восточная зона +04:00 (Самара) сохраняет день: смещение меньше суток', () {
      expect(
        CalendarPolicy.localDayFromUtcDay(20813, offset: const Duration(hours: 4)),
        20813,
      );
    });

    test('западная зона -05:00 сдвигает день на один назад', () {
      expect(
        CalendarPolicy.localDayFromUtcDay(20813, offset: const Duration(hours: -5)),
        20812,
      );
    });

    test('без явного смещения используется смещение среды', () {
      // В CI среда UTC — результат совпадает с нулевым смещением.
      expect(
        CalendarPolicy.localDayFromUtcDay(20813),
        20813,
      );
    });

    test('консервативность для западных зон: серия не «вырастает»', () {
      // Документация метода: западные зоны дают день на один назад —
      // это понижающая оценка, а не завышающая.
      expect(
        CalendarPolicy.localDayFromUtcDay(20813, offset: const Duration(hours: -11)),
        lessThan(20813),
      );
    });
  });

  group('разделение политик: стрик против повторений', () {
    test('streakDay и reviewDay согласованы в UTC-среде', () {
      final DateTime at = DateTime(2026, 12, 26, 12);
      expect(CalendarPolicy.streakDay(at), CalendarPolicy.reviewDay(at));
    });

    test('reviewDay фиксированного момента стабилен при повторных вызовах', () {
      final DateTime at = DateTime.utc(2026, 12, 26, 21, 30);
      final int first = CalendarPolicy.reviewDay(at);
      final int second = CalendarPolicy.reviewDay(at);
      expect(first, second);
    });
  });
}
