# MODULE_MAP — фактическая карта модулей (5c60a4f0)

## lib/core

| Модуль | Ответственность | Зависимости |
|---|---|---|
| core/storage | профиль: ProfileStore (контракт), ProfileLogic (логика, единственный экземпляр), HiveProfileStore, InMemoryProfileStore, ProfileMigrations, ProfileKeys | hive, riverpod |
| core/game | игровое ядро и экономика: snapshot, repository, координатор, контроллер, failure, daily_goal_service, boss_fight, провайдеры, ReviewScheduler (SM-2, UTC), RewardService (4 события, дедуп), RewardConfig | riverpod, storage |
| core/time | CalendarPolicy (стрики — локальный день; SM-2/босс — UTC) | — |
| core/notifications | напоминания (flutter_local_notifications → требует desugaring) | hive |
| core/sound, core/speech, core/dictionary, core/theme, core/ui | медиа, озвучка, справочник, тема, общие виджеты | — |

## lib/data

Контент (справочники уроков/слов). Стабильные идентификаторы уроков — требование EDU-006.

## lib/features

| Модуль | Примечание |
|---|---|
| onboarding | splash (канон v5, 28 235 байт), placement (входной тест) |
| worlds | уроки, тренировки, диалоговые квесты, босс, рейд, спринт; запись прогресса через ProfileLogic (легаси) |
| hero, home, profile, settings, dictionary, social | навигация и экраны; social — заготовка |

## Игровое ядро vs UI

Ядро (core/game) не подключено к экранам. Активный путь: экраны → LessonCompletionService → RewardService → ProfileLogic (3 отдельные записи Hive). Целевой путь (INC-045+): экраны → GameProgressController → координатор → репозиторий (атомарная запись снимка). Параллельное чтение обоих провайдеров запрещено (решение №31).

## Публичные приёмки ядра

GameProgressRepository (load/complete/погрешности как GameFailure), координатор (порог 80%), контроллер (AsyncNotifier, загрузка→запись→ошибка). UI должен подключаться только к gameProgressControllerProvider.
