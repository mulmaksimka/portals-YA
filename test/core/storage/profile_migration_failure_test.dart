import 'package:flutter_test/flutter_test.dart';
import 'package:portals/core/storage/profile_migration_failure.dart';

void main() {
  group('ProfileMigrationFailure', () {
    test('canRetry: true только для сбоев чтения и записи', () {
      expect(
        const ProfileMigrationFailure(
          type: ProfileMigrationFailureType.storageRead,
          message: 'тест',
        ).canRetry,
        isTrue,
      );
      expect(
        const ProfileMigrationFailure(
          type: ProfileMigrationFailureType.storageWrite,
          message: 'тест',
        ).canRetry,
        isTrue,
      );
      for (final ProfileMigrationFailureType type
          in ProfileMigrationFailureType.values) {
        if (type == ProfileMigrationFailureType.storageRead ||
            type == ProfileMigrationFailureType.storageWrite) {
          continue;
        }
        expect(
          ProfileMigrationFailure(type: type, message: 'тест').canRetry,
          isFalse,
          reason: 'тип: $type',
        );
      }
    });

    test('toString содержит тип и сообщение', () {
      const ProfileMigrationFailure failure = ProfileMigrationFailure(
        type: ProfileMigrationFailureType.corruptedSchemaVersion,
        message: 'Не удалось прочитать сохранённый профиль.',
      );
      expect(
        failure.toString(),
        'ProfileMigrationFailure('
        'type: ProfileMigrationFailureType.corruptedSchemaVersion, '
        'message: Не удалось прочитать сохранённый профиль.)',
      );
    });

    test('cause и stackTrace сохраняются', () {
      final StateError cause = StateError('сбой');
      final StackTrace stackTrace = StackTrace.current;
      final ProfileMigrationFailure failure = ProfileMigrationFailure(
        type: ProfileMigrationFailureType.storageWrite,
        message: 'Не удалось завершить обновление профиля.',
        cause: cause,
        stackTrace: stackTrace,
      );
      expect(failure.cause, same(cause));
      expect(failure.stackTrace, same(stackTrace));
    });
  });
}
