// Тесты диагностики целостности профиля (INC-047, файл №27).
//
// Диагностика read-only (DEC-016): все тесты только читают данные.
// Имена ключей соответствуют фактическим ProfileKeys (streakCurrent).

import 'package:flutter_test/flutter_test.dart';
import 'package:portals/core/game/reward_balance_policy.dart';
import 'package:portals/core/storage/profile_integrity_keys.dart';
import 'package:portals/core/storage/profile_integrity_report.dart';
import 'package:portals/core/storage/profile_integrity_service.dart';

const int currentSchemaVersion = 3;

ProfileIntegrityReport inspect(Map<String, Object?> storage) {
  return ProfileIntegrityService.inspect(
    keys: const ProfileIntegrityKeys(
      schemaVersion: 'schemaVersion',
      xp: 'xp',
      coins: 'coins',
      streak: 'streakCurrent',
      streakLastDay: 'streakLastDay',
      processedRewardEvents: 'processedRewardEvents',
    ),
    containsKey: (String key) => storage.containsKey(key),
    readValue: (String key) => storage[key],
    currentSchemaVersion: currentSchemaVersion,
  );
}

void main() {
  group('ProfileIntegrityService', () {
    test('здоровый профиль: все шесть полей проверены, проблем нет', () {
      final ProfileIntegrityReport report = inspect(<String, Object?>{
        'schemaVersion': 3,
        'xp': 120,
        'coins': 40,
        'streakCurrent': 5,
        'streakLastDay': 20000,
        'processedRewardEvents': <String>['lesson:1:first-completion'],
      });

      expect(report.isHealthy, isTrue);
      expect(report.checkedFields, 6);
      expect(report.rewardEventCount, 1);
      expect(report.issues, isEmpty);
    });

    test('повреждённый баланс фиксируется как error', () {
      final ProfileIntegrityReport report = inspect(<String, Object?>{
        'schemaVersion': 3,
        'xp': 'invalid',
        'coins': -5,
        'streakCurrent': 2,
        'streakLastDay': 20000,
        'processedRewardEvents': <String>[],
      });

      final List<ProfileIntegrityIssue> balanceIssues =
          report.byCode(ProfileIssueCode.invalidBalance);

      expect(balanceIssues.length, 2);
      expect(balanceIssues[0].severity, ProfileIssueSeverity.error);
      expect(balanceIssues[1].key, 'coins');
      expect(report.hasErrors, isTrue);
      expect(report.isHealthy, isFalse);
    });

    test('дубликаты наград: warning, дубликаты не схлопываются', () {
      final ProfileIntegrityReport report = inspect(<String, Object?>{
        'schemaVersion': 3,
        'xp': 10,
        'coins': 5,
        'streakCurrent': 0,
        'streakLastDay': 20000,
        'processedRewardEvents': <String>[
          'lesson:1:first-completion',
          'lesson:1:first-completion',
        ],
      });

      final List<ProfileIntegrityIssue> duplicates =
          report.byCode(ProfileIssueCode.duplicateRewardEventId);

      expect(duplicates.length, 1);
      expect(duplicates[0].severity, ProfileIssueSeverity.warning);
      expect(report.hasWarnings, isTrue);
      expect(report.hasErrors, isFalse);
      expect(report.rewardEventCount, 2);
    });

    test('диагностика ничего не меняет в данных (read-only)', () {
      final Map<String, Object?> storage = <String, Object?>{
        'schemaVersion': 3,
        'xp': 'invalid',
        'coins': 5,
        'streakCurrent': 1,
        'streakLastDay': 20000,
        'processedRewardEvents': 'invalid',
      };

      final Map<String, Object?> snapshot =
          Map<String, Object?>.from(storage);

      inspect(storage);

      expect(storage, snapshot);
    });

    test('будущая версия схемы: critical futureSchemaVersion', () {
      final ProfileIntegrityReport report = inspect(<String, Object?>{
        'schemaVersion': 999,
        'xp': 0,
        'coins': 0,
        'streakCurrent': 0,
        'streakLastDay': 20000,
        'processedRewardEvents': <String>[],
      });

      final List<ProfileIntegrityIssue> future =
          report.byCode(ProfileIssueCode.futureSchemaVersion);

      expect(future.length, 1);
      expect(future[0].severity, ProfileIssueSeverity.critical);
      expect(report.hasCriticalIssues, isTrue);
      expect(
        future[0].message,
        contains('более новой версии'),
      );
      // Диагностика не называет максимальный баланс мимо политики.
      expect(RewardBalancePolicy.maxBalance, greaterThan(0));
    });
  });
}
