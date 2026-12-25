/// Построение снимка прогресса из фактических данных (INC-048, файл №22).
///
/// Builder не является вторым источником прогресса (DEC-017): он
/// строит view-модель из переданных значений. Устаревшие идентификаторы
/// уроков из прогресса не удаляются (вкладка разработчика — отдельное
/// решение владельца); проценты вычисляются по актуальному каталогу.
library;

import 'player_progress_snapshot.dart';

abstract final class PlayerProgressBuilder {
  /// Строит снимок прогресса из балансов и списков идентификаторов.
  ///
  /// [availableLessonIds] — актуальный каталог уроков;
  /// [completedLessonIds] — идентификаторы из фактического профиля
  /// (могут содержать устаревшие уроки).
  ///
  /// Бросает [ArgumentError] для пустых и дублирующихся ID каталога,
  /// [StateError] для пустых ID в прогрессе и ID, отсутствующих в
  /// каталоге.
  static PlayerProgressSnapshot build({
    required int xp,
    required int coins,
    required int streak,
    required List<String> availableLessonIds,
    required List<String> completedLessonIds,
  }) {
    final Set<String> catalog = <String>{};
    for (final String id in availableLessonIds) {
      if (id.trim().isEmpty) {
        throw ArgumentError.value(
            availableLessonIds, 'availableLessonIds', 'Пустой ID каталога.');
      }
      if (!catalog.add(id)) {
        throw ArgumentError.value(
            availableLessonIds, 'availableLessonIds', 'Дубликат ID каталога.');
      }
    }

    final Set<String> completed = <String>{};
    for (final String id in completedLessonIds) {
      if (id.trim().isEmpty) {
        throw StateError(
            'Пустой ID завершённого урока в профиле (INC-048).');
      }
      if (!catalog.contains(id)) {
        throw StateError('Завершённый урок отсутствует в каталоге: $id');
      }
      completed.add(id);
    }

    return PlayerProgressSnapshot(
      xp: xp,
      coins: coins,
      streak: streak,
      completedLessons: completed.length,
      totalLessons: catalog.length,
    );
  }
}
