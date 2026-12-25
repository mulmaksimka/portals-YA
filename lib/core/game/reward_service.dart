/// Начисление наград (INC-042: идемпотентное начисление и единый
/// авторитетный реестр).
///
/// Интегрировано под фактические имена проекта: опыт называется `xp`
/// (не `experience`), начисление — через ProfileStore.
///
/// Авторитетный реестр обработанных событий —
/// ProfileKeys.processedRewardEvents (R42-05, INC-042): снапшот
/// игрового прогресса в выдаче наград не участвует и не объединяется
/// с легаси-реестром (R42-06).
///
/// Документированные гарантии:
/// - один и тот же валидный eventId применяется не более одного раза
///   (R42-01);
/// - XP, монеты и ID события записываются одним составным обновлением
///   (putAll), а не последовательными записями (R42-04); putAll не
///   считается Hive-транзакцией — оставшийся риск прерывания процесса
///   документирован, повтор безопасен благодаря идемпотентности;
/// - операции сериализуются через общую очередь операций хранилища
///   (INC-044): очередь одна на фактический объект хранилища
///   (ProfileOperationRegistry.forStorage — Hive Box / in-memory KV),
///   поэтому экземпляры сервиса поверх одного хранилища защищают друг
///   от друга в пределах изолята (усиление R42-10, M42-20);
///   межпроцессной защиты не заявляется;
/// - сохранённый баланс читается через общую политику
///   RewardBalancePolicy: повреждённый баланс —
///   [RewardBalanceCorruptedException] → GameFailure.corruptedProgress
///   без сброса данных (INC-043);
/// - при сбое записи/чтения успех не возвращается; исходная причина и
///   стек сохраняются в типизированной ошибке (R42-09); повтор безопасен:
///   событие либо не записано, либо уже учтено;
/// - идентификаторы существующего контракта нормализуются только
///   обрезкой краевых пробелов (существующее поведение, тесты и
///   документация; R42-02/R42-12) — иного изменения формата нет;
/// - реестр не обрезается (R42-07, выбранный вариант «без удаления»,
///   описание роста — docs/tasks/INC-042.md).
library;

import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../storage/profile_keys.dart';
import '../storage/profile_store.dart';
import 'game_failure.dart';
import 'reward_balance_policy.dart';
import 'reward_event_id.dart';

// Экраны, перехватывающие сбой начисления (D-01), видят GameFailure
// вместе с сервисом: один импорт даёт и grant/grantRepeatable, и тип
// ошибки. Реализация хранилища остаётся за profile_store.dart.
export 'game_failure.dart';

/// Статус выдачи награды (R42-08).
///
/// rejectedInvalidInput и failedStorage не передаются в результате:
/// в проекте это типизированные исключения — [ArgumentError] для
/// некорректного ввода (бросается до любых записей) и [GameFailure]
/// для сбоя хранилища. Второй несогласованный тип результата не вводится.
enum RewardGrantStatus { applied, alreadyProcessed }

/// Награда за игровое действие.
class Reward {
  const Reward({
    required this.xp,
    required this.coins,
  });

  final int xp;
  final int coins;

  bool get isEmpty => xp == 0 && coins == 0;

  void validate() {
    if (xp < 0 || coins < 0) {
      throw ArgumentError(
        'Награда не может содержать отрицательные значения.',
      );
    }
  }
}

/// Результат выдачи награды.
///
/// [status] однозначно различает «применено» и «событие уже
/// обрабатывалось» (R42-08); [wasApplied] сохранён для обратной
/// совместимости существующего контракта (R42-12).
class RewardResult {
  const RewardResult({
    required this.reward,
    required this.status,
    required this.totalXp,
    required this.totalCoins,
  });

  final Reward reward;
  final RewardGrantStatus status;
  final int totalXp;
  final int totalCoins;

  bool get wasApplied => status == RewardGrantStatus.applied;
}

/// Выдаёт награды и защищает от повторного начисления.
///
/// Идентификатор события должен сохраняться при повторной попытке
/// отправить результат, например `lesson:lesson_01:attempt_42`.
/// Идентификатор с нулевой наградой также фиксируется в реестре:
/// тот же ID позже не даст применить ненулевую награду (M42-06).
class RewardService {
  RewardService(this._profileStore);

  final ProfileStore _profileStore;

  /// Последовательный исполнитель операций текущего экземпляра (R42-10).
  Future<void> _queue = Future<void>.value();

