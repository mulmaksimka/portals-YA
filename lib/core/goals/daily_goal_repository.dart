// Интерфейс идемпотентного создания цели (INC-055, пакет «№53–56»).
//
// Реализация не создаётся в этом пакете: существующая система целей
// (lib/core/game/daily_goal_service.dart) уже пишет в профиль через
// собственный ключ Hive. Автоматическое создание цели — отдельный
// шаг после сверки с текущим хранилищем; контракт создаётся, чтобы
// предупредить конфликты при параллельных запусках.

import 'daily_goal.dart';

abstract interface class DailyGoalRepository {
  Future<DailyGoal?> findByDay(DateTime day);

  Future<void> createIfAbsent(DailyGoal goal);
}
