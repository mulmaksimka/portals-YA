/// Начисление наград (файл №13 патча второго асистента).
///
/// Интегрирован под фактические имена проекта: опыт называется `xp`
/// (не `experience`), начисление — через ProfileStore.addXp/addCoins.
///
/// Сервис отделяет игровую награду от конкретного экрана. Он начисляет
/// опыт и монеты один раз на событие, если вызывающая сторона передаёт
/// стабильный уникальный eventId.

library;

import '../storage/profile_keys.dart';
import '../storage/profile_store.dart';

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
class RewardResult {
  const RewardResult({
    required this.reward,
    required this.wasApplied,
    required this.totalXp,
    required this.totalCoins,
  });

  final Reward reward;
  final bool wasApplied;
  final int totalXp;
  final int totalCoins;
}

/// Выдаёт награды и защищает от повторного начисления.
///
/// Для дедупликации хранится набор уже обработанных `eventId`.
/// Идентификатор события должен сохраняться при повторной попытке
/// отправить результат, например `lesson:lesson_01:attempt_42`.
class RewardService {
  RewardService(this._profileStore);

  final ProfileStore _profileStore;

  static const int _maxRememberedEvents = 2000;

  Future<RewardResult> grant({
    required String eventId,
    required Reward reward,
  }) async {
    final String id = eventId.trim();
    if (id.isEmpty) {
      throw ArgumentError.value(
        eventId,
        'eventId',
        'Идентификатор события не может быть пустым.',
      );
    }
    reward.validate();

    final Set<String> processed = _readProcessedEvents();
    if (processed.contains(id)) {
      return RewardResult(
        reward: reward,
        wasApplied: false,
        totalXp: _profileStore.xp,
        totalCoins: _profileStore.coins,
      );
    }

    // Сначала сохраняем отметку события, чтобы повторный вызов
    // после частичной ошибки не выдал награду второй раз.
    processed.add(id);
    final List<String> bounded = processed
        .toList(growable: false)
        .reversed
        .take(_maxRememberedEvents)
        .toList(growable: false);
    await _profileStore.setRawValue(
      ProfileKeys.processedRewardEvents,
      bounded,
    );

    // Важный нюанс из патча: Hive не делает транзакцию сразу между
    // отметкой события, опытом и монетами. При сбое между записями
    // награда может быть выдана частично, а повторное начисление
    // заблокируется. Для MVP это лучше, чем риск двойной выдачи, но
    // при дальнейшем расширении нужно хранить баланс и журнал наград
    // в одной атомарно сохраняемой структуре.
    final int totalXp = await _profileStore.addXp(reward.xp);
    final int totalCoins = await _profileStore.addCoins(reward.coins);

    return RewardResult(
      reward: reward,
      wasApplied: true,
      totalXp: totalXp,
      totalCoins: totalCoins,
    );
  }

  Set<String> _readProcessedEvents() {
    final Object? raw =
        _profileStore.rawValue(ProfileKeys.processedRewardEvents);
    if (raw is! Iterable) return <String>{};
    return raw
        .whereType<String>()
        .where((String id) => id.isNotEmpty)
        .toSet();
  }
}
