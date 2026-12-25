/// Координатор надёжных игровых операций (INC-046, файл №15).
///
/// Единый порядок действий для операций «сохранить прогресс и выдать
/// награду»: проверка → сохранение → повторная проверка → начисление.
/// Ошибки возвращаются как результат [GameOperationResult.failure],
/// а не бросаются вызывающему коду: решение о преобразовании в свой
/// публичный тип принимает сервис (запрет F мастер-инструкции: ошибки
/// RewardService не преобразуются в успешные дубликаты).
///
/// Повтор операции после сбоя начисления использует тот же eventId:
/// дедупликация реестра гарантирует отсутствие повторного начисления.
library;

import 'game_operation_result.dart';
import 'reward_event_id.dart';

class GameOperationCoordinator {
  const GameOperationCoordinator();

  /// Выполняет игровую операцию по единому алгоритму.
  ///
  /// [verifyProgress] — проверка подтверждения прогресса (например,
  /// чтение списка завершённых уроков). Бросок внутри — сбой
  /// [GameOperationStatus.verificationFailed].
  ///
  /// [ensureProgress] — сохранение прогресса (например, сериализованная
  /// запись в общую очередь хранилища). Бросок внутри — сбой
  /// [GameOperationStatus.progressFailed].
  ///
  /// [applyReward] — начисление награды; применяется только после
  /// подтверждения прогресса. Возвращает [RewardStepStatus]: статус
  /// [RewardStepStatus.alreadyApplied] должен возвращаться ТОЛЬКО для
  /// подтверждённого дубликата (событие есть в реестре), а не для
  /// неизвестного состояния. Бросок внутри — сбой
  /// [GameOperationStatus.rewardFailed] при сохранённом прогрессе.
  ///
  /// [operationId] — уникальный идентификатор операции; перед повтором
  /// нормализуется [RewardEventId.normalize].
  Future<GameOperationResult> complete({
    required String operationId,
    required Future<bool> Function() verifyProgress,
    required Future<void> Function() ensureProgress,
    required Future<RewardStepStatus> Function() applyReward,
  }) async {
    final String eventId = RewardEventId.normalize(operationId);

    bool progressConfirmed = false;
    try {
      progressConfirmed = await verifyProgress();
      if (!progressConfirmed) {
        await ensureProgress();
        progressConfirmed = await verifyProgress();
      }

      if (!progressConfirmed) {
        return GameOperationResult.failure(
          status: GameOperationStatus.verificationFailed,
          error: StateError(
            'Прогресс не подтверждён после сохранения (eventId: $eventId).',
          ),
          stackTrace: StackTrace.current,
          progressConfirmed: false,
        );
      }
    } catch (error, stackTrace) {
      final bool progressConfirmedAfterFailure = progressConfirmed;
      return GameOperationResult.failure(
        status: GameOperationStatus.progressFailed,
        error: error,
        stackTrace: stackTrace,
        progressConfirmed: progressConfirmedAfterFailure,
      );
    }

    try {
      final RewardStepStatus reward = await applyReward();
      return GameOperationResult.success(
        rewardAppliedNow: reward == RewardStepStatus.applied,
      );
    } catch (error, stackTrace) {
      return GameOperationResult.failure(
        status: GameOperationStatus.rewardFailed,
        error: error,
        stackTrace: stackTrace,
        progressConfirmed: progressConfirmed,
      );
    }
  }
}
