/// Результат диагностики профиля (INC-047, файл №17).
///
/// Диагностика — read-only (DEC-016 PROPOSED): она только сообщает об
/// обнаруженных проблемах и не изменяет, не мигрирует и не удаляет
/// данные. Содержимое повреждённых значений в сообщения не выводится.
library;

/// Серьёзность проблемы диагностики профиля (INC-047).
enum ProfileIssueSeverity { info, warning, error, critical }

/// Тип проблемы диагностики профиля (INC-047).
enum ProfileIssueCode {
  /// Поле прочитано с ошибкой хранилища.
  storageReadFailure,

  /// Версия схемы отсутствует.
  missingSchemaVersion,

  /// Версия схемы сохранена не в ожидаемом формате.
  invalidSchemaVersion,

  /// Версия схемы выше текущей (профиль открыт в более новой версии).
  futureSchemaVersion,

  /// Баланс сохранён в недопустимом формате.
  invalidBalance,

  /// Счётчик дней серии сохранён в недопустимом формате.
  invalidStreak,

  /// Дата последнего дня серии сохранена в недопустимом формате.
  invalidStreakDay,

  /// Значение реестра наград отсутствует при существующем ключе.
  missingRewardRegistry,

  /// Реестр наград сохранён в недопустимом формате.
  invalidRewardRegistry,

  /// Элемент реестра наград не является строковым идентификатором.
  invalidRewardEventId,

  /// В реестре наград есть дубликаты идентификаторов.
  duplicateRewardEventId,

  /// В реестре наград есть идентификаторы с внешними пробелами.
  nonCanonicalRewardEventId,
}

/// Одна проблема диагностики профиля (INC-047).
class ProfileIntegrityIssue {
  const ProfileIntegrityIssue({
    required this.code,
    required this.severity,
    required this.key,
    required this.message,
  });

  final ProfileIssueCode code;
  final ProfileIssueSeverity severity;
  final String key;
  final String message;

  @override
  String toString() {
    return '$severity $code ($key): $message';
  }
}

/// Итоговый отчёт диагностики профиля (INC-047).
class ProfileIntegrityReport {
  ProfileIntegrityReport({
    required Iterable<ProfileIntegrityIssue> issues,
    required this.checkedAt,
    required this.checkedFields,
    required this.rewardEventCount,
  }) : issues = List<ProfileIntegrityIssue>.unmodifiable(issues);

  /// Неизменяемый список проблем.
  final List<ProfileIntegrityIssue> issues;

  /// Момент завершения диагностики (UTC).
  final DateTime checkedAt;

  /// Сколько ключей реально проверено.
  final int checkedFields;

  /// Сколько событий наград в проверенном реестре.
  final int rewardEventCount;

  bool get isHealthy => issues.isEmpty;

  bool get hasWarnings =>
      issues.any((ProfileIntegrityIssue issue) =>
          issue.severity == ProfileIssueSeverity.warning);

  bool get hasErrors =>
      issues.any((ProfileIntegrityIssue issue) =>
          issue.severity == ProfileIssueSeverity.error);

  bool get hasCriticalIssues =>
      issues.any((ProfileIntegrityIssue issue) =>
          issue.severity == ProfileIssueSeverity.critical);

  int get warningCount => issues
      .where((ProfileIntegrityIssue issue) =>
          issue.severity == ProfileIssueSeverity.warning)
      .length;

  int get errorCount => issues
      .where((ProfileIntegrityIssue issue) =>
          issue.severity == ProfileIssueSeverity.error ||
          issue.severity == ProfileIssueSeverity.critical)
      .length;

  List<ProfileIntegrityIssue> byCode(ProfileIssueCode code) =>
      issues.where((ProfileIntegrityIssue issue) => issue.code == code).toList();
}
