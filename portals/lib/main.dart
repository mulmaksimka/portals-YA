import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:hive_flutter/hive_flutter.dart';

import 'app.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  // Локальное хранилище прогресса.
  await Hive.initFlutter();
  await Hive.openBox('profile');

  runApp(const ProviderScope(child: PortalsApp()));
}
