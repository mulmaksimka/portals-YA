// Тесты координатора игровых операций (INC-046, файл №26).
//
// Покрывает: успешное завершение, сбой прогресса без награды, повтор
// после сбоя начисления (тот же eventId), потерю подтверждения после
// записи («запись прошла, подтверждение потеряно»).

import 'package:flutter_test/flutter_test.dart';
import 'package:portals/core/game/game_operation_coordinator.dart';
import 'package:portals/core/game/game_operation_result.dart';

void main() {
  late List<String> progressWrites;
  late List<String> successfulRewards;
  late Map<String, bool> progressStore;
  late Map<String, String> rewardRegistry;
  late Map<String, int> balances;
  late Map<String, String> eventToOperationId;

  setUp(() {
    progressWrites = <String>[];
    successfulRewards = <String>[];
    progressStore = <String, bool>{};
    rewardRegistry = <String, String>{};
    balances = <String, int>{'xp': 0, 'coins': 0};
    eventToOperationId = <String, String>{};
  });

  Future<GameOperationResult> runCoordinator({
    required String operationId,
    bool Function(String)? verifyProgress,
    bool throwOnEnsure = false,
    bool throwOnApplyReward = false,
  }) async {
    const GameOperationCoordinator coordinator = GameOperationCoordinator();

    return coordinator.complete(
      operationId: operationId,
      ensureProgress: () async {
        if (throwOnEnsure) throw StateError('storage write failed');
        progressWrites.add(operationId);
        progressStore[operationId] = true;
      },
      verifyProgress: () async {
        return verifyProgress?.call(operationId) ??
            (progressStore[operationId] ?? false);
      },
      applyReward: () async {
        final bool alreadyApplied =
            rewardRegistry[operationId] != null;
        if (!alreadyApplied) {
          balances['xp'] = balances['xp']! + 10;
          balances['coins'] = balances['coins']! + 5;
          successfulRewards.add(operationId);
          rewardRegistry[operationId] = 'ok';
          eventToOperationId[operationId] = operationId;
        }
        // Имитация сценария «запись прошла, ответ потерян» (DEC-014):
        // начисление и запись реестра выполнены до сбоя, поэтому повтор
        // с тем же eventId не удваивает награду.
        if (throwOnApplyReward) throw StateError('reward storage failed');
        return alreadyApplied
            ? RewardStepStatus.alreadyApplied
            : RewardStepStatus.applied;
      },
    );
  }

  group('GameOperationCoordinator', () {
    test('успешное завершение: прогресс подтверждён, награда применена', () async {
      final GameOperationResult result = await runCoordinator(
        operationId: 'lesson:1:first-completion',
      );

      expect(result.isSuccess, isTrue);
      expect(result.status, GameOperationStatus.completed);
      expect(result.progressConfirmed, isTrue);
      expect(result.rewardConfirmed, isTrue);
      expect(result.rewardAppliedNow, isTrue);
      expect(progressWrites, contains('lesson:1:first-completion'));
      expect(successfulRewards, contains('lesson:1:first-completion'));
    });

    test('ошибка прогресса не применяет награду', () async {
      final GameOperationResult result = await runCoordinator(
        operationId: 'lesson:2:first-completion',
        throwOnEnsure: true,
      );

      expect(result.isSuccess, isFalse);
      expect(result.status, GameOperationStatus.progressFailed);
      expect(result.rewardAppliedNow, isFalse);
      expect(result.error, isA<StateError>());
      expect(successfulRewards, isEmpty);
      expect(progressStore['lesson:2:first-completion'], isNull);
    });

    test('повтор после ошибки награды не удваивает награду', () async {
      final GameOperationResult first = await runCoordinator(
        operationId: 'lesson:3:first-completion',
        throwOnApplyReward: true,
      );

      expect(first.isPartial, isTrue);
      expect(first.status, GameOperationStatus.rewardFailed);
      expect(progressWrites.length, 1);

      final GameOperationResult second = await runCoordinator(
        operationId: 'lesson:3:first-completion',
      );

      expect(second.isSuccess, isTrue);
      expect(second.status, GameOperationStatus.alreadyCompleted);
      expect(second.rewardAppliedNow, isFalse);
      expect(progressWrites.length, 1);
      expect(successfulRewards.length, 1);

      final GameOperationResult third = await runCoordinator(
        operationId: 'lesson:3:first-completion',
      );

      expect(third.isSuccess, isTrue);
      expect(third.status, GameOperationStatus.alreadyCompleted);
    });

    test('запись прошла, подтверждение потеряно: повтор безопасен', () async {
      // Сценарий DEC-014 (файл №14): награда применена и записана,
      // но подтверждение (чтение реестра/прогресса) потеряно.
      // Адаптация теста: verifyProgress проверяет фактическое сохранение
      // прогресса (потеря подтверждения относится к подтверждению награды,
      // а не к отрицанию записи прогресса), баланс и реестр пишутся в
      // applyReward (алгоритм координатора вызывает applyReward только
      // после подтверждения прогресса), затем колбэк бросает ошибку —
      // подтверждение потеряно. Итог rewardFailed (isPartial), повтор
      // с тем же eventId безопасен.
      bool confirmationLost = true;
      const GameOperationCoordinator coordinator = GameOperationCoordinator();

      Future<RewardStepStatus> applyReward() async {
        final bool alreadyApplied =
            rewardRegistry['lesson:4:first-completion'] != null;
        if (!alreadyApplied) {
          balances['xp'] = balances['xp']! + 25;
          balances['coins'] = balances['coins']! + 10;
          successfulRewards.add('lesson:4:first-completion');
          rewardRegistry['lesson:4:first-completion'] = 'ok';
        }
        if (confirmationLost) {
          throw StateError('подтверждение потеряно после записи');
        }
        return alreadyApplied
            ? RewardStepStatus.alreadyApplied
            : RewardStepStatus.applied;
      }

      final GameOperationResult first = await coordinator.complete(
        operationId: 'lesson:4:first-completion',
        ensureProgress: () async {
          progressWrites.add('lesson:4:first-completion');
          progressStore['lesson:4:first-completion'] = true;
        },
        verifyProgress: () async =>
            progressStore['lesson:4:first-completion'] ?? false,
        applyReward: applyReward,
      );

      expect(first.status, GameOperationStatus.rewardFailed);
      expect(first.isPartial, isTrue);
      expect(first.rewardConfirmed, isFalse);
      expect(progressStore['lesson:4:first-completion'], isTrue);
      expect(rewardRegistry['lesson:4:first-completion'], 'ok');
      expect(balances['xp'], 25);

      // Повтор: подтверждение восстановлено — прогресс есть, награда
      // уже учтена в реестре; повторное начисление отсутствует.
      confirmationLost = false;
      final GameOperationResult second = await coordinator.complete(
        operationId: 'lesson:4:first-completion',
        ensureProgress: () async {
          progressWrites.add('lesson:4:first-completion');
          progressStore['lesson:4:first-completion'] = true;
        },
        verifyProgress: () async =>
            progressStore['lesson:4:first-completion'] ?? false,
        applyReward: applyReward,
      );

      expect(second.isSuccess, isTrue);
      expect(second.status, GameOperationStatus.alreadyCompleted);
      expect(second.rewardAppliedNow, isFalse);
      expect(balances['xp'], 25);
      expect(progressWrites.length, 1);
    });
  });
}
