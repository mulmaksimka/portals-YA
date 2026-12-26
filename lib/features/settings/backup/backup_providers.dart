// Провайдеры файлового слоя резервного копирования (BKP-002).
//
// backupServiceProvider строится над тем же боксом профиля, что и
// ProfileStore (тот же паттерн, что и у profileStoreProvider):
// Box уже открыт в main до корневого виджета.

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:hive/hive.dart';

import '../../../core/backup/backup_service.dart';
import '../../../core/storage/profile_keys.dart';
import 'backup_file_adapter.dart';

/// Файловый слой (диалоги выбора/сохранения). Тесты подменяют
/// реализацией-двойником через overrideWithValue.
final backupFileAdapterProvider = Provider<BackupFileAdapter>((ref) {
  return const FilePickerBackupAdapter();
});

/// Сервис резервного копирования над общим боксом профиля.
/// Тесты подменяют целиком (real BackupService + Hive-бокс тестов
/// или двойник BackupStore).
final backupServiceProvider = Provider<BackupService>((ref) {
  return BackupService(HiveBackupStore(Hive.box(ProfileKeys.profileBoxName)));
});
