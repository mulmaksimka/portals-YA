/// Завершение урока и выдача награды за первое прохождение
/// (файл №17 патча второго асистента).
///
/// Адаптация под проект: отдельного счётчика завершённых уроков
/// (`setCompletedLessons` из патча) в ProfileStore нет — счётчик
/// вычисляется из списка ID завершённых уроков. В хранилище пишется
/// только один список, поэтому рассинхрон между записями из примечания
/// патча невозможен.

library;

import '../storage/profile_keys.dart';
import '../storage/profile_store.dart';
import 'reward_config.dart';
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
  })  : _profileStore = profileStore,
        _rewardService = rewardService;

  final ProfileStore _profileStore;
  final RewardService _rewardService;

  Future<LessonCompletionResult> complete(String lessonId) async {
    final String id = lessonId.trim();
    if (id.isEmpty) {
      throw ArgumentError.value(
        lessonId,
        'lessonId',
        'Идентификатор урока не может быть пустым.',
      );
    }

    final Set<String> completed = _completedLessonIds;
    final bool alreadyCompleted = completed.contains(id);

    if (alreadyCompleted) {
      return LessonCompletionResult(
        lessonId: id,
        wasAlreadyCompleted: true,
        rewardResult: RewardResult(
          reward: const Reward(xp: 0, coins: 0),
          wasApplied: false,
          totalXp: _profileStore.xp,
          totalCoins: _profileStore.coins,
        ),
        completedLessonCount: completed.length,
      );
    }

    completed.add(id);

    // Единственная запись профиля: список ID — источник истины.
    // Счётчик завершённых уроков вычисляется из этого списка.
    await _profileStore.setRawValue(
      ProfileKeys.completedLessonIds,
      completed.toList(growable: false),
    );

    final Reward reward = RewardConfig.lessonReward(
      firstCompletion: true,
    );

    final RewardResult rewardResult = await _rewardService.grant(
      eventId: 'lesson:$id:first-completion',
      reward: reward,
    );

    return LessonCompletionResult(
      lessonId: id,
      wasAlreadyCompleted: false,
      rewardResult: rewardResult,
      completedLessonCount: completed.length,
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
