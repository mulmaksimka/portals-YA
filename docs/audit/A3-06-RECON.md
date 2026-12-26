# A3-06 — Разведка перед миграцией идентификаторов слов (п. 221 ТЗ, schemaVersion 2 WordSense)

Дата: 27.12.2026 (HEAD 2c74e2e, v0.19.71+104). Это КАРТА, а не реализация — подготовка к большому пакету этапа 4.

## Проблема
Сейчас идентификатор слова = английское написание (`SprintWord.en`). ТЗ запрещает его как единственный идентификатор: одно английское слово может иметь несколько значений («одно значение = один контекст»), а `acceptedAnswers` относятся к конкретному смыслу.

## Карта точек использования (полный grep по lib/)
1. Запись попыток — `lib/features/statistics/learning_attempt_history.dart`: ключ `exerciseId` (строка), пишется из 10 экранов.
2. Точки записи `exerciseId: round.word.en` (по одной на каждый экран):
   - `lib/features/worlds/boss/boss_screen.dart:96`
   - `lib/features/worlds/village/raid_screen.dart:187`
   - `lib/features/worlds/village/error_review_training_screen.dart:103`
   - `lib/features/worlds/village/sniper_screen.dart:128`
   - `lib/features/worlds/village/recall_training_screen.dart:92`
   - `lib/features/worlds/village/shadow_screen.dart:127`
   - `lib/features/worlds/village/word_eater_screen.dart:105`
   - `lib/features/worlds/village/arcade_sprint_screen.dart:206`
   - `lib/features/worlds/scout/scout_screen.dart:109`
   - `lib/features/dictionary/repeat_game_screen.dart:94`
3. Чтение/группировка попыток — `lib/features/statistics/error_review_screen.dart` (группировка по `exerciseId`, список слов для тренировки), `lib/core/learning/error_review.dart:68` (передача `latest.exerciseId`).
4. Движок урока — `lib/core/learning/learning_session_engine.dart:57` (`exercise.id`).
5. SM-2 повторения: `store.scoutDueWords(pool: ...)` возвращает `List<String>` (английские слова), передаётся как `dueWords` в сборщики раундов (`training_data.dart:115,125`); используется в scout_screen, repeat_game_screen, error_review_training, world_map (счётчик).
6. AnswerChecker — проверка ответа идёт по `word.ru`/`acceptedAnswers` конкретного смысла (уже хорошо), но_acceptedAnswers в контенте привязаны к `en`-ключу словаря.

## Что хранится в профиле по идентификаторам слов
- история повторений SM-2 (per-слово интервалы/ease — по `en`-строке);
- история попыток (`learningAttemptHistory` — `exerciseId`);
- статистика активности (`LearningActivityRecord` — только счётчики, идентификатор не влияет на миграцию, но exerciseId внутри записи остаётся историческим).

## Предлагаемая схема (для следующего пакета, обсуждаемая)
- Новый стабильный идентификатор слова: `String wordId` из контента (например, `"<level>:<en>"` или hash контент-записи) — генерируется валидатором контента, чтобы одинаковые `en` в разных уровнях различались.
- `WordSense`: `en`, `id`, список смыслов (`ru`, транскрипция, acceptedAnswers на смысл).
- Миграция: kProfileSchemaVersion 3 → 4 (сверить текущую актуальную версию перед началом), конвертация старых ключей SM-2 и attempt-записей по паритету (en + уровень → новый id), откат запрещён, тесты миграции M41-13+.
- Точки перехода: 10 экранов заменяют `round.word.en` на `round.word.id` (один типизированный источник — village_models), `buildTrainingRounds/dueWords` — на `List<String>` id, `error_review` — по id с отображением в en/ru для UI.

## Риски
- Пользователи с накопленной историей: миграция должна сохранить SM-2-интервалы и статистику; потеря истории = потеря расписания повторений (критично по ТЗ).
- Контент-зависимость: id генерируется при загрузке контента; смена контента не должна менять id (детерминированная генерация от стабильных полей).
- Объём: ~12 точек + 2 хранилища + миграция + тесты; оценивать как крупный пакет (несколько шагов).

## Рекомендация Clipia (27.12)
Не начинать миграцию параллельно с наблюдаемым тестированием владельца; сначала дешёвые закрытия аудита (A3-02/05/09/12 — выполнены этим шагом), A3-06 — следующий большой этап после стабилизации.
