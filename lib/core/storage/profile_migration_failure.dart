/// Типизированная ошибка миграции профиля (INC-041).
///
/// Появилась вместо «молчаливых» и необработанных исключений на границе
/// хранения: повреждение данных классифицируется отдельно от сбоя
/// чтения/записи, чтобы UI мог показать безопасный текст, а не техническое
/// исключение, и не запустить обычную инициализацию приложения.
///
/// Существующий [GameFailure] описывает ошибки игрового ядра и снимка
/// прогресса; профиль — отдельная граница хранения, поэтому общий тип
/// не переиспользуется (ТЗ INC-041, раздел 5).
enum ProfileMigrationFailureType {
  /// Значение `schemaVersion` повреждено (не int, либо int вне диапазона).
  corruptedSchemaVersion,

  /// Профиль сохранён более новой версией приложения — миграции запрещены.
  unsupportedSchemaVersion,

  /// Значение `streakLastDay` повреждено (не int, либо вне диапазона).
  corruptedStreakDay,

  /// Архив миграции стрика повреждён либо некорректен.
  corruptedStreakBackup,

  /// Словарные ключи (favorites, repeats, scout, reviewCards,
  /// reviewQueue) повреждены: ожидается строка, получено нечто иное,
  /// либо строка пустая и не может быть превращена в wordId (миграция
  /// v3 → v4, A3-06). Данные не удаляются — миграция останавливается.
  corruptedWordKeys,

  /// Сбой чтения Hive. Единственные типы, для которых допустим повтор.
  storageRead,

  /// Сбой записи Hive. Единственные типы, для которых допустим повтор.
  storageWrite,
}

class ProfileMigrationFailure implements Exception {
  const ProfileMigrationFailure({
    required this.type,
    required this.message,
    this.cause,
    this.stackTrace,
  });

  final ProfileMigrationFailureType type;

  final String message;

  /// Исходное исключение, если ошибка пришла из хранилища. Не показывается
  /// пользователю напрямую, хранится для диагностики и отчёта.
  final Object? cause;

  final StackTrace? stackTrace;

  /// Повтор допустим только при сбоях ввода-вывода; повреждение данных
  /// повтором не лечится и автоматический сброс профиля запрещён.
  bool get canRetry {
    return type == ProfileMigrationFailureType.storageRead ||
        type == ProfileMigrationFailureType.storageWrite;
  }

  @override
  String toString() {
    return 'ProfileMigrationFailure('
        'type: $type, message: $message)';
  }
}
