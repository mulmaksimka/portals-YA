/// Единая политика идентификаторов событий наград (INC-043, файл №1).
///
/// Правила:
/// - пустые идентификаторы запрещены;
/// - внешние пробелы не являются частью идентификатора;
/// - регистр сохраняется;
/// - формат существующих идентификаторов не меняется (DEC-013).
///
/// Используется одновременно RewardService, ProfileLogic, завершением
/// уроков и будущими игровыми сервисами: правила обработки одного и
/// того же идентификатора не должны различаться между компонентами.
abstract final class RewardEventId {
  /// Нормализует идентификатор события награды: обрезает внешние
  /// пробелы и запрещает пустые значения.
  static String normalize(String value) {
    final String normalized = value.trim();
    if (normalized.isEmpty) {
      throw ArgumentError.value(
        value,
        'eventId',
        'Идентификатор события награды не может быть пустым.',
      );
    }
    return normalized;
  }

  /// Нормализует идентификатор урока по той же политике.
  static String normalizeLessonId(String value) {
    final String normalized = value.trim();
    if (normalized.isEmpty) {
      throw ArgumentError.value(
        value,
        'lessonId',
        'Идентификатор урока не может быть пустым.',
      );
    }
    return normalized;
  }
}
