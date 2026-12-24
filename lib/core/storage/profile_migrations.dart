import 'package:hive_flutter/hive_flutter.dart';

import '../time/calendar_policy.dart';

/// Текущая версия схемы хранилища профиля.
///
/// Версия растёт, когда меняются ключи или форматы данных:
/// 1 — сборки до шага 20 (без метки версии);
/// 2 — шаг 20 (миграция уровня и рекордов, атомарные записи);
/// 3 — шаг 24 (строки по локальному дню: streakLastDay хранит
///     локальный индекс дня вместо UTC).
const int kProfileSchemaVersion = 3;

/// Миграция старых ключей при обновлении приложения.
///
/// Запускается в main() сразу после открытия box, до начала игры.
/// Правила миграции:
/// 1. данные никогда не удаляются молча: если содержимое ключа
///    переезжает в новый формат, старое значение остаётся в box как архив;
/// 2. каждый перенос оформляется отдельным блоком `if (version < N)`,
///    чтобы обновление с любой старой версии шло последовательно;
/// 3. версия не понижается: если данные уже новой схемы (например,
///    пользователь откатился на старую сборку), миграции не запускаются
///    и номер версии не перезаписывается меньшим.
Future<void> migrateProfileBox(Box box) async {
  final int storedVersion =
      (box.get('schemaVersion', defaultValue: 1) as num).toInt();
  // Не запускаем миграции старой сборки поверх данных новой схемы.
  if (storedVersion >= kProfileSchemaVersion) return;

  if (storedVersion < 2) {
    // Версия 1 → 2: имена ключей не менялись — переносить нечего.
  }

  if (storedVersion < 3) {
    // Версия 2 → 3: стрики перешли на локальный календарный день.
    // streakLastDay раньше хранил индекс дня по UTC — конвертируем.
    // Старое значение оставляем в box как архив (данные не удаляем).
    final Object? stored = box.get('streakLastDay');
    if (stored is num) {
      final int utcDay = stored.toInt();
      if (utcDay > 0) {
        await box.put('streakLastDayUtcBackup', utcDay);
        await box.put(
          'streakLastDay',
          CalendarPolicy.localDayFromUtcDay(utcDay),
        );
      }
    }
  }

  await box.put('schemaVersion', kProfileSchemaVersion);
}
