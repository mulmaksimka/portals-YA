# INC-039 — Test Baseline

## Объём

- Тестовых файлов: 15 (test/**_test.dart)
- Тест-методов: 170 (grep `test(`/`testWidgets(`; значение включает вложенные test-groups)
- Количество тестов по последнему опубликованному пушу (v20fix1): ~145 (публично видно по описанию сборок; точное число — только в логе CI)

## Категории (по составу)

- unit-логика (boss_fight, reward_service, player_progression, review_scheduler, calendar_policy, daily_goal, lesson_completion, snapshot, координатор);
- repository/serialization (game_progress_repository, snapshot, hive/inmemory паритет);
- Riverpod-состояние (game_providers, game_progress_controller);
- widget (widget_test — сплэш/навигация/настройки);
- миграции (profile_migrations — 4 теста).

## Baseline команд

| Проверка | Локально | CI |
|---|---|---|
| flutter analyze | NOT_RUN | PASS (run #44, 5c60a4f0) |
| flutter test | NOT_RUN | PASS (run #44) |
| dart format --output=none --set-exit-if-changed | NOT_RUN | НЕ выполняется в CI |
| flutter build apk --debug | NOT_RUN | CI собирает release-APK (PASS #44) |
| flutter clean / pub upgrade / dart fix --apply | — | ЗАПРЕЩЕНО (мастер-инструкция) |

## Критические сценарии без покрытия (A3-05 и др.)

1. Повреждённый профиль: нечисловая schemaVersion (крэш — AUD-039-008), порча каждого поля профиля.
2. Повреждённый/неизвестный снимок: неизвестные поля, версия выше/ниже (появится с INC-040).
3. Конкурентность: два параллельных завершения урока (координатор — есть тест; RewardService — нет).
4. Прерывание миграции v2→v3 (AUD-039-009).
5. Обновление APK поверх старой версии (MIG-015) — только ручная проверка.

## Правила

Регрессионные тесты исправленных дефектов добавляются сразу при исправлении (№43–44 — расширение покрытия). Ослаблять assertions запрещено.
