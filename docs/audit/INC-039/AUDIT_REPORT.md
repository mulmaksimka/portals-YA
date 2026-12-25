> ИСТОРИЧЕСКИЙ документ (состояние на 24.12.2026, до INC-042). Формулировки о лимите 2000
> и обрезке истории наград описывают ситуацию ДО внедрения INC-042. После INC-042
> (v0.19.33+60) действует DEC-013 (APPROVED_INTERIM): реестр processedRewardEvents
> хранится без удаления ID. Актуальное состояние — docs/tasks/INC-042.md и DECISIONS.md.

# INC-039 — Final Audit Report

## 1. Execution status

- Status: AUDIT_PARTIAL (статический аудит завершён; runtime-проверки — NOT_RUN)
- Repository: mulmaksimka/portals-YA
- Branch: main
- Commit: 5c60a4f0 («v20fix2», 2026-12-24 22:19 UTC) — аудируемый срез
- Working tree: интеграция ведётся из канонических архивов; расхождений не обнаружено
- Application version: 0.19.21+48 (срез репо); пакет документации аудита — 0.19.23+50
- Flutter version: UNKNOWN (SDK ставит окружение CI; репо не фиксирует)
- Dart version: `>=3.4.0 <4.0.0` (pubspec.yaml)
- Android build environment: GitHub Actions, build.yml v19 (9 450 байт, канонический)

## 2. Executive summary

Продолжение разработки возможно; хранилище контролируемо, игровое ядро изолировано от UI (активный путь записи — легаси). Блокирующие проблемы стабилизации: TypeError при порченном schemaVersion (AUD-039-008), у снимка прогресса нет версии схемы (AUD-039-005), два несогласованных реестра событий наград (AUD-039-004), обрезка истории наград на 2000 записей снимает защиту от повторной выдачи (AUD-039-004, GAME-004). Первым — INC-040 (модель снимка с версией и политикой повреждённых значений).

## 3. Project inventory

Метод подсчёта: `find lib -name '*.dart'`, `grep -rhoE '(test|testWidgets)\(' test/`; исключений нет.

- Dart files (lib/): 70
- Модули: lib/core (storage, game, time, notifications, sound, speech, dictionary, theme, ui), lib/data, lib/features (dictionary, hero, home, onboarding, profile, settings, social, worlds)
- Test files: 15; тест-методов: 170
- Hive boxes: 1 (`profile`, Box<dynamic>, открыт в main.dart); TypeAdapter'ов нет
- Storage keys: 27 задокументированных ключей (docs/storage/STORAGE_SCHEMA.md)
- Schema versions: профиль v3 (kProfileSchemaVersion); снимок — без версии (дефект)
- Migration functions: migrateProfileBox (конвертация для версии <3), legacy-миграция снимка в репозитории
- Riverpod providers: 12
- Entry points: lib/main.dart (Hive init → ProfileLogic → ProviderScope → Splash)

## 4. Component status

