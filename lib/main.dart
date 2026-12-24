import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:hive_flutter/hive_flutter.dart';

import 'core/storage/profile_migrations.dart';
import 'app.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  // Локальное хранилище прогресса.
  await Hive.initFlutter();
  await Hive.openBox('profile');

  // Миграция старых ключей при обновлении — до начала игры.
  await migrateProfileBox(Hive.box('profile'));

  runApp(const ProviderScope(child: PortalsApp()));
}
