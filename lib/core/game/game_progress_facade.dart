// Безопасный адаптер игрового ядра (Файл № 36).
//
// Единая точка входа для UI: не изменяет публичные сигнатуры
// существующих репозитория и координатора. Неуспешное прохождение
// урока — это нормальный игровой результат, а не техническая ошибка
// приложения.
//
// Целевая схема: UI → GameProgressController → этот фасад →
// координатор/репозиторий → ProfileStore → Hive. Для загрузки
// прогресса фасад обращается к репозиторию напрямую, без координатора.
import 'game_failure_mapper.dart';

import 'game_progress_repository.dart';

import 'game_progress_snapshot.dart';

import 'game_result.dart';

import 'game_session_coordinator.dart';

class GameProgressFacade {
  const GameProgressFacade({
    required GameProgressRepository repository,
    required GameSessionCoordinator coordinator,
  })  : _repository = repository,
        _coordinator = coordinator;

  final GameProgressRepository _repository;

  final GameSessionCoordinator _coordinator;

  /// Загрузка текущего прогресса.
  Future<GameResult<GameProgressSnapshot>> load() {
    return runGameOperation<GameProgressSnapshot>(
      operation: GameOperation.readProgress,
      action: _repository.load,
    );
  }

  /// Обработка результата учебной сессии.
  Future<GameResult<LessonCompletionOutcome>> finishLesson(
    LessonSessionResult session, {
    DateTime? at,
  }) {
    return runGameOperation<LessonCompletionOutcome>(
      operation: GameOperation.completeLesson,
      action: () => _coordinator.finishLesson(
        session,
        at: at,
      ),
    );
  }
}
