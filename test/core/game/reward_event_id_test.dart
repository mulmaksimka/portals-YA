// Тесты единой политики идентификаторов событий наград (INC-043).

import 'package:flutter_test/flutter_test.dart';
import 'package:portals/core/game/reward_event_id.dart';

void main() {
  group('RewardEventId.normalize', () {
    test('обрезает внешние пробелы и сохраняет регистр', () {
      expect(RewardEventId.normalize('  Event : A  '), 'Event : A');
    });

    test('пустой идентификатор отклоняется', () {
      expect(
        () => RewardEventId.normalize('   '),
        throwsA(isA<ArgumentError>()),
      );
      expect(
        () => RewardEventId.normalize(''),
        throwsA(isA<ArgumentError>()),
      );
    });

    test('normalizeLessonId применяет ту же политику к урокам', () {
      expect(RewardEventId.normalizeLessonId(' a1_lesson '), 'a1_lesson');
      expect(
        () => RewardEventId.normalizeLessonId(' '),
        throwsA(isA<ArgumentError>()),
      );
    });
  });
}
