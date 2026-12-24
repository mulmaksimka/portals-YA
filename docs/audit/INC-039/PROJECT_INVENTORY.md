# INC-039 — Project Inventory

## Git / версия

- Repository: mulmaksimka/portals-YA, branch main, commit 5c60a4f0 («v20fix2», 2026-12-24 22:19 UTC; CI run #44 SUCCESS).
- Версия приложения на срезе: 0.19.21+48 (pubspec = version.dart = widget_test, синхронно).
- Веток инкрементов не создаём (одна ветка main, один коммит на инкремент — рабочая практика владельца).
- Незакоммиченные изменения: интеграция ведётся через канонические архивы; прямых правок в рабочей копии не производилось.

## Окружение

- Dart SDK: `>=3.4.0 <4.0.0` (pubspec.yaml, environment)
- Flutter SDK: определяется окружением CI (в репо не зафиксирован) — UNKNOWN
- FVM: не используется
- android/ и integration_test/ в репо отсутствуют — норма проекта (сборка через CI, android генерируется там)
- Платформы: Android (supportedPlatform = 'Android', AppVersion)

## Зависимости (ключевые)

- flutter_riverpod ^2.5.1; hive; flutter_local_notifications (требует desugaring-шаг в build.yml — обязателен, пока пакет присутствует); dart SDK 3.4+.

## Структура (2 уровня)

- lib/core: storage (профиль/миграции), game (снимок, репозиторий, координатор, контроллер, failure, daily goal, boss), time (calendar_policy), review (SM-2), reward, notifications, sound, speech, dictionary, theme, ui
- lib/data: справочники контента
- lib/features: dictionary, hero, home, onboarding (placement, splash), profile, settings, social, worlds
- test: 15 файлов, 170 тест-методов

## Точки входа и порядок инициализации

lib/main.dart: Hive.initFlutter → открытие боксa profile → ProfileLogic (напоминания) → ProviderScope → Splash (канонический сплэш v5, буквы вылетают ИЗ портала). ProviderScope без overrides (профильная политика подключается на INC-045).

## Конфигурация сборки

- .github/workflows/build.yml — v19 (9 450 байт), шаги: Проверка кода (analyze + test), Сборка APK, Релиз; versionCode = run_number.
- Flavors: нет.

## Документация до INC-039

docs/: DECISIONS.md, PROJECT_STATUS.md, ROADMAP.md, RELEASE_CHECKLIST.md, PRIVACY_DATA_MAP.md, PORTALS_MASTER_PROMPT.md, PORTALS_TECHNICAL_SPEC.md, design.md, prompt.md. Эквивалентов STORAGE_SCHEMA и ARCHITECTURE_INVARIANTS не было — созданы в этом инкременте (перемещены в docs/storage/ и docs/architecture/).

## Что не входит в версию

Достижения, облако, бэкенд, социальный слой (за пределами заготовок lib/features/social), аналитика — согласно стратегии стабилизации отложены.
