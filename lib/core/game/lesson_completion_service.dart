/// Завершение урока и выдача награды за первое прохождение
/// (файл №17 патча второго асистента; интеграция INC-046, файл №16).
///
/// Адаптация под проект: отдельного счётчика завершённых уроков
/// (`setCompletedLessons` из патча) в ProfileStore нет — счётчик
/// вычисляется из списка ID завершённых уроков. В хранилище пишется
/// только один список, поэтому рассинхрон между записями из примечания
/// патча невозможен.
///
/// Архитектура очереди (PATCH-043–045-01, DEC-015 PROPOSED): очередь
/// операций принадлежит слою записи данных, сервисы не захватывают её
/// повторно. Завершение урока больше не оборачивается в очередь
/// целиком: сериализуется только сохранение прогресса (read-check-write
/// списка ID), а начисление награды выполняется после освобождения
/// очереди под координацией GameOperationCoordinator (INC-046). Это
/// устраняет зависание вложенного вызова queue.run из прежней версии
/// и переносит восстановление после частичного сбоя в координатор:
/// повтор после сбоя начисления с тем же eventId доначисляет награду,
/// повторное начисление исключено реестром.
///
/// Legacy-поведение: завершения до внедрения реестра (INC-042) в этом
/// ключе невозможны — completedLessonIds пишется только этим сервисом,
/// и каждая его запись сопровождается попыткой выдачи по тому же
/// eventId. Поэтому правило «не начислять награду повторно старым
/// завершениям» выполняется реестром автоматически: дубликат
/// распознаётся, а «завершён без награды» встречается только после
/// частичного сбоя, который INC-046 корректно восстанавливает.
library;

import '../storage/profile_keys.dart';
import '../storage/profile_operation_queue.dart';
import '../storage/profile_operation_registry.dart';
import '../storage/profile_store.dart';
import 'game_operation_coordinator.dart';
import 'game_operation_result.dart';
import 'reward_balance_policy.dart';
import 'reward_config.dart';
import 'reward_event_id.dart';
import 'reward_service.dart';

/// Итог завершения урока.
class LessonCompletionResult {
  const LessonCompletionResult({
    required this.lessonId,
    required this.wasAlreadyCompleted,
    required this.rewardResult,
    required this.completedLessonCount,
  });

  final String lessonId;
  final bool wasAlreadyCompleted;
  final RewardResult rewardResult;
  final int completedLessonCount;
}

/// Завершает урок и выдаёт награду за первое прохождение.
class LessonCompletionService {
  LessonCompletionService({
    required ProfileStore profileStore,
    required RewardService rewardService,
    required Object storageIdentity,
  })  : _profileStore = profileStore,
        _rewardService = rewardService,
        _operationQueue = ProfileOperationRegistry.forStorage(storageIdentity);

  static const GameOperationCoordinator _coordinator =
      GameOperationCoordinator();

  final ProfileStore _profileStore;
  final RewardService _rewardService;

  /// Общая очередь операций хранилища (INC-044). Захватывается ТОЛЬКО
  /// для сериализации сохранения прогресса урока (read-check-write
  /// списка ID, DEC-015). Начисление награды (RewardService →
  /// applyRewardEvent) выполняется вне этой операции: вложенный захват
  /// очереди теперь запрещён (PATCH-043–045-01) и вместо выдачи награды
  /// привёл бы к ProfileQueueReentryException.
  final ProfileOperationQueue _operationQueue;

  Future<LessonCompletionResult> complete(String lessonId) async {
    final String id = RewardEventId.normalizeLessonId(lessonId);

    // Валидация награды до изменения хранилища (файл №16): формула
    // награды и границы допустимых значений не изменены.
    final Reward reward = RewardConfig.lessonReward(firstCompletion: true);
    RewardBalancePolicy.validateAmount(reward.xp, name: 'xp');
    RewardBalancePolicy.validateAmount(reward.coins, name: 'coins');

    final GameOperationResult operation = await _completeRewardedProgress(
      eventId: 'lesson:$id:first-completion',
      xp: reward.xp,
      coins: reward.coins,
      saveProgress: () =>
          _operationQueue.run<void>(() => _saveProgressUnsafe(id)),
      hasProgress: () async => _completedLessonIds.contains(id),
      grantReward: (
        String eventId,
        int xp,
        int coins,
      ) async {
        final RewardResult result = await _rewardService.grant(
          eventId: eventId,
          reward: Reward(xp: xp, coins: coins),
        );
        return result.wasApplied;
      },
    );

    if (operation.isSuccess) {
      return LessonCompletionResult(
        lessonId: id,
        // Семантика по INC-046: «уже завершён» = награда была начислена
        // ранее (подтверждённый дубликат реестра). Повтор после сбоя
        // выдачи с тем же eventId доначисляет награду и возвращает
        // wasAlreadyCompleted == false.
        wasAlreadyCompleted: !operation.rewardAppliedNow,
        rewardResult: RewardResult(
          reward: reward,
          status: operation.rewardAppliedNow
              ? RewardGrantStatus.applied
              : RewardGrantStatus.alreadyProcessed,
          totalXp: _profileStore.xp,
          totalCoins: _profileStore.coins,
        ),
        completedLessonCount: _completedLessonIds.length,
      );
    }

    // Ошибки не преобразуются в «успешный дубликат» (запрет F патча):
    // исходная ошибка и стек передаются вызывающему коду, как раньше
    // (публичный API сохранён). Типы ошибок: сбои хранилища и
    // RewardService — как были; сбой проверки после сохранения —
    // StateError от координатора.
    Error.throwWithStackTrace(
      operation.error!,
      operation.stackTrace ?? StackTrace.current,
    );
  }

  /// Делегирует координатору единственный путь завершения с наградой:
  /// проверка → сохранение → повторная проверка → начисление (INC-046).
  Future<GameOperationResult> _completeRewardedProgress({
    required String eventId,
    required int xp,
    required int coins,
    required Future<void> Function() saveProgress,
    required Future<bool> Function() hasProgress,
    required Future<bool> Function(String eventId, int xp, int coins)
        grantReward,
  }) {
    return _coordinator.complete(
      operationId: eventId,
      ensureProgress: saveProgress,
      verifyProgress: hasProgress,
      applyReward: () async {
        final bool applied = await grantReward(eventId, xp, coins);
        return applied
            ? RewardStepStatus.applied
            : RewardStepStatus.alreadyApplied;
      },
    );
  }

  /// Сохраняет прогресс урока идемпотентно внутри очереди операций.
  ///
  /// Повторная проверка выполняется непосредственно в очереди: два
  /// почти одновременных вызова complete() одного урока не создают
  /// потери записи, а награда дедуплицируется реестром RewardService.
  Future<void> _saveProgressUnsafe(String id) async {
    final Set<String> completed = _completedLessonIds;
    if (completed.contains(id)) return;

    completed.add(id);

    // Единственная запись профиля: список ID — источник истины.
    // Счётчик завершённых уроков вычисляется из этого списка.
    await _profileStore.setRawValue(
      ProfileKeys.completedLessonIds,
      completed.toList(growable: false),
    );
  }

  Set<String> get _completedLessonIds {
    final Object? raw =
        _profileStore.rawValue(ProfileKeys.completedLessonIds);

    if (raw is! Iterable) return <String>{};

    return raw
        .whereType<String>()
        .where((String id) => id.isNotEmpty)
        .toSet();
  }
}
