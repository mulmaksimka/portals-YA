/// Единая информация об отображаемой версии приложения.
///
/// Значения синхронизируются с pubspec.yaml и test/widget_test.dart.
/// Фактический Android versionCode задаётся отдельно в CI
/// (номер запуска GitHub Actions).
class AppVersion {
  AppVersion._();

  static const String appName = 'Portals ENG.';
  static const int major = 0;
  static const int minor = 19;
  static const int patch = 66;
  static const int buildNumber = 100;
  static const String version = '0.19.67';
  static const String fullVersion = '0.19.67+100';
  static const String displayVersion = 'v0.19.67';
  static const String releaseChannel = 'MVP';
  static const String releaseName = 'Пробуждение портала';
  static const String supportedPlatform = 'Android';
  static const String minimumLearningLevel = 'A1';
  static const String maximumLearningLevel = 'C1';
  static const int availableWorlds = 1;
  static const int plannedWorlds = 15;

  /// Фактическая версия схемы профиля (миграция v3):
  /// CalendarPolicy (стрики по локальному дню).
  static const int profileSchemaVersion = 3;
}

/// Алиасы для совместимости с экранами,
/// использующими глобальные константы.
const String kAppName = AppVersion.appName;
const String kAppVersion = AppVersion.version;
const String kAppFullVersion = AppVersion.fullVersion;
const String kAppDisplayVersion = AppVersion.displayVersion;
const int kAppBuildNumber = AppVersion.buildNumber;

/// Совместимость со сплэшом и настройками
/// (до разделения версии на константы и класс).
const String appVersion = AppVersion.version;
