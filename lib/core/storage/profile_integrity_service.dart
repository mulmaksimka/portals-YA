/// Диагностика целостности профиля (INC-047, файл №19).
///
/// Сервис только читает данные и возвращает отчёт: он НЕ изменяет,
/// НЕ мигрирует и НЕ удаляет данные профиля (DEC-016 PROPOSED).
/// Автосохранение и автозамена повреждённых значений не выполняются:
/// восстановление требует отдельного решения владельца. Полная
/// диагностика не должна выполняться при каждом кадре UI или
/// начислении наград (см. файл №20).
library;

import '../game/reward_balance_policy.dart';
import 'profile_integrity_keys.dart';
import 'profile_integrity_report.dart';

/// Сервис диагностики профиля: только чтение (INC-047).
abstract final class ProfileIntegrityService {
  /// Проверяет целостность указанных ключей профиля.
  ///
  /// [containsKey] — проверка наличия ключа; [readValue] — чтение
  /// значения. Ошибка чтения не прерывает проверку остальных полей:
  /// проблемное поле помечается как
  /// [ProfileIssueCode.storageReadFailure] (critical).
  ///
  /// Результат содержит только классификацию проблем; само значение
  /// ключа в отчёт не включается (DEC-016: содержимое профиля не
  /// выводится).
  static ProfileIntegrityReport inspect({
    required ProfileIntegrityKeys keys,
    required bool Function(String key) containsKey,
    required Object? Function(String key) readValue,
    required int currentSchemaVersion,
  }) {
    final List<ProfileIntegrityIssue> issues =
        <ProfileIntegrityIssue>[];
    int checkedFields = 0;
    int rewardEventCount = 0;

    // ---------- версия схемы ----------
    if (!containsKey(keys.schemaVersion)) {
      issues.add(const ProfileIntegrityIssue(
        code: ProfileIssueCode.missingSchemaVersion,
        severity: ProfileIssueSeverity.warning,
        key: 'schemaVersion',
        message: 'Ключ версии схемы отсутствует.',
      ));
    } else {
      final Object? rawVersion =
          _inspectField(issues, keys, readValue, keys.schemaVersion);
      if (rawVersion != null) {
        if (rawVersion is! int) {
          issues.add(const ProfileIntegrityIssue(
            code: ProfileIssueCode.invalidSchemaVersion,
            severity: ProfileIssueSeverity.critical,
            key: 'schemaVersion',
            message: 'Версия схемы сохранена в недопустимом формате.',
          ));
        } else if (rawVersion > currentSchemaVersion) {
          issues.add(const ProfileIntegrityIssue(
            code: ProfileIssueCode.futureSchemaVersion,
            severity: ProfileIssueSeverity.critical,
            key: 'schemaVersion',
            message: 'Профиль создан в более новой версии приложения.',
          ));
        }
      }
      checkedFields++;
    }

    // ---------- балансы xp / coins ----------
    for (final String balanceKey in <String>[keys.xp, keys.coins]) {
      if (!containsKey(balanceKey)) {
        continue;
      }

      final Object? rawBalance =
          _inspectField(issues, keys, readValue, balanceKey);
      if (rawBalance != null) {
        if (rawBalance is! int ||
            rawBalance < 0 ||
            rawBalance > RewardBalancePolicy.maxBalance) {
          issues.add(ProfileIntegrityIssue(
            code: ProfileIssueCode.invalidBalance,
            severity: ProfileIssueSeverity.error,
            key: balanceKey,
            message: 'Баланс сохранён в недопустимом формате.',
          ));
        }
      }
      checkedFields++;
    }

    // ---------- серия ----------
    if (containsKey(keys.streak)) {
      final Object? rawStreak =
          _inspectField(issues, keys, readValue, keys.streak);
      if (rawStreak != null) {
        if (rawStreak is! int || rawStreak < 0) {
          issues.add(const ProfileIntegrityIssue(
            code: ProfileIssueCode.invalidStreak,
            severity: ProfileIssueSeverity.warning,
            key: 'streak',
            message: 'Счётчик дней серии сохранён в недопустимом формате.',
          ));
        }
      }
      checkedFields++;
    }

    if (containsKey(keys.streakLastDay)) {
      final Object? rawDay =
          _inspectField(issues, keys, readValue, keys.streakLastDay);
      if (rawDay != null) {
        if (rawDay is! int || rawDay < 0) {
          issues.add(const ProfileIntegrityIssue(
            code: ProfileIssueCode.invalidStreakDay,
            severity: ProfileIssueSeverity.warning,
            key: 'streakLastDay',
            message:
                'День последнего обновления серии сохранён в недопустимом формате.',
          ));
        }
      }
      checkedFields++;
    }

    // ---------- реестр наград ----------
    if (containsKey(keys.processedRewardEvents)) {
      final Object? rawRegistry =
          _inspectField(issues, keys, readValue, keys.processedRewardEvents);

      if (rawRegistry == null) {
        issues.add(const ProfileIntegrityIssue(
          code: ProfileIssueCode.missingRewardRegistry,
          severity: ProfileIssueSeverity.error,
          key: 'processedRewardEvents',
          message:
              'Значение реестра наград отсутствует при существующем ключе.',
        ));
      } else if (rawRegistry is! List) {
        issues.add(const ProfileIntegrityIssue(
          code: ProfileIssueCode.invalidRewardRegistry,
          severity: ProfileIssueSeverity.critical,
          key: 'processedRewardEvents',
          message: 'Реестр наград сохранён в недопустимом формате.',
        ));
      } else {
        final Set<String> seen = <String>{};
        for (final Object? item in rawRegistry) {
          if (item is! String || item.trim().isEmpty) {
            issues.add(const ProfileIntegrityIssue(
              code: ProfileIssueCode.invalidRewardEventId,
              severity: ProfileIssueSeverity.error,
              key: 'processedRewardEvents',
              message: 'Реестр содержит пустой или нестроковый идентификатор.',
            ));
            continue;
          }

          if (item.trim() != item) {
            issues.add(const ProfileIntegrityIssue(
              code: ProfileIssueCode.nonCanonicalRewardEventId,
              severity: ProfileIssueSeverity.warning,
              key: 'processedRewardEvents',
              message: 'Реестр содержит идентификатор с внешними пробелами.',
            ));
          }

          if (!seen.add(item)) {
            issues.add(const ProfileIntegrityIssue(
              code: ProfileIssueCode.duplicateRewardEventId,
              severity: ProfileIssueSeverity.warning,
              key: 'processedRewardEvents',
              message: 'Реестр содержит дубликат идентификатора.',
            ));
          }
        }
        rewardEventCount = rawRegistry.length;
      }
      checkedFields++;
    }

    return ProfileIntegrityReport(
      issues: issues,
      checkedAt: DateTime.now().toUtc(),
      checkedFields: checkedFields,
      rewardEventCount: rewardEventCount,
    );
  }

  /// Читает значение ключа; ошибка чтения не прерывает проверку
  /// остальных полей, а фиксируется как storageReadFailure (critical).
  static Object? _inspectField(
    List<ProfileIntegrityIssue> issues,
    ProfileIntegrityKeys keys,
    Object? Function(String key) readValue,
    String key,
  ) {
    try {
      return readValue(key);
    } catch (_) {
      issues.add(ProfileIntegrityIssue(
        code: ProfileIssueCode.storageReadFailure,
        severity: ProfileIssueSeverity.critical,
        key: key,
        message: 'Ошибка чтения значения ключа из хранилища.',
      ));
      return null;
    }
  }
}
