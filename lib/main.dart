import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:hive_flutter/hive_flutter.dart';

import 'app.dart';
import 'core/diagnostics/diagnostic_log.dart';
import 'core/diagnostics/error_surface.dart';
import 'core/statistics/statistics_providers.dart';
import 'core/theme/app_theme.dart';
import 'core/notifications/reminder_service.dart';
import 'core/storage/profile_integrity_keys.dart';
import 'core/storage/profile_integrity_report.dart';
import 'core/storage/profile_integrity_service.dart';
import 'core/storage/profile_keys.dart';
import 'core/storage/profile_migrations.dart';
import 'core/storage/profile_migration_failure.dart';
import 'core/storage/profile_store.dart';
import 'features/statistics/learning_activity_history.dart';
import 'features/statistics/learning_attempt_history.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  // Локальное хранилище прогресса.
  await Hive.initFlutter();
  await Hive.openBox(ProfileKeys.profileBoxName);

  // INC-058 «Чёрный ящик»: перехват ошибок устанавливается до runApp —
  // исключения построения виджетов в release-сборке показываются читаемой
  // поверхностью ошибки (вместо серого ErrorWidget), текст записывается
  // в журнал «Настройки → Диагностика» (ключ diagnosticsLastError).
  installErrorSurface(
    HiveDiagnosticLog(Hive.box(ProfileKeys.profileBoxName)),
  );

  await _startWithMigrationChecks();
}

/// Запуск обычного сценария приложения после успешной миграции.
///
/// При [ProfileMigrationFailure] обычные сервисы не запускаются:
/// вместо игры открывается контролируемый экран ошибки (INC-041,
/// раздел 9). Профиль не сбрасывается, box не удаляется.
Future<void> _startWithMigrationChecks() async {
  final Box box = Hive.box(ProfileKeys.profileBoxName);
  try {
    // Миграция старых ключей при обновлении — до начала игры.
    await migrateProfileBox(box);
  } on ProfileMigrationFailure catch (error) {
    // Необработанным исключение не становится: передаём в контролируемый
    // экран ошибки. Технические детали (cause, stackTrace внутри failure)
    // пользователю не показываются.
    runApp(ProviderScope(child: _MigrationErrorScreen(failure: error)));
    return;
  }

  // Диагностика целостности профиля (INC-047, файл №20): только в
  // отладочных сборках, после успешной миграции и до начала
  // пользовательских операций; не при каждом кадре UI, не при
  // начислении награды и не при открытии экрана. Сервис read-only
  // (DEC-016 PROPOSED): ничего не изменяет и ничего не удаляет.
  if (kDebugMode) {
    _logProfileIntegrity(box);
  }

  // Восстанавливаем ежедневное напоминание: планировщик выключается
  // при перезапуске устройства — перепланируем при каждом старте игры.
  final ProfileStore store = HiveProfileStore(box);
  if (store.reminderOn) {
    await ReminderService.instance
        .scheduleDaily(hour: store.reminderHour, minute: store.reminderMinute);
  }

  // Подмена статистических провайдеров (AUD-INTG-002): реализация
  // истории учебных сессий живёт в существующем профильном боксе
  // (ключ learningActivityHistory, контракт в STORAGE_SCHEMA).
  // learningActivityRepositoryProvider пакета INC-054 без подмены
  // бросает StateError — поэтому composition root обязан дать значение.
  final ProviderScope app = ProviderScope(
    overrides: <Override>[
      // Аудит A3-11: единый профильный Box для экранов и игрового ядра.
      // profileStoreProvider больше не читает Hive.box напрямую,
      // а получает Box отсюда — экземпляр ProfileStore один на приложение.
      profileBoxProvider.overrideWithValue(box),
      activityHistoryProvider.overrideWithValue(
        HiveLearningActivityHistory(Hive.box(ProfileKeys.profileBoxName)),
      ),
      learningAttemptHistoryProvider.overrideWithValue(
        HiveLearningAttemptHistory(Hive.box(ProfileKeys.profileBoxName)),
      ),

      diagnosticLogProvider.overrideWithValue(
        HiveDiagnosticLog(Hive.box(ProfileKeys.profileBoxName)),
      ),
      learningActivityRepositoryProvider.overrideWith(
        (ref) {
          final LearningActivityHistory? history =
              ref.watch(activityHistoryProvider);
          if (history == null) {
            throw StateError(
              'activityHistoryProvider не настроен в composition root: '
              'экраны статистики не смогут читать историю сессий.',
            );
          }
          return history;
        },
      ),
    ],
    child: const PortalsApp(),
  );
  runApp(app);
}

