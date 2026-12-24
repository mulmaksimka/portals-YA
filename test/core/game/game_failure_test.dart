// Тесты типизированных ошибок игрового ядра (Файл № 38).
//
// Адаптация патча: package:portals.
import 'package:flutter_test/flutter_test.dart';

import 'package:portals/core/game/game_failure.dart';

import 'package:portals/core/game/game_failure_mapper.dart';

import 'package:portals/core/game/game_result.dart';

void main() {
  group('GameFailure', () {
    test('ошибку чтения можно повторить', () {
      const failure = GameFailure(
        type: GameFailureType.storageRead,
        message: 'Read failed',
      );

      expect(failure.canRetry, isTrue);
      expect(failure.requiresRecovery, isFalse);
    });

    test('повреждение прогресса требует восстановления', () {
      const failure = GameFailure(
        type: GameFailureType.corruptedProgress,
        message: 'Corrupted',
      );

      expect(failure.canRetry, isFalse);
      expect(failure.requiresRecovery, isTrue);
    });

    test('несовместимую схему нельзя автоматически повторять', () {
      const failure = GameFailure(
        type: GameFailureType.unsupportedSchema,
        message: 'Unsupported schema',
      );

      expect(failure.canRetry, isFalse);
      expect(failure.requiresRecovery, isTrue);
    });

    test('ошибка времени не требует сброса профиля', () {
      const failure = GameFailure(
        type: GameFailureType.clockRollback,
        message: 'Clock rollback',
      );

      expect(failure.requiresRecovery, isFalse);
    });
  });

  group('GameFailureMapper', () {
    test('сохраняет исходное исключение', () {
      final exception = Exception('Storage failure');
      final stackTrace = StackTrace.current;

      final failure = GameFailureMapper.map(
        exception,
        stackTrace,
        operation: GameOperation.writeProgress,
      );

      expect(failure.type, GameFailureType.storageWrite);
      expect(identical(failure.cause, exception), isTrue);
      expect(identical(failure.stackTrace, stackTrace), isTrue);
    });

    test('не оборачивает GameFailure повторно', () {
      const original = GameFailure(
        type: GameFailureType.clockRollback,
        message: 'Clock rollback',
      );

      final mapped = GameFailureMapper.map(
        original,
        StackTrace.current,
        operation: GameOperation.readProgress,
      );

      expect(identical(original, mapped), isTrue);
    });

    test('определяет повреждение снимка', () {
      final failure = GameFailureMapper.map(
        const FormatException('Invalid snapshot'),
        StackTrace.current,
        operation: GameOperation.decodeProgress,
      );

      expect(
        failure.type,
        GameFailureType.corruptedProgress,
      );
    });
  });

  group('GameResult', () {
    test('возвращает успешный результат', () async {
      final result = await runGameOperation<int>(
        operation: GameOperation.readProgress,
        action: () async => 125,
      );

      expect(result.isSuccess, isTrue);
      expect(result.isFailure, isFalse);
      expect(result.valueOrNull, 125);
      expect(result.failureOrNull, isNull);
    });

    test('преобразует исключение записи', () async {
      final result = await runGameOperation<int>(
        operation: GameOperation.writeProgress,
        action: () async {
          throw Exception('Write failed');
        },
      );

      expect(result.isFailure, isTrue);
      expect(result.valueOrNull, isNull);
      expect(
        result.failureOrNull?.type,
        GameFailureType.storageWrite,
      );
    });

    test('не выполняет операцию повторно автоматически', () async {
      int attempts = 0;

      await runGameOperation<int>(
        operation: GameOperation.writeProgress,
        action: () async {
          attempts++;
          throw Exception('Write failed');
        },
      );

      expect(attempts, 1);
    });

    test('сохраняет типизированную ошибку', () async {
      const failure = GameFailure(
        type: GameFailureType.corruptedProgress,
        message: 'Corrupted',
      );

      final result = await runGameOperation<int>(
        operation: GameOperation.readProgress,
        action: () async {
          throw failure;
        },
      );

      expect(identical(result.failureOrNull, failure), isTrue);
    });

    test('не маскирует StateError как ошибку хранилища', () async {
      await expectLater(
        runGameOperation<int>(
          operation: GameOperation.readProgress,
          action: () async {
            throw StateError('Invalid configuration');
          },
        ),
        throwsStateError,
      );
    });
  });
}
