// Тесты неизменяемого снимка прогресса (INC-048, файл №28).

import 'package:flutter_test/flutter_test.dart';
import 'package:portals/core/game/player_progress_builder.dart';
import 'package:portals/core/game/player_progress_delta.dart';
import 'package:portals/core/game/player_progress_snapshot.dart';

void main() {
  group('PlayerProgressSnapshot', () {
    test('пустой каталог: проценты и остатки без ошибок', () {
      final PlayerProgressSnapshot snapshot = PlayerProgressSnapshot(
        xp: 0,
        coins: 0,
        streak: 0,
        completedLessons: 0,
        totalLessons: 0,
      );

      expect(snapshot.completionRatio, 0.0);
      expect(snapshot.completionPercent, 0);
      expect(snapshot.remainingLessons, 0);
      expect(snapshot.hasStarted, isFalse);
      expect(snapshot.isCompleted, isFalse);
    });

    test('вычисление прогресса по актуальному каталогу', () {
      final PlayerProgressSnapshot snapshot = PlayerProgressSnapshot(
        xp: 50,
        coins: 20,
        streak: 3,
        completedLessons: 4,
        totalLessons: 10,
      );

      expect(snapshot.completionRatio, closeTo(0.4, 0.0001));
      expect(snapshot.completionPercent, 40);
      expect(snapshot.remainingLessons, 6);
      expect(snapshot.hasStarted, isTrue);
      expect(snapshot.isCompleted, isFalse);
      expect(snapshot.hasActiveStreak, isTrue);
    });

    test('Builder: устаревшие уроки не удаляются, прогресс по каталогу', () {
      final PlayerProgressSnapshot snapshot = PlayerProgressBuilder.build(
        xp: 25,
        coins: 10,
        streak: 0,
        availableLessonIds: <String>['lesson_1', 'lesson_2', 'lesson_3'],
        completedLessonIds: <String>['lesson_1'],
      );

      expect(snapshot.completedLessons, 1);
      expect(snapshot.totalLessons, 3);
      expect(snapshot.completionPercent, 33);

      // Устаревший ID из прогресса не бросает, если он есть в каталоге:
      // в тесте ниже ID отсутствует в каталоге → StateError.
      expect(
        () => PlayerProgressBuilder.build(
          xp: 0,
          coins: 0,
          streak: 0,
          availableLessonIds: <String>['lesson_1', 'lesson_2'],
          completedLessonIds: <String>['lesson_removed'],
        ),
        throwsStateError,
      );
    });

    test('Delta: изменение баланса фиксируется, пустые дельты — нет', () {
      final PlayerProgressSnapshot before = PlayerProgressSnapshot(
        xp: 25,
        coins: 10,
        streak: 2,
        completedLessons: 1,
        totalLessons: 3,
      );

      final PlayerProgressSnapshot after = before.copyWith(
        xp: 50,
        coins: 5,
        completedLessons: 2,
      );

      final PlayerProgressDelta delta =
          PlayerProgressDelta(before: before, after: after);

      expect(delta.xpDelta, 25);
      expect(delta.coinDelta, -5);
      expect(delta.completedLessonsDelta, 1);
      expect(delta.completionPercentDelta, 33);
      expect(delta.hasXpGain, isTrue);
      expect(delta.hasCoinSpend, isTrue);
      expect(delta.hasLessonCompletion, isTrue);
      expect(delta.hasChanges, isTrue);
      expect(delta.hasStreakReset, isFalse);
      expect(delta.catalogSizeChanged, isFalse);
      expect(delta.reachedCompletion, isFalse);
    });

    test('равенство состояний: == и hashCode согласованы', () {
      final PlayerProgressSnapshot a = PlayerProgressSnapshot(
        xp: 10,
        coins: 5,
        streak: 1,
        completedLessons: 2,
        totalLessons: 4,
      );

      final PlayerProgressSnapshot b = a.copyWith();

      expect(a, b);
      expect(a.hashCode, b.hashCode);
      expect(a == a.copyWith(xp: 11), isFalse);
    });
  });
}
