# PORTALS ENG — контракт хранения (STORAGE_SCHEMA)

**TASK ID:** T-A39-01 · **Статус:** PASS (инвентаризация по фактическому коду)
**База инвентаризации:** архив v0.19.21+48 (135 файлов; код == запушенному commit 2351eaa + фикс analyze info)
**Дата:** 25.12.2026 · **Режим:** аудит (production-код не изменялся)

Этот документ — источник истины о фактическом состоянии локального
хранилища проекта. Обязателен к прочтению перед любым изменением схемы
(INV-008). Обновляется при каждом изменении схемы хранения.

## 1. Основные факты хранилища

- Движок: **Hive** (hive_flutter). Единственный бокс: `profile`
  (`ProfileKeys.profileBoxName`), открывается в `main()` до `runApp`.
- Пользовательские TypeAdapter'ы не зарегистрированы: все значения —
  примитивные типы, `List`, `Map`. Изменение формата значения = изменение
  схемы, а не адаптера.
- Порядок запуска: `Hive.openBox(profile)` → `migrateProfileBox(box)` →
  восстановление напоминания → `runApp(ProviderScope(...))`.
- Прямых записей в Hive из UI нет (проверено grep'ом по `lib/features/`):
  все записи идут через `ProfileStore`/`ProfileLogic` или `GameProgressRepository`.

## 2. Версии схемы профиля

Текущая версия: `kProfileSchemaVersion = 3` (`profile_migrations.dart`).

| Версия | Когда | Что изменилось |
|---|---|---|
| 1 | сборки до шага 20 | без метки версии (значение по умолчанию 1) |
| 2 | шаг 20 | миграция уровня и рекордов, атомарные записи |
| 3 | шаг 24 | стрики переведены на локальный день: `streakLastDay` теперь индекс локального календарного дня, старое UTC-значение сохранено как архив |

Правила миграции (реализованы в `migrateProfileBox`):

1. Данные не удаляются молча: переносимое значение остаётся в боксе
   как архив (например, `streakLastDayUtcBackup`).
2. Каждый перенос — отдельный блок `if (version < N)`: обновление с любой
   старой версии проходит последовательные шаги.
3. Версия не понижается: при `storedVersion >= 3` миграция не запускается
   и номер не перезаписывается меньшим.

**Чтение версии — строго типизировано (INC-041):**
порядок проверки: `containsKey` → тип значения → диапазон. Записи вида
`box.get('schemaVersion') ?? 1` не используются: сохранённый null обязан
отличаться от отсутствующего ключа. Поведение (тесты M41-01..15):

| Значение `schemaVersion` | Результат |
|---|---|
| ключ отсутствует | исторический профиль v1, миграция до 3 |
| int 1 или 2 | миграция до 3 |
| int 3 | завершение без записи |
| int > 3 | `ProfileMigrationFailure(unsupportedSchemaVersion)`, без записи |
| int 0 или отрицательное | `ProfileMigrationFailure(corruptedSchemaVersion)`, без записи |
| null / String / bool / double (вкл. 2.0) / NaN / Infinity | `ProfileMigrationFailure(corruptedSchemaVersion)`, без записи |

Закрывает AUD-039-008 (ранее нечисловая порча давала TypeError на старте).

**Возобновляемая миграция стрика v2 → v3 (INC-041):**
источник истины — архив `streakLastDayUtcBackup`. Обязательный порядок
записи: 1) backup исходного UTC-дня, 2) локальное значение
`streakLastDay`, 3) `schemaVersion = 3` последней. Существующий корректный
backup не перезаписывается; прерванная миграция возобновляется
идемпотентно и не конвертирует уже локальный день повторно
(AUD-039-009, тесты M41-25..28, M41-H-01). Hive не транзакционен —
`box.put` не атомарны; инкремент не заявляет транзакционности,
гарантируется только безопасный повторный запуск. Отсутствующий и
нулевой `streakLastDay` (контракт StreakState: 0 — «тренировок ещё не
было») конвертации не требуют — фиктивный день не создаётся (M41-16).
Повреждённый день или backup — контролируемая ошибка без записи
(M41-20/21), данные не стираются и не перезаписываются.

**Обработка ошибки при старте (INC-041):**
`main()` перехватывает `ProfileMigrationFailure` и открывает минимальный
контролируемый экран ошибки; ReminderService и обычный `runApp` не
запускаются. Кнопка повторной попытки допустима только для
storageRead/storageWrite. Автоматический сброс профиля, очистка box,
удаление ключей и возврат к placement test запрещены.

## 3. Полный реестр ключей бокса `profile`

Типы значений — как фактически хранятся в Hive.

