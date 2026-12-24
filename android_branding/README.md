# Фирменная графика Portals

Эта папка — «слой» фирменных ресурсов поверх папки `android/`, которую
CI генерирует командой `flutter create`. Генерируется дефолтная белая
иконка Flutter и белый сплэш — поверх них наш CI кладёт ресурсы из
`android_branding/res/` в `android/app/src/main/res/` (см. шаг
«Применить фирменные иконки и тёмный сплэш» в
`.github/workflows/build.yml`).

## Что внутри res/

- `mipmap-{mdpi,hdpi,xhdpi,xxhdpi,xxxhdpi}/ic_launcher.png` — обычная
  иконка (48/72/96/144/192 px).
- `mipmap-*/ic_launcher_background.png` и `ic_launcher_foreground.png` —
  слои адаптивной иконки (108/162/216/324/432 px).
- `mipmap-anydpi-v26/ic_launcher.xml` — сборка адаптивной иконки
  (Android 8+): фон + передний слой.
- `drawable/launch_background.xml` и `drawable-v21/launch_background.xml` —
  тёмный сплэш-фон `#101020` для Android до 12.
- `values-v31/styles.xml` — сплэш Android 12+ (Splash Screen API):
  тёмный фон в тон темы, иконку по центру показывают сами системы.

Папку `android/` вручную не трогаем: CI каждый раз перегенерирует её и
заново применяет наш слой.

## Прочее

- `branding/play_store_icon_512.png` — иконка 512×512 для будущей
  страницы в Google Play (в сборку APK не входит).
- Превью и исходники — на Яндекс Диске:
  https://disk.yandex.ru/d/bnGEnIk5c79ydA
