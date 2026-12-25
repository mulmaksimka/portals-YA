// Начальный каталог достижений (INC-056, пакет «№53–56»).
//
// Начальный каталог: не изменять на лету и не хранить
// локализованные строки в Hive.
//
// После PRE-CI-001 (REVIEW-001) конструктор AchievementDefinition
// лишился const (runtime-валидация), поэтому каталог больше не
// compile-time const: он неизменяем в рантайме через List.unmodifiable.

import 'achievement_definition.dart';

final List<AchievementDefinition> defaultAchievements =
    List<AchievementDefinition>.unmodifiable(
  <AchievementDefinition>[
  AchievementDefinition(
    id: 'first_session',
    title: 'Первый шаг',
    description: 'Завершите первую учебную сессию',
    conditionType: AchievementConditionType.completedSessions,
    threshold: 1,
  ),
  AchievementDefinition(
    id: 'ten_sessions',
    title: 'Регулярность',
    description: 'Завершите 10 учебных сессий',
    conditionType: AchievementConditionType.completedSessions,
    threshold: 10,
  ),
  AchievementDefinition(
    id: 'hundred_correct',
    title: 'Точная практика',
    description: 'Дайте 100 правильных ответов',
    conditionType: AchievementConditionType.correctAnswers,
    threshold: 100,
  ),
  AchievementDefinition(
    id: 'seven_active_days',
    title: 'Неделя практики',
    description: 'Занимайтесь в течение 7 активных дней',
    conditionType: AchievementConditionType.activeDays,
    threshold: 7,
  ),
  AchievementDefinition(
    id: 'seven_day_streak',
    title: 'Серия',
    description: 'Поддерживайте серию 7 дней подряд',
    conditionType: AchievementConditionType.currentStreak,
    threshold: 7,
  ),
],
);