| Component | Status | Path | Evidence | Notes |
|---|---|---|---|---|
| ProfileStore | Реализован | lib/core/storage/profile_store.dart (+logic, hive, inmemory) | инвентаризация | контракт + 2 реализации, паритет-тест |
| ProfileMigrations | Реализован | lib/core/storage/profile_migrations.dart | инвентаризация | v1→v2→v3; TypeError при порче версии (AUD-039-008) |
| PlayerProfile | NOT_FOUND | — | инвентаризация | единая модель не существует; данные разбиты по ключам |
| GameProgressSnapshot | Реализован | lib/core/game/game_progress_snapshot.dart | инвентаризация | без schemaVersion (AUD-039-005) |
| GameProgressRepository | Реализован | lib/core/game/game_progress_repository.dart | инвентаризация | очередь сериализации; UI не подключён |
| GameSessionCoordinator | Реализован | lib/core/game/game_session_coordinator.dart | инвентаризация | порог 80%, не подключён к UI |
| GameProgressController | Реализован | lib/core/game/game_progress_controller.dart | инвентаризация | AsyncNotifier, не подключён к UI |
| GameFailure | Реализован | lib/core/game/game_failure.dart | инвентаризация | используется репозиторием/контроллером |
| GameFailureMapper | Реализован | lib/core/game/game_failure.dart | инвентаризация | в том же файле |
| GameResult | Существует, НЕ используется | lib/core/game/game_result.dart | grep | №35 — решение владельца |
| GameProgressFacade | Существует, НЕ используется | lib/core/game/game_progress_facade.dart | grep | №36 — решение владельца |
| GameProgressFacadeProvider | Существует, НЕ используется | lib/core/game/game_facade_provider.dart | grep | №37 — решение владельца |
| PlacementTest | Реализован | lib/features/onboarding/placement/ | инвентаризация | экран + результат + банк вопросов |
| ReviewScheduler | Реализован | lib/core/game/review_scheduler.dart | инвентаризация | SM-2 на UTC |
| RewardService | Реализован | lib/core/game/reward_service.dart | инвентаризация | дедуп eventId, лимит 2000 |
| DailyGoal | Реализован | lib/core/game/daily_goal_service.dart | инвентаризация | легаси-сервис + поле снимка |
| Streak | Реализован | lib/core/time/calendar_policy.dart + profile_logic | инвентаризация | локальный день (решение владельца) |
| GameClock | NOT_FOUND | — | инвентаризация | время через CalendarPolicy/параметры; в тестах — подменяемые часы |
| LessonProgress | NOT_FOUND | — | инвентаризация | прогресс уроков = уровни (lvl{N}_done/stars) |

## 5. Diagnostic baseline

| Check | Status | Exit code | Details |
|---|---|---|---|
| Flutter analyze | PASS (CI) | 0 | run #44 (5c60a4f0) — зелёный |
| Flutter test | PASS (CI) | 0 | run #44 — зелёный |
| dart format check | NOT_RUN | — | не запускался ни локально, ни в CI |
| APK debug build | PASS (CI) | 0 | run #44 — артефакт собран |

Локально все проверки NOT_RUN (SDK недоступен в среде интеграции).

## 6. Confirmed findings

- P0: AUD-039-005 (снимок без версии схемы), AUD-039-004 (нет постоянного маркера одноразовой награды; два реестра).
- P1: AUD-039-008 (TypeError при порченном schemaVersion), AUD-039-001 (неиспользуемые слои №35–37 — решение владельца).
- P2: AUD-039-009 (повторная конвертация стрика при прерывании миграции), AUD-039-006 (легаси-путь записи вне очереди репозитория), AUD-039-007 (контракт missing/corrupted частичен), AUD-039-010 (две SM-2-системы — продуктовый вопрос).
- NOT_REPRODUCED: AUD-039-003 (исторический счётчик уроков не существовал в проекте).
- NOT_APPLICABLE→CONFIRMED_STATIC: AUD-039-002 (файл №35 интегрирован; перехват ArgumentError ограничен границей операций completeLesson/grantReward — остаточный риск P2). ИСПРАВЛЕНО 25.12.2026 по рецензии.

## 7. Unconfirmed risks

- Риск частичной награды (addXp + addCoins не атомарны) — задокументирован в коде; runtime не проверялся.
- Конкуренция реальных сценариев пользователя (фоновое напоминание + UI) — RISK.
- Поведение при реальном обновлении APK со старого релиза — NOT_RUN.

## 8. Storage assessment

- Current schema: профиль v3 — стрик по локальному дню; SM-2, неделя босса, snapshot — UTC (утверждённая политика).
- Historical schemas: v1 (без streakLastDay), v2 (стрик в UTC-днях), v3 (локальный день).
- Migration coverage: профиль — полностью; снимок — только legacy-read (без версии).
- Data ownership: docs/storage/DATA_OWNERSHIP.md.
- Write paths: два независимых пути — легаси (ProfileLogic/RewardService, 3 отдельные записи) и ядро (репозиторий, атомарная запись снимка); ядро к UI не подключено.
- Recovery policy: снимок различается по состояниям (обязательное требование INC-040): MISSING (нет ключа) / CORRUPTED (порченный, fromMap → null) / LEGACY (без версии) / SUPPORTED (текущая версия) / UNSUPPORTED_NEWER (версия выше — запрет перезаписи, DEC-003). Пересоздание из легаси-ключей допустимо ТОЛЬКО для MISSING и LEGACY — для CORRUPTED запрещено (риск откатa прогресса на легаси-данные, замечание рецензии №4). Порченная версия профиля сегодня → TypeError (дефект AUD-039-008; целевое поведение — контролируемая ошибка без записи, DEC-004).
- Newer schema behavior: профиль защищён (ранний return без записи); снимок не различает версии.