  Future<RewardResult> grant({
    required String eventId,
    required Reward reward,
  }) {
    // Валидация до постановки в очередь и до любых записей (R42-02/03,
    // INC-043): единая политика RewardEventId и RewardBalancePolicy.
    final String id = RewardEventId.normalize(eventId);
    RewardBalancePolicy.validateAmount(reward.xp, name: 'xp');
    RewardBalancePolicy.validateAmount(reward.coins, name: 'coins');
    reward.validate();

    return _serialize(() async {
      // Фаза чтения: реестр читается отдельно, чтобы сбой чтения
      // классифицировался как storageRead (R42-09, M42-13). Решение о
      // дедупликации всё равно принимает хранилище: applyRewardEvent
      // перечитывает реестр в той же синхронной критической секции.
      Set<String> registry;
      try {
        registry = decodeRewardRegistry(
          _profileStore.rawValue(ProfileKeys.processedRewardEvents),
        );
        if (registry.contains(id)) {
          return RewardResult(
            reward: reward,
            status: RewardGrantStatus.alreadyProcessed,
            totalXp: _profileStore.xp,
            totalCoins: _profileStore.coins,
          );
        }
      } on RewardRegistryCorruptedException catch (error, stackTrace) {
        // Повреждённый реестр — контролируемая ошибка без сброса
        // профиля и без записей (R42-06, M42-22).
        throw GameFailure(
          type: GameFailureType.corruptedProgress,
          message: 'Не удалось прочитать реестр событий наград.',
          cause: error,
          stackTrace: stackTrace,
        );
      } on Exception catch (error, stackTrace) {
        throw GameFailure(
          type: GameFailureType.storageRead,
          message: 'Не удалось прочитать реестр событий наград.',
          cause: error,
          stackTrace: stackTrace,
        );
      }

      // Фаза записи: один putAll (XP + монеты + реестр) внутри
      // хранилища (R42-04).
      try {
        final RewardApplicationResult result =
            await _profileStore.applyRewardEvent(
          eventId: id,
          xp: reward.xp,
          coins: reward.coins,
        );

        return RewardResult(
          reward: reward,
          status: result.applied
              ? RewardGrantStatus.applied
              : RewardGrantStatus.alreadyProcessed,
          totalXp: result.totalXp,
          totalCoins: result.totalCoins,
        );
      } on RewardRegistryCorruptedException catch (error, stackTrace) {
        throw GameFailure(
          type: GameFailureType.corruptedProgress,
          message: 'Не удалось прочитать реестр событий наград.',
          cause: error,
          stackTrace: stackTrace,
        );
      } on RewardBalanceCorruptedException catch (error, stackTrace) {
        // Повреждённый сохранённый баланс — контролируемая ошибка без
        // сброса профиля и без записей (INC-043).
        throw GameFailure(
          type: GameFailureType.corruptedProgress,
          message: 'Не удалось прочитать игровой баланс. Прогресс не удалён.',
          cause: error,
          stackTrace: stackTrace,
        );
      } on Exception catch (error, stackTrace) {
        // Сбой записи: успех не возвращается (R42-09). Исходная причина
        // и стек сохранены. Повтор безопасен: событие либо не записано,
        // либо уже учтено.
        throw GameFailure(
          type: GameFailureType.storageWrite,
          message: 'Не удалось завершить начисление награды. Повтор безопасен.',
          cause: error,
          stackTrace: stackTrace,
        );
      }
    });
  }

  /// Начисляет повторяемую награду (D-01): за каждую сессию
  /// тренировки. Отличается от [grant] тем, что реестр не ведётся:
  /// eventId нет, дедупликации нет — каждый вызов начисляет награду
  /// заново. Писатель баланса тот же ([ProfileStore.applyRepeatableReward]),
  /// сериализация — та же очередь операций (INC-044): порядок операций
  /// с идемпотентными событиями не меняется.
  ///
  /// Валидация — до постановки в очередь и до любых записей
  /// (R42-02/03): отрицательные значения — [ArgumentError].
  /// При сбое записи успех не возвращается (R42-09): [GameFailure]
  /// с типом storageWrite; повтор безопасен — награда либо не
  /// записана, либо записана ровно один раз.
  Future<RewardResult> grantRepeatable({
    required int xp,
    required int coins,
  }) {
    RewardBalancePolicy.validateAmount(xp, name: 'xp');
    RewardBalancePolicy.validateAmount(coins, name: 'coins');

    return _serialize(() async {
      try {
        final RewardApplicationResult result =
            await _profileStore.applyRepeatableReward(
          xp: xp,
          coins: coins,
        );

        return RewardResult(
          reward: Reward(xp: xp, coins: coins),
          status: result.applied
              ? RewardGrantStatus.applied
              : RewardGrantStatus.alreadyProcessed,
          totalXp: result.totalXp,
          totalCoins: result.totalCoins,
        );
      } on RewardBalanceCorruptedException catch (error, stackTrace) {
        // Повреждённый сохранённый баланс — контролируемая ошибка без
        // сброса профиля и без записей (INC-043).
        throw GameFailure(
          type: GameFailureType.corruptedProgress,
          message: 'Не удалось прочитать игровой баланс. Прогресс не удалён.',
          cause: error,
          stackTrace: stackTrace,
        );
      } on Exception catch (error, stackTrace) {
        // Сбой записи: успех не возвращается (R42-09). Исходная причина
        // и стек сохранены. Повтор безопасен.
        throw GameFailure(
          type: GameFailureType.storageWrite,
          message: 'Не удалось начислить награду за сессию. Повтор безопасен.',
          cause: error,
          stackTrace: stackTrace,
        );
      }
    });
  }

  Future<T> _serialize<T>(Future<T> Function() operation) {
    final Completer<T> completer = Completer<T>();

    _queue = _queue.then((_) async {
      try {
        completer.complete(await operation());
      } catch (error, stackTrace) {
        // Ошибка не поглощается: уходит в результат операции, а очередь
        // продолжает работу (M42-17, R42-09).
        completer.completeError(error, stackTrace);
      }
    });

    return completer.future;
  }
}

/// Провайдер сервиса наград (D-01): один экземпляр на контейнер
/// Riverpod поверх того же ProfileStore, что используют экраны.
/// Сериализация начислений действует внутри одного экземпляра:
/// создавайте RewardService только через этот провайдер.
final rewardServiceProvider = Provider<RewardService>((ref) {
  return RewardService(ref.watch(profileStoreProvider));
});
