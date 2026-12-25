// Период статистики (INC-054, пакет «№53–56»).
//
// STABILIZATION-002 (FIX-C01, DEC-018): окна статистики — календарные
// дни по ЛОКАЛЬНОМУ времени: today — ровно один день; last7Days —
// 7 дней, включая текущий; last30Days — 30. Арифметика дней —
// календарная (конструктор DateTime с полем дня вне диапазона),
// инвариантна к переходам на летнее/зимнее время. allTime — null:
// сервис ограничивает окно верхней границей — текущим днём.

enum StatisticsPeriod {
  today,
  last7Days,
  last30Days,
  allTime,
}

extension StatisticsPeriodExtension on StatisticsPeriod {
  /// Начало окна (включительно) в календарных днях относительно
  /// [reference]; null — всё время ([StatisticsPeriod.allTime]).
  /// [reference] нормализуется до дня и здесь тоже: расширение защищено
  /// от прямого вызова со значением, содержащим время суток; сервис
  /// передаёт уже нормализованный referenceDay.
  DateTime? windowStart(DateTime reference) {
    final DateTime referenceDay =
        DateTime(reference.year, reference.month, reference.day);

    switch (this) {
      case StatisticsPeriod.today:
        return referenceDay;
      case StatisticsPeriod.last7Days:
        return DateTime(referenceDay.year, referenceDay.month,
            referenceDay.day - 6);
      case StatisticsPeriod.last30Days:
        return DateTime(referenceDay.year, referenceDay.month,
            referenceDay.day - 29);
      case StatisticsPeriod.allTime:
        return null;
    }
  }
}