/// Диагностика профиля в отладочных сборках (INC-047, файл №20).
///
/// Read-only: содержимое профиля не изменяется. В лог печатается
/// сводка и перечень проблем; сами значения ключей не выводятся
/// (DEC-016 PROPOSED). Константа версии берётся из существующего
/// механизма миграций (kProfileSchemaVersion), число 3 не дублируется.
/// Имена ключей — фактические ProfileKeys (streakCurrent, а не streak).
void _logProfileIntegrity(Box box) {
  final ProfileIntegrityReport report = ProfileIntegrityService.inspect(
    keys: const ProfileIntegrityKeys(
      schemaVersion: ProfileKeys.schemaVersion,
      xp: ProfileKeys.xp,
      coins: ProfileKeys.coins,
      streak: ProfileKeys.streakCurrent,
      streakLastDay: ProfileKeys.streakLastDay,
      processedRewardEvents: ProfileKeys.processedRewardEvents,
    ),
    containsKey: box.containsKey,
    readValue: box.get,
    currentSchemaVersion: kProfileSchemaVersion,
  );

  debugPrint(
    '[PROFILE_INTEGRITY] fields=${report.checkedFields} '
    'events=${report.rewardEventCount} '
    'warnings=${report.warningCount} errors=${report.errorCount} '
    'critical=${report.hasCriticalIssues}',
  );

  for (final ProfileIntegrityIssue issue in report.issues) {
    debugPrint('[PROFILE_INTEGRITY] $issue');
  }
}

/// Минимальный безопасный экран ошибки миграции (INC-041, раздел 10).
///
/// Текст зависит от типа ошибки; кнопка повторной попытки показывается
/// только для storageRead/storageWrite. Автоматический сброс профиля,
/// очистка box и возврат к placement test запрещены.
class _MigrationErrorScreen extends StatelessWidget {
  const _MigrationErrorScreen({required this.failure});

  final ProfileMigrationFailure failure;

  String get _message {
    switch (failure.type) {
      case ProfileMigrationFailureType.unsupportedSchemaVersion:
        return 'Профиль создан в более новой версии приложения.\n'
            'Обновите приложение, чтобы продолжить.';
      case ProfileMigrationFailureType.corruptedSchemaVersion:
      case ProfileMigrationFailureType.corruptedStreakDay:
      case ProfileMigrationFailureType.corruptedStreakBackup:
      case ProfileMigrationFailureType.corruptedWordKeys:
        return 'Не удалось прочитать сохранённый профиль.\nВаши данные не удалены.';
      case ProfileMigrationFailureType.storageRead:
      case ProfileMigrationFailureType.storageWrite:
        return 'Не удалось завершить обновление профиля.\nПовторите попытку.';
    }
  }

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Portals',
      debugShowCheckedModeBanner: false,
      theme: AppTheme.dark,
      home: Scaffold(
        body: SafeArea(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: <Widget>[
                Text(
                  _message,
                  textAlign: TextAlign.center,
                  style: Theme.of(context).textTheme.titleMedium,
                ),
                if (failure.canRetry) ...<Widget>[
                  const SizedBox(height: 24),
                  ElevatedButton(
                    onPressed: () async {
                      // Повтор повторяет только обновление профиля:
                      // обычные сервисы стартуют лишь после успеха.
                      await _startWithMigrationChecks();
                    },
                    child: const Text('Повторить попытку'),
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}