| Ключ | Тип | Пишет (ответственный) | Читает | Примечание |
|---|---|---|---|---|
| `schemaVersion` | `int` | `migrateProfileBox` | `migrateProfileBox` (старт) | см. находку выше |
| `streakLastDayUtcBackup` | `int` (UTC epoch-day) | только миграция v3 | никто | архив по правилу 1 |
| `placementDone` | `bool` | `ProfileLogic.savePlacement/resetPlacement` | экраны онбординга | |
| `level` | `String` | `savePlacement/resetPlacement` | главная/мира | |
| `coins` | `int` | `ProfileLogic.addCoins` (вызывают `RewardService`, `saveBossVictory`, `saveLevelResult`, игровые экраны) | UI ресурсов; legacy-чтение репозитория | **легаси-счётчик**, дублируется со снимком |
| `xp` | `int` | `ProfileLogic.addXp` (те же вызывающие) | UI; legacy-чтение репозитория | **легаси-счётчик**, дублируется со снимком |
| `soundOn`, `voiceOn`, `shadowOn` | `bool` | set-методы `ProfileLogic` | экраны, аудио-сервисы | |
| `dialogDone` | `List<int>` (номера уровней) | `markDialogDone`, `awardDialog` | экраны квестов | |
| `legendary` | `List<String>` | `saveLevelResult(legendaryWord)` | экраны | |
| `lvl{N}_done` | `int` | `markSessionDone`, `saveLevelResult` | экраны уровней | составной ключ |
| `lvl{N}_stars` | `int` | `saveLevelResult` | экраны уровней | составной ключ |
| `best_lvl{N}_s{S}` | `int` | `saveLevelResult` | экраны уровней | составной ключ |
| `train_{mode}_lvl{N}` | `int` | `saveTrainingResult` | экраны тренировок | составной ключ |
| `streakCurrent`, `streakBest` | `int` | `_applyStreakTo` (внутри save-методов) | экраны | |
| `streakLastDay` | `int` — **локальный** день (`CalendarPolicy.streakDay`) | `_applyStreakTo` | стрик-логика | после миграции v3 |
| `reminderOn` | `bool` | `setReminderOn` | `ReminderService` на старте, настройки | |
| `reminderHour`, `reminderMinute` | `int` | `setReminderTime` | `ReminderService` | |
| `inventory` | `List<String>` (id предметов) | `ProfileLogic.addLootItem` | рейд/сумка | |
| `favorites` | `List<String>` (английские слова) | `ProfileLogic.toggleFavorite` | словарь | |
| `repeats` | `List<String>` | `ProfileLogic` (очередь повторений разведки) | разведка | **легаси SM-2**; параллель с `reviewCards` — открытая консолидация двух SM-2-систем (передана владельцу ранее) |
| `scout` | `Map<String, Map<String, num>>` (word → {n, ef, iv, due}) | `ProfileLogic.recordRepeat` | разведка | дни — **UTC** |
| `bossDoneDay` | `int` (UTC epoch-day) | `ProfileLogic.saveBossVictory` | boss-логика | |
| `reviewCards` | `Map<String, Map>` (word → `ReviewCard.toMap()`) | `ReviewScheduler` | планировщик | дни — UTC |
| `reviewQueue` | `List<String>` | `ReviewScheduler` / `enqueueForReview` | планировщик | |
| `processedRewardEvents` | `List<String>` (последние 2000 eventId) | `RewardService.grant` | `RewardService`; репозиторий читает **только** в legacy-миграции, отдельный ключ не пишет | **два реестра** дедупликации: этот ключ и снимок — см. риски |
| `completedLessonIds` | `List<String>` (id уроков) | `LessonCompletionService.complete` | lesson-логика, репозиторий (legacy-чтение) | счётчик уроков вычисляется из списка; отдельного счётчика в проекте никогда не было |
| `dailyGoalState` | `Map{dayKey:int, target:int, lessonIds:List}` | `DailyGoalService` | `DailyGoalService`, репозиторий (legacy-чтение) | день — **UTC epoch-day** |
| `gameProgressSnapshot` | `Map` (снимок, см. §4) | `GameProgressRepository._writeSnapshot` — **единственный** писатель | репозиторий | пока не подключён к UI |

## 4. Формат снимка `gameProgressSnapshot`

Актуальная схема — **v1** (`GameProgressSnapshot.currentSchemaVersion = 1`).
Версия снимка независима от версии профиля Hive и версии приложения.

`GameProgressSnapshot.toMap()` (с INC-040 всегда записывает v1):

```text
{
  'schemaVersion': 1,
  'xp': int >= 0,
  'coins': int >= 0,
  'completedLessonIds': List<String>,
  'processedRewardEvents': List<String>,
  'dailyGoal': { 'dayKey': int, 'target': int > 0, 'lessonIds': List<String> },
  'updatedAt': String (ISO-8601, UTC)
}
```

