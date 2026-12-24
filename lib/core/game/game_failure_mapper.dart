// Преобразователь исключений в типизированные ошибки (Файл № 34).
//
// Классифицируем ошибку на границе операции (чтение, запись,
// декодирование, проверка входных данных), а не по тексту сообщений
// библиотек: поиск по тексту ломается при обновлении зависимостей.
import 'game_failure.dart';

/// Операции, на границе которых выполняется классификация ошибок.
enum GameOperation {
  readProgress,
  writeProgress,
  decodeProgress,
  completeLesson,
  grantReward,
  migration,
  configuration,
}

class GameFailureMapper {
  /// Преобразует исключение в понятную приложению категорию,
  /// не скрывая исходную причину.
  static GameFailure map(
    Object error,
    StackTrace stackTrace, {
    required GameOperation operation,
  }) {
    // Не оборачиваем повторно уже обработанную ошибку.
    if (error is GameFailure) {
      return error;
    }

    if (operation == GameOperation.configuration) {
      return GameFailure(
        type: GameFailureType.configuration,
        message: 'Ошибка настройки игрового ядра.',
        cause: error,
        stackTrace: stackTrace,
      );
    }

    if (operation == GameOperation.decodeProgress &&
        error is FormatException) {
      return GameFailure(
        type: GameFailureType.corruptedProgress,
        message: 'Не удалось прочитать сохранённый прогресс.',
        cause: error,
        stackTrace: stackTrace,
      );
    }

    if (operation == GameOperation.readProgress) {
      return GameFailure(
        type: GameFailureType.storageRead,
        message: 'Не удалось загрузить прогресс.',
        cause: error,
        stackTrace: stackTrace,
      );
    }

    if (operation == GameOperation.writeProgress) {
      return GameFailure(
        type: GameFailureType.storageWrite,
        message: 'Не удалось сохранить прогресс.',
        cause: error,
        stackTrace: stackTrace,
      );
    }

    if (error is ArgumentError &&
        (operation == GameOperation.completeLesson ||
            operation == GameOperation.grantReward)) {
      return GameFailure(
        type: GameFailureType.invalidInput,
        message: 'Получены некорректные данные операции.',
        cause: error,
        stackTrace: stackTrace,
      );
    }

    return GameFailure(
      type: GameFailureType.unknown,
      message: 'Не удалось выполнить операцию.',
      cause: error,
      stackTrace: stackTrace,
    );
  }
}
