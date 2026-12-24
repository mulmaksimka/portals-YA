// Тесты ежедневной цели (файл №23 патча второго асистента).
//
// Адаптация под проект: package:portals, реальное хранилище —
// HiveProfileStore над Hive-боксом во временной директории, dayKey —
// int epoch-day через CalendarPolicy (не строка YYYY-MM-DD).

import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:portals/core/game/daily_goal_service.dart';
import 'package:portals/core/storage/profile_store.dart';
import 'package:portals/core/time/calendar_policy.dart';

void main() {
  late Directory temporaryDirectory;
  late Box<dynamic> box;
  late ProfileStore profileStore;

  const String boxName = 'test_daily_goal';

  DailyGoalService createService({int target = 3}) {
    return DailyGoalService(
      profileStore,
      target: target,
    );
  }

  Future<void> openStorage() async {
    box = await Hive.openBox<dynamic>(
      boxName,
      path: temporaryDirectory.path,
    );

    profileStore = HiveProfileStore(box);
  }

  setUp(() async {
    temporaryDirectory = await Directory.systemTemp.createTemp(
      'portals_daily_goal_test_',
    );
    await openStorage();
  });

  tearDown(() async {
    if (box.isOpen) {
      await box.close();
    }

    if (await temporaryDirectory.exists()) {
      await temporaryDirectory.delete(recursive: true);
    }
  });

  group('DailyGoalService', () {
    final DateTime dayOne = DateTime.utc(
      2026,
      1,
      15,
      10,
    );

    final DateTime dayTwo = DateTime.utc(
      2026,
      1,
      16,
      10,
    );

    final int dayOneKey = CalendarPolicy.reviewDay(
      DateTime.utc(2026, 1, 15, 10),
    );

    final int dayTwoKey = CalendarPolicy.reviewDay(
      DateTime.utc(2026, 1, 16, 10),
    );

    test('новая цель начинается с нулевого прогресса', () {
      final service = createService();

      final state = service.current(at: dayOne);

      expect(state.dayKey, dayOneKey);
      expect(state.target, 3);
      expect(state.completed, 0);
      expect(state.remaining, 3);
      expect(state.isCompleted, isFalse);
      expect(state.progress, 0);
      expect(state.lessonIds, isEmpty);
    });

    test('успешный урок добавляется в цель', () async {
      final service = createService();

      final state = await service.recordLesson(
        'lesson_001',
        at: dayOne,
      );

      expect(state.dayKey, dayOneKey);
      expect(state.completed, 1);
      expect(state.remaining, 2);
      expect(state.isCompleted, isFalse);
      expect(state.lessonIds, contains('lesson_001'));
    });

    test('повтор одного урока не увеличивает прогресс', () async {
      final service = createService();

      await service.recordLesson(
        'lesson_001',
        at: dayOne,
      );

      final state = await service.recordLesson(
        'lesson_001',
        at: dayOne,
      );

      expect(state.completed, 1);
      expect(state.lessonIds, hasLength(1));
    });

    test('три разных урока завершают цель', () async {
      final service = createService();

      await service.recordLesson(
        'lesson_001',
        at: dayOne,
      );

      await service.recordLesson(
        'lesson_002',
        at: dayOne,
      );

      final state = await service.recordLesson(
        'lesson_003',
        at: dayOne,
      );

      expect(state.completed, 3);
      expect(state.remaining, 0);
      expect(state.isCompleted, isTrue);
      expect(state.progress, 1);
    });

    test('прогресс не превышает 100 процентов', () async {
      final service = createService(target: 2);

      await service.recordLesson(
        'lesson_001',
        at: dayOne,
      );

      await service.recordLesson(
        'lesson_002',
        at: dayOne,
      );

      final state = await service.recordLesson(
        'lesson_003',
        at: dayOne,
      );

      expect(state.completed, 3);
      expect(state.isCompleted, isTrue);
      expect(state.remaining, 0);
      expect(state.progress, 1);
    });

    test('следующий день создаёт новую цель', () async {
      final service = createService();

      await service.recordLesson(
        'lesson_001',
        at: dayOne,
      );

      final nextDay = service.current(at: dayTwo);

      expect(nextDay.dayKey, dayTwoKey);
      expect(nextDay.completed, 0);
      expect(nextDay.lessonIds, isEmpty);
    });

    test('прогресс сохраняется после повторного открытия Hive', () async {
      final service = createService();

      await service.recordLesson(
        'lesson_001',
        at: dayOne,
      );

      await service.recordLesson(
        'lesson_002',
        at: dayOne,
      );

      await box.close();
      await openStorage();

      final restoredService = createService();
      final restored = restoredService.current(at: dayOne);

      expect(restored.dayKey, dayOneKey);
      expect(restored.completed, 2);
      expect(
        restored.lessonIds,
        containsAll(<String>[
          'lesson_001',
          'lesson_002',
        ]),
      );
    });

    test('пустой ID урока отклоняется', () async {
      final service = createService();

      await expectLater(
        service.recordLesson(
          '   ',
          at: dayOne,
        ),
        throwsArgumentError,
      );

      expect(
        service.current(at: dayOne).completed,
        0,
      );
    });

    test('ID урока очищается от пробелов', () async {
      final service = createService();

      final state = await service.recordLesson(
        '  lesson_001  ',
        at: dayOne,
      );

      expect(state.lessonIds, contains('lesson_001'));
      expect(state.lessonIds, isNot(contains('  lesson_001  ')));
    });

    test('некорректная структура данных отклоняется', () async {
      final service = createService();

      await profileStore.setRawValue(
        DailyGoalService.storageKey,
        <String, Object?>{
          'dayKey': dayOneKey,
          'target': 3,
          'lessonIds': <Object?>[
            'lesson_001',
            42,
          ],
        },
      );

      expect(
        () => service.current(at: dayOne),
        throwsFormatException,
      );
    });

    test('откат системной даты не перезаписывает текущую цель', () async {
      final service = createService();

      await service.recordLesson(
        'lesson_001',
        at: dayTwo,
      );

      expect(
        () => service.current(at: dayOne),
        throwsStateError,
      );
    });

    test('некорректная цель не создаётся', () {
      expect(
        () => DailyGoalService(
          profileStore,
          target: 0,
        ),
        throwsArgumentError,
      );

      expect(
        () => DailyGoalService(
          profileStore,
          target: -1,
        ),
        throwsArgumentError,
      );
    });
  });
}
