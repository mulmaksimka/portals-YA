// Типизированные ошибки игрового ядра (Файл № 33 патча второго
// асистента).
//
// Единый контракт ошибок: технические исключения не попадают в UI
// напрямую. Исходное исключение сохраняется в cause для диагностики,
// но не должно показываться пользователю.
//
// Важно: requiresRecovery не означает разрешение на автоматический
// сброс профиля.

/// Категории ошибок игрового ядра.
enum GameFailureType {
  invalidInput,
  corruptedProgress,
  storageRead,
  storageWrite,
  clockRollback,
  unsupportedSchema,
  operationInProgress,
  configuration,
  unknown,
}

/// Типизированная ошибка игрового ядра.
///
/// Исходное исключение сохраняется для диагностики,
/// но не должно напрямую отображаться пользователю.
class GameFailure implements Exception {
  const GameFailure({
    required this.type,
    required this.message,
    this.cause,
    this.stackTrace,
  });

  final GameFailureType type;
  final String message;
  final Object? cause;
  final StackTrace? stackTrace;

  /// Разрешено ли предложить пользователю повтор операции.
  ///
  /// Автоматический повтор записи здесь не выполняется.
  bool get canRetry {
    switch (type) {
      case GameFailureType.storageRead:
      case GameFailureType.storageWrite:
      case GameFailureType.operationInProgress:
        return true;
      case GameFailureType.invalidInput:
      case GameFailureType.corruptedProgress:
      case GameFailureType.clockRollback:
      case GameFailureType.unsupportedSchema:
      case GameFailureType.configuration:
      case GameFailureType.unknown:
        return false;
    }
  }

  /// Требуется ли вмешательство для восстановления данных.
  bool get requiresRecovery {
    return type == GameFailureType.corruptedProgress ||
        type == GameFailureType.unsupportedSchema;
  }

  @override
  String toString() {
    return 'GameFailure(type: $type, message: $message)';
  }
}
