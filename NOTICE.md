# NOTICE — сторонние материалы и лицензии Portals

Сводка источников и лицензий материалов и зависимостей приложения
Portals ENG. Это информационный файл проекта, а не юридический документ;
точные тексты лицензий смотрите в указанных файлах.

## Зависимости (pubspec.yaml)

| Пакет | Версия | Лицензия |
|---|---|---|
| flutter, flutter_test, flutter_lints | SDK Flutter | BSD 3-Clause («Flutter license» в каждом релизе SDK) |
| flutter_riverpod | ^2.5.1 | MIT |
| hive, hive_flutter | ^2.2.3 | Apache 2.0 |
| audioplayers | ^6.1.0 | MIT |
| flutter_tts | ^4.1.0 | MIT |
| flutter_local_notifications | ^17.2.4 | BSD 3-Clause |
| timezone | ^0.9.4 | MIT (включает базу данных часовых поясов IANA/tzdata) |
| file_picker | ^13.6.3 | MIT |

Полные тексты лицензий всех подключённых пакетов открываются в самом
приложении: «Настройки → О приложении → LICENSES» (Flutter
`showLicensePage`/`LicensePage` собирает их автоматически).

## Ассеты

| Материал | Расположение | Лицензия и источник |
|---|---|---|
| Звуковые эффекты (correct, wrong, chest, win, click) | `assets/sounds/` | CC0 1.0 Universal, свободные ассеты Kenney (kenney.nl); детали и источники — `assets/sounds/LICENSE.txt` |
| Шрифт Nunito | `assets/fonts/nunito.ttf` | SIL Open Font License 1.1; авторы The Nunito Project (github.com/googlefonts/nunito); текст лицензии — `assets/fonts/OFL.txt` |
| Фон сплэш-экрана и графика интерфейса | `assets/splash/`, иконки приложения | Внутренние ассеты проекта Portals (созданы для проекта) |
| Учебный контент Деревни (словарь, темы, квесты) | `assets/data/*.json` | Собственный контент проекта |

## Как проверять при добавлении новых материалов

- Любой сторонний ассет добавлять только со свободной лицензией
  (CC0/CC BY/OFL/MIT/Apache-2.0/BSD) и записью в этот файл;
  для CC BY — с указанием авторства здесь и в `assets/` рядом с файлом.
- Новая зависимость в `pubspec.yaml` — только под свободной лицензией,
  с пометкой в таблице выше.
- Полный чеклист — п. 1274 ТЗ 2.0 (`docs/PORTALS_TECHNICAL_SPEC.md`).
