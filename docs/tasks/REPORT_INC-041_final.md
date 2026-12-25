# REPORT INC-041 final

Статус: **IMPLEMENTED_PENDING_VERIFICATION** (PASS запрещён до зелёного
CI-прогона: часть обязательных runtime-gate недоступна локально).

## 1. Фактический HEAD

UNKNOWN: сборка v0.19.29+56 подготовлена по архиву v0.19.28+55
(md5 e49d5238dc850319f8dbd87b58147769) поверх запушенного владельцем
коммита v0.19.27 (run #49). Коммит INC-041 выполняет владелец (GitKraken).
git rev-parse HEAD — NOT_RUN (нет git в среде сборки).

## 2. Базовая версия

v0.19.28+55 → v0.19.29+56 (pubspec, version.dart patch=29/build=56,
widget_test v0.19.29 — бамп синхронный).

## 3. Изменённые файлы

- lib/core/storage/profile_migrations.dart (переписан)
- lib/main.dart (перехват ошибки, минимальный экран)
- test/core/storage/profile_migrations_test.dart (переписан, M41-01..38)
- docs/storage/STORAGE_SCHEMA.md
- docs/storage/MIGRATION_MATRIX.md
- docs/storage/DATA_OWNERSHIP.md
- docs/audit/INC-039/RELEASE_BLOCKERS.md

## 4. Созданные файлы

- lib/core/storage/profile_migration_failure.dart
- test/core/storage/profile_migration_failure_test.dart
- test/core/storage/profile_migrations_hive_test.dart
- docs/tasks/INC-041.md
- docs/tasks/REPORT_INC-041_final.md

## 5. Описание реализации

См. docs/tasks/INC-041.md, раздел «Реализация» (кратко: строгая проверка
версии профиля, возобновляемая миграция стрика по backup, версия пишется
последней, типизированная ошибка, контролируемый экран старта).

## 6. Таблица M41-01..M41-38

- M41-01..05 (версии: новый профиль, без версии, v1, v2, v3): PASS стат.
- M41-06..15 (будущая/повреждённая версия): PASS стат.
- M41-16..24 (миграция стрика: отсутствие, конвертация, backup): PASS стат.
- M41-25..30 (прерывание и сбои): PASS стат.
- M41-31..38 (сохранность данных): PASS стат.
- Все статусы «стат.» = статическая реализация + эмуляция логики; финальное
  подтверждение — flutter test в CI (см. п. 3 команды).
- Hive-интеграционные M41-H-01..05: PASS стат.

## 7. Результаты команд

| Команда | Статус | Примечание |
|---|---|---|
| git status --short / git rev-parse HEAD | NOT_RUN | нет git в среде сборки |
| dart format --output=none --set-exit-if-changed | NOT_RUN | нет Dart SDK |
| flutter analyze | NOT_RUN | CI («Проверка кода») |
| flutter test (полный) | NOT_RUN | CI («Автотесты») |
| flutter build apk --debug | NOT_RUN | CI (сборка APK) |
| git diff --check | NOT_RUN | нет git в среде сборки |

## 8. Статус INC-040

v0.19.28+55: фикс M40-16 внедрён (типосохраняющая копия List<String>),
ждёт зелёного CI-прогона (run #50+). BLOCKER-1 не закрывался до прогона.

## 9. Состояние MIG-006, MIG-008, BLOCKER-4, BLOCKER-7

- MIG-006: FAIL → IMPLEMENTED_PENDING_VERIFICATION (INC-041).
- MIG-008: RISK → IMPLEMENTED_PENDING_VERIFICATION (INC-041).
- BLOCKER-4 (AUD-039-008): фикс внедрён; закрытие после зелёного CI.
- BLOCKER-7 (AUD-039-009): фикс внедрён; закрытие после зелёного CI.

## 10. Неподтверждённые пункты

- flutter analyze / flutter test / сборка APK — только в CI.
- Поведение экрана ошибки на реальном устройстве (визуальная приёмка
  владельца).
- M41-38 «сервисы не запускаются» подтверждено структурой main.dart
  (return до запуска сервисов); автоматизированного widget-теста старта
  нет — структура проверяется при runtime-прогоне.

## 11. Оставшиеся риски

- Offset миграции считается по зоне устройства на момент запуска;
  для игрока, сменившего зону между прерванной миграцией и повтором,
  локальный день может пересчитаться — backup защищает от двойной
  конвертации, значения остаются согласованными.
- Hive не транзакционен: при отключении питания между put возможна
  частичная запись — возобновление рассчитано на это (backup-first).
- Экран ошибки — минимальный; полировка UI вне границ INC-041.

## 11a. Дополнение: analyze-фикс (v0.19.30+57)

Run CI на v0.19.29: «Проверка кода» FAILED, 3 замечания (1 warning,
2 info — analyze с --fatal-infos):
- lib/main.dart:33 unused_catch_stack — в catch стек трассировки не
  использовался; стек-параметр удалён (cause/stackTrace хранятся внутри
  ProfileMigrationFailure);
- test/core/storage/profile_migrations_test.dart:64
  prefer_const_declarations — kWestOffset объявлена как const;
- test/core/storage/profile_migrations_test.dart:470
  no_leading_underscores_for_local_identifiers — локальная функция
  переименована из _boxWithManyKeys в boxWithManyKeys.

Логическая часть тестов не менялась. Финальная версия инкремента —
v0.19.30+57; команда пуша: «fix(analysis): address analyzer findings in
profile migration (INC-041)».

## 11b. Дополнение: фикс теста M41-27 (v0.19.31+58)

Run CI на v0.19.30: analyze зелёный; «Автотесты» 233 passed / 1 failed —
M41-27. Причина — дефект тестовой подстановки, не логики миграции:
failOnWriteNumber в _MemoryBox — абсолютный счётчик записей бокса, а не
счётчик на прогон миграции. Первый прогон M41-27 исчерпывает счётчик до 3
(сбой на записи версии), повторный прогон начинает со writeCount = 3 —
первая же запись снова падает, ожидаемый повтор не выполняется.
В M41-25/26 повтор проходит случайно из-за дрейфа счётчика.

Фикс: перед повторным прогоном в M41-25/26/27 сбрасывается
`box.failOnWriteNumber = null` (с комментарием-обоснованием).
Логика profile_migrations.dart не менялась. Команда пуша:
«fix(test): reset write-failure stub between migration runs (INC-041)».

## 11c. Дополнение: фикс пина таймзоны в M41-27 (v0.19.32+59)

Run на v0.19.31: analyze зелёный; «Автотесты» 233 passed / 1 failed —
M41-27, снова. Первая версия фикса (сброс failOnWriteNumber между
прогонами) была верной, но не единственной причиной. Настоящая причина
двойная: в первом прогоне M41-27 хелпер _migrateExpectFailure вызывался
без offset — миграция шла с timeZoneOffset: null, а на CI-раннере
(таймзона UTC) локальный день совпадает с UTC-днём: записывалось 20455
при ожидании kLocalDay = 20454. В M41-25/26 это не проявлялось: в их
первом прогоне запись streakLastDay падала и значение не записывалось.
Фикс: первый прогон M41-27 явно пинится на kWestOffset, как и повторный
(коммент с обоснованием). Остальные вызовы _migrateExpectFailure не
зависят от таймзоны раннера. Логика profile_migrations.dart не менялась.
Команда пуша: «fix(test): pin timezone offset in M41-27 interruption
test (INC-041)».

## 12. Готовность к INC-042

INC-042 (защита от повторных наград и консолидация реестра reward events)
может готовиться параллельно; включение в сборку — только после PASS
INC-041 в CI. Файлы INC-041 не пересекаются с зоной RewardService.