## 9. Game economy assessment

- Reward sources: RewardService.grant — lessonCompleted (25xp/10мон), questCompleted (40/15), wordLearned (5/1), dailyGoalCompleted (20/5) — RewardConfig.
- Idempotency mechanism: дедуп по eventId в processedRewardEvents (лимит 2000) + дублирующий реестр в снимке (синхронизация только при legacy-миграции).
- Concurrent writes: репозиторий сериализует load+write через _serialize (строки 65/79/144/187, сериализатор 381); легаси-путь вне очереди.
- Balance consistency: addXp и addCoins — две отдельные записи (риск частичной награды, коммент в коде).
- Permanent reward markers: отсутствуют (AUD-039-004).

## 10. FIX-001–FIX-013

REQUIREMENT_MISSING: исходные формулировки не найдены в доступных ТЗ (grep по docx — 0 совпадений). Направления проверок и план сверки — docs/audit/INC-039/FIX_MATRIX.md.

## 11. Release readiness

- Storage readiness: CONDITIONAL (профиль стабилен; снимок требует версии и политики порчи).
- Gameplay readiness: активный учебный цикл работает (легаси-путь); ядро к UI не подключено — планово (INC-045+).
- Testing readiness: 170 тестов, CI зелёный; сценариев повреждённых данных нет (A3-05).
- Android build readiness: PASS (CI #44).
- Offline readiness: PASS по архитектуре (Hive — единственный стор, сети в критическом пути нет).
- Final decision: NO_GO для стабилизационного релиза до закрытия блокеров из RELEASE_BLOCKERS.md; текущая ветка работоспособна (зелёный CI).

## 12. Recommended next increment

- Increment: INC-040 — Game Progress Model.
- Objective: снимок со schemaVersion и явной политикой отсутствующих/повреждённых/неизвестных значений.
- Files to modify: lib/core/game/game_progress_snapshot.dart (+новый тест-файл).
- Files not to modify: UI, легаси-сервисы, существующие ключи.
- Required tests: порча каждого поля, неизвестные поля, версия выше/ниже текущей, идемпотентность.
- Expected risks: несовместимость toMap/fromMap со старыми снимками — закрывается миграцией снимка в INC-041.
- Acceptance criteria: Gate 40→41 из мастер-инструкции.
- Rollback strategy: INC-040 меняет СУЩЕСТВУЮЩИЙ файл game_progress_snapshot.dart — откат возможен только обратным патчем (восстановление предыдущего состояния изменённых файлов), не удалением. Записи нового формата в production до готовности совместимого механизма хранения не производится (последняя строка списка «не делать» INC-040). После первого запуска миграции снимка откат формата данных запрещён без стратегии совместимости.

## 13. Open questions

1. FIX-001–013 — нужны исходные формулировки (REQUIREMENT_MISSING) или подтверждение, что FIX-память не сохранилась.
2. Судьба №35–37: удалить отдельным инкрементом? (до решения не трогать).
3. GAME-010: XP за повторное прохождение — закрепить решение в docs/DECISIONS.md.
4. Консолидация двух SM-2-систем (scout/repeats vs reviewCards).
5. Политика неизвестных полей снимка (MIG-013) — сохранять или отбрасывать.

## 14. Changed files

- Созданы: AGENTS.md, docs/tasks/INC-039.md, docs/storage/MIGRATION_MATRIX.md, docs/storage/DATA_OWNERSHIP.md, docs/architecture/MODULE_MAP.md, docs/audit/INC-039/* (6 файлов).
- Перенесены/дополнены: docs/storage/STORAGE_SCHEMA.md (из docs/), docs/architecture/ARCHITECTURE_INVARIANTS.md (из docs/, дополнен маппингом INV-*), docs/PROJECT_STATUS.md (обновлён).
- Production files changed by audit: none. Test files: none. Dependencies: none.

## 15. Final verification

Режим READ-ONLY соблюдён: production-код и тесты не тронуты; дифф = документация + бамп версии (разрешён владельцем).
