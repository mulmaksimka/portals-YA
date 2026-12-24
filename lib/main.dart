import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:hive_flutter/hive_flutter.dart';

import 'core/notifications/reminder_service.dart';
import 'core/storage/hive_profile_store.dart';
import 'core/storage/profile_keys.dart';
import 'core/storage/profile_migrations.dart';
import 'core/storage/profile_store.dart';
import 'app.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  // Локальное хранилище прогресса.
  await Hive.initFlutter();
  await Hive.openBox(ProfileKeys.profileBoxName);

  // Миграция старых ключей при обновлении — до начала игры.
  await migrateProfileBox(Hive.box(ProfileKeys.profileBoxName));

  // Восстанавливаем ежедневное напоминание: планировщик выключается
  // при перезапуске устройства — перепланируем при каждом старте игры.
  final ProfileStore store = HiveProfileStore(Hive.box(ProfileKeys.profileBoxName));
  if (store.reminderOn) {
    await ReminderService.instance
        .scheduleDaily(hour: store.reminderHour, minute: store.reminderMinute);
  }

  runApp(const ProviderScope(child: PortalsApp()));
}
