// Состояние игрового ядра для UI (Файл № 31).
//
// Контроллер объединяет операции репозитория и AsyncValue-состояние
// для экранов: UI читает gameProgressControllerProvider, а завершение
// урока запускает из обработчика события через finishLesson(), не из
// build(). Экраны подключаются только к этому провайдеру: параллельное
// чтение старого gameProgressProvider не использовать — иначе на
// экране могут показаться два независимых состояния.
//
// Успешное сохранение не показывать пользователю, пока finishLesson()
// не вернулся без ошибки.
//
// Адаптация патча под проект: поле снимка называется xp (в патче
// experience); Riverpod закреплён 2.5.1 — AsyncNotifier доступен;
// продуктовые значения LessonCompletionPolicy по-прежнему задаёт
// приложение при подключении экранов (дефолтов в провайдере нет).
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'game_providers.dart';

import 'game_progress_snapshot.dart';

import 'game_session_coordinator.dart';

class GameProgressController
    extends AsyncNotifier<GameProgressSnapshot> {
  @override
  Future<GameProgressSnapshot> build() {
    return ref.watch(gameProgressRepositoryProvider).load();
  }

  Future<LessonCompletionOutcome> finishLesson(
    LessonSessionResult session, {
    DateTime? at,
  }) async {
    state = const AsyncLoading<GameProgressSnapshot>();
    try {
      final LessonCompletionOutcome outcome = await ref
          .read(gameSessionCoordinatorProvider)
          .finishLesson(session, at: at);

      state = AsyncData<GameProgressSnapshot>(
        outcome.progress,
      );

      return outcome;
    } catch (error, stackTrace) {
      state = AsyncError<GameProgressSnapshot>(
        error,
        stackTrace,
      );
      rethrow;
    }
  }

  Future<GameProgressSnapshot> reload() async {
    state = const AsyncLoading<GameProgressSnapshot>();
    try {
      final GameProgressSnapshot snapshot =
          await ref.read(gameProgressRepositoryProvider).load();

      state = AsyncData<GameProgressSnapshot>(snapshot);

      return snapshot;
    } catch (error, stackTrace) {
      state = AsyncError<GameProgressSnapshot>(
        error,
        stackTrace,
      );
      rethrow;
    }
  }
}

final gameProgressControllerProvider =
    AsyncNotifierProvider<
        GameProgressController, GameProgressSnapshot>(
  GameProgressController.new,
);