- Версия снимка задаётся ключом `schemaVersion` (INC-040, долг ARCH-004
  закрыт в модели; финальное закрытие BLOCKER-1 — после зелёного CI).
- **Исторический формат (условная v0)** — снимки без ключа
  `schemaVersion`: читаются, если все обязательные поля корректны.
  Явный `schemaVersion: 0` допустимой версией не считается.
- **Более новая схема** (`schemaVersion > 1`, строго int): снимок
  отклоняется `GameFailure(unsupportedSchema)` до чтения содержимого,
  данные в хранилище не изменяются, сброс не предлагается — предложение
  пользователю: обновить приложение.
- **Повреждённые данные** (нестрогая версия: null/bool/строка/double
  включая 1.0/0/отрицательные; неверный тип или значение любого
  обязательного поля; дробные/NaN/бесконечные xp и coins — без
  приведения через `toInt()`): `fromMap()` возвращает `null`, никакой
  нулевой прогресс и legacy-замена не подставляются (проверки в CI).
- **Неизвестные поля** сохраняются на верхнем уровне и внутри
  `dailyGoal`: null, bool, String, int, конечный double, List и Map со
  строковыми ключами (рекурсивно). Неподдерживаемый тип, нестроковый
  ключ карты, нечисловая бесконечность или цикл → снимок отклоняется
  (null), молчаливое отбрасывание расширения запрещено. Политика
  внедрена по решению §3 ТЗ INC-040; ревью владельца — DEC-002/DEC-003.
- Декодирование строгое; проверки явные, без широкого catch.
- `completedLessonIds`/`processedRewardEvents` хранятся как
  неизменяемые `Set` после чтения; непустой ID сохраняется буквально
  (пробелы по краям не удаляются); дубликаты сворачиваются.
- Чтение снимка запись не выполняет; запись v1 вместо исторического
  формата происходит при первой успешной изменяющей операции
  (переход формата INC-040). `updatedAt` нормализуется в UTC.

## 5. Legacy-миграция снимка в репозитории

Срабатывает **только если ключ `gameProgressSnapshot` отсутствует**
(отсутствие ≠ порча — INV-002). Источники:

- `xp`, `coins` — профильные ключи;
- `completedLessonIds`, `processedRewardEvents` — ключи сервисов;
- `dailyGoalState` — состояние ежедневной цели.

После миграции снимок записывается один раз и дальше живёт только
через репозиторий. Порченный снимок **не** заменяется пустым и **не**
мигрируется (INV-001): чтение завершается `GameFailure(corruptedProgress)`.
Отдельного счётчика завершённых уроков (поле из примечания патча №24) в
истории проекта не было — счётчик всегда вычислялся из списка ID.

## 6. Двойные пути записи (фактическое состояние)

Активный (используемый UI) путь завершения урока:

1. `LessonCompletionService.complete` → пишет `completedLessonIds`;
2. `RewardService.grant` → пишет `processedRewardEvents`, затем `addXp`,
   `addCoins` (тремя отдельными записями Hive).

Репозиторий/снапшот/контроллер (№24–№33) к экранам **не подключены** —
переход планируется отдельным инкрементом с полной заменой пути записи.
До этого момента источник истины — легаси-ключи.

## 7. Известные риски (подтверждены по коду)

- **ARCH-002:** `_trimEvents` (лимит 2000) может удалить старые eventId —
  теоретическая возможность повторного начисления после 2000 событий.
- **ARCH-004:** нет `schemaVersion` в снимке.
- **ARCH-008/EDU-005:** два источника прогресса (легаси-ключи и снимок) и
  два реестра событий наград (`processedRewardEvents` и
  `snapshot.processedRewardEvents`); синхронизация между ними — только
  односторонняя при legacy-миграции.
- **RISK-008:** два экземпляра `HiveProfileStore` над одним боксом
  (`main.dart` — напоминания; `game_providers.dart` — ядро). Ключи не
  пересекаются, потери обновлений не выявлены; консолидация — при
  подключении экранов.
- **Частичность награды** (комментарий в `reward_service.dart`): между
  отметкой события и начислением xp/coins нет атомарности; при сбое
  посередине награда может быть выдана частично. Осознанное решение MVP
  в пользу запрета двойной выдачи.

## 8. Политика времени

| Что | Часовой базис | Где определено |
|---|---|---|
| Стрики | локальный календарный день | `CalendarPolicy.streakDay` |
| Повторения (SM-2), босс, ежедневная цель | UTC epoch-day | `CalendarPolicy.reviewDay` |
| Напоминание | локальное время (hour/minute) | `ReminderService` |

`DateTime.now()` используется в 10 местах (profile_logic, calendar_policy,
daily_goal_service, game_progress_snapshot, reminder_service). Тестируемая
логика принимает передаваемый источник времени (`DateTime? now`), где это
уже реализовано.
