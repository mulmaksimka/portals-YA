// Тесты версионированной модели снимка игрового прогресса (INC-040).
//
// Матрица M40-01..M40-18 из ТЗ INC-040. Сравнение карт — по
// содержимому (expect с equals); порядок ключей и порядок элементов
// множеств контрактом не являются.

import 'package:flutter_test/flutter_test.dart';
import 'package:portals/core/game/daily_goal_service.dart';
import 'package:portals/core/game/game_failure.dart';
import 'package:portals/core/game/game_progress_snapshot.dart';

Map<String, Object?> validSnapshotMap() {
  return <String, Object?>{
    'schemaVersion': 1,
    'xp': 100,
    'coins': 50,
    'completedLessonIds': <String>['lesson_001'],
    'processedRewardEvents': <String>[
      'lesson:lesson_001:first-completion',
    ],
    'dailyGoal': <String, Object?>{
      'dayKey': 20468,
      'target': 3,
      'lessonIds': <String>['lesson_001'],
    },
    'updatedAt': '2026-01-15T12:00:00.000Z',
  };
}

void main() {
  test('M40-01: новый снимок и empty() содержат schemaVersion 1', () {
    final snapshot = GameProgressSnapshot.empty();

    expect(snapshot.toMap()['schemaVersion'], 1);

    final Map<String, Object?> fresh =
        GameProgressSnapshot.empty(now: DateTime.utc(2026, 1, 15))
            .toMap();

    expect(fresh['schemaVersion'], 1);
  });

  test('M40-02: исторический снимок читается, повторная сериализация даёт v1', () {
    final Map<String, Object?> historical = validSnapshotMap()
      ..remove('schemaVersion');

    final snapshot = GameProgressSnapshot.fromMap(historical);

    expect(snapshot, isNotNull);
    expect(snapshot!.xp, 100);
    expect(snapshot.coins, 50);

    final Map<String, Object?> encoded = snapshot.toMap();

    expect(encoded['schemaVersion'], 1);
    expect(encoded['xp'], 100);
    expect(encoded['coins'], 50);
    expect(encoded['completedLessonIds'], <String>['lesson_001']);
    expect(encoded['updatedAt'], '2026-01-15T12:00:00.000Z');
  });

  test('M40-03: корректный v1 сохраняет значения всех известных полей', () {
    final snapshot = GameProgressSnapshot.fromMap(validSnapshotMap())!;

    expect(snapshot.xp, 100);
    expect(snapshot.coins, 50);
    expect(snapshot.completedLessonIds, <String>['lesson_001']);
    expect(
      snapshot.processedRewardEvents,
      <String>['lesson:lesson_001:first-completion'],
    );
    expect(snapshot.dailyGoal.dayKey, 20468);
    expect(snapshot.dailyGoal.target, 3);
    expect(snapshot.dailyGoal.lessonIds, <String>['lesson_001']);
    expect(snapshot.updatedAt.isUtc, isTrue);
  });

  test('M40-04: будущая версия — unsupportedSchema', () {
    expect(
      () => GameProgressSnapshot.fromMap(
        validSnapshotMap()..['schemaVersion'] = 2,
      ),
      throwsA(
        isA<GameFailure>().having(
          (failure) => failure.type,
          'type',
          GameFailureType.unsupportedSchema,
        ),
      ),
    );

    expect(
      () => GameProgressSnapshot.fromMap(
        validSnapshotMap()..['schemaVersion'] = 99,
      ),
      throwsA(
        isA<GameFailure>().having(
          (failure) => failure.message,
          'message',
          contains('Обновите приложение'),
        ),
      ),
    );
  });

  test('M40-05: повреждённые значения версии дают null без исключений', () {
    final List<Object?> damagedVersions = <Object?>[
      null,
      true,
      false,
      '1',
      1.0,
      0,
      -1,
      -99,
      double.nan,
      double.infinity,
      double.negativeInfinity,
    ];

    for (final Object? version in damagedVersions) {
      final Map<String, Object?> raw = validSnapshotMap()
        ..['schemaVersion'] = version;

      expect(
        GameProgressSnapshot.fromMap(raw),
        isNull,
        reason: 'версия $version должна отклоняться как повреждение',
      );
    }
  });

  test('M40-06: отсутствие каждого обязательного поля даёт null', () {
    const List<String> requiredKeys = <String>[
      'xp',
      'coins',
      'completedLessonIds',
      'processedRewardEvents',
      'dailyGoal',
      'updatedAt',
    ];

    for (final String key in requiredKeys) {
      final Map<String, Object?> withVersion = validSnapshotMap()
        ..remove(key);

      expect(
        GameProgressSnapshot.fromMap(withVersion),
        isNull,
        reason: 'v1 без "$key" должен отклоняться',
      );

      final Map<String, Object?> historical = withVersion
        ..remove('schemaVersion');

      expect(
        GameProgressSnapshot.fromMap(historical),
        isNull,
        reason: 'исторический снимок без "$key" должен отклоняться',
      );
    }
  });

  test('M40-07: неверный тип каждого обязательного поля даёт null', () {
    final Map<String, Object> wrongTypes = <String, Object>{
      'xp': '5',
      'coins': 3.5,
      'completedLessonIds': 'lesson_001',
      'processedRewardEvents': 5,
      'dailyGoal': 'goal',
      'updatedAt': 42,
    };

    for (final MapEntry<String, Object> entry in wrongTypes.entries) {
      final Map<String, Object?> raw = validSnapshotMap()
        ..[entry.key] = entry.value;

      expect(
        GameProgressSnapshot.fromMap(raw),
        isNull,
        reason:
            '"${entry.key}" типа ${entry.value.runtimeType} '
            'должен отклоняться',
      );
    }

    // И во входном формате вместо снимка.
    expect(GameProgressSnapshot.fromMap(null), isNull);
    expect(GameProgressSnapshot.fromMap('snapshot'), isNull);
    expect(GameProgressSnapshot.fromMap(42), isNull);
    expect(
      GameProgressSnapshot.fromMap(<Object>['not', 'a', 'map']),
      isNull,
    );
  });

  test('M40-08: отрицательные, дробные, NaN и бесконечные xp/coins дают null', () {
    final List<Object?> damagedValues = <Object?>[
      -1,
      -100,
      10.5,
      25.0,
      -0.5,
      double.nan,
      double.infinity,
      double.negativeInfinity,
    ];

    for (final String key in const <String>['xp', 'coins']) {
      for (final Object? value in damagedValues) {
        final Map<String, Object?> raw = validSnapshotMap()
          ..[key] = value;

        expect(
          GameProgressSnapshot.fromMap(raw),
          isNull,
          reason: '$key = $value должен отклоняться без toInt()',
        );
      }
    }
  });

  test('M40-09: пустые, пробельные и нестроковые ID дают null', () {
    final List<Object?> damagedIds = <Object?>['', ' ', '  ', 5, null];

    for (final Object? id in damagedIds) {
      final Map<String, Object?> raw = validSnapshotMap()
        ..['completedLessonIds'] = <Object?>[id];

      expect(
        GameProgressSnapshot.fromMap(raw),
        isNull,
        reason: 'ID "$id" в completedLessonIds должен отклоняться',
      );

      final Map<String, Object?> rawEvents = validSnapshotMap()
        ..['processedRewardEvents'] = <Object?>[id];

      expect(
        GameProgressSnapshot.fromMap(rawEvents),
        isNull,
        reason: 'ID "$id" в processedRewardEvents должен отклоняться',
      );

      final Map<String, Object?> rawGoal = validSnapshotMap()
        ..['dailyGoal'] = <String, Object?>{
          'dayKey': 20468,
          'target': 3,
          'lessonIds': <Object?>[id],
        };

      expect(
        GameProgressSnapshot.fromMap(rawGoal),
        isNull,
        reason: 'ID "$id" в dailyGoal.lessonIds должен отклоняться',
      );
    }
  });

  test('M40-10: пустые коллекции допустимы, дубликаты сворачиваются', () {
    final Map<String, Object?> raw = validSnapshotMap()
      ..['completedLessonIds'] = <String>[]
      ..['processedRewardEvents'] = <String>[]
      ..['dailyGoal'] = <String, Object?>{
        'dayKey': 20468,
        'target': 3,
        'lessonIds': <String>[],
      };

    final snapshot = GameProgressSnapshot.fromMap(raw)!;

    expect(snapshot.completedLessonIds, isEmpty);
    expect(snapshot.processedRewardEvents, isEmpty);
    expect(snapshot.dailyGoal.lessonIds, isEmpty);

    final Map<String, Object?> duplicated = validSnapshotMap()
      ..['completedLessonIds'] = <String>[
        'a',
        'a',
        'lesson_001',
        'a',
      ];

    expect(
      GameProgressSnapshot.fromMap(duplicated)!.completedLessonIds,
      <String>{'a', 'lesson_001'},
    );
  });

  test('M40-11: непустой ID с пробелами по краям сохраняется буквально', () {
    final Map<String, Object?> raw = validSnapshotMap()
      ..['completedLessonIds'] = <String>[' lesson_1 '];

    expect(
      GameProgressSnapshot.fromMap(raw)!.completedLessonIds,
      contains(' lesson_1 '),
    );
  });

  test('M40-12: некорректный dailyGoal.target даёт null', () {
    final List<Object?> damagedTargets = <Object?>[
      0,
      -1,
      3.5,
      '3',
      null,
      double.infinity,
    ];

    for (final Object? target in damagedTargets) {
      final Map<String, Object?> raw = validSnapshotMap()
        ..['dailyGoal'] = <String, Object?>{
          'dayKey': 20468,
          'target': target,
          'lessonIds': <String>['lesson_001'],
        };

      expect(
        GameProgressSnapshot.fromMap(raw),
        isNull,
        reason: 'dailyGoal.target = $target должен отклоняться',
      );
    }
  });

  test('M40-13: отрицательный dayKey допустим', () {
    final Map<String, Object?> raw = validSnapshotMap()
      ..['dailyGoal'] = <String, Object?>{
        'dayKey': -5,
        'target': 3,
        'lessonIds': <String>['lesson_001'],
      };

    expect(
      GameProgressSnapshot.fromMap(raw)!.dailyGoal.dayKey,
      -5,
    );
  });

  test('M40-14: неизвестные поля обоих уровней переживают чтение, copyWith и запись', () {
    final Map<String, Object?> raw = validSnapshotMap()
      ..['futureFeature'] = <String, Object?>{
        'enabled': true,
        'level': 3,
      }
      ..['dailyGoal'] = <String, Object?>{
        'dayKey': 20468,
        'target': 3,
        'lessonIds': <String>['lesson_001'],
        'futureGoalField': 'keep-me',
      };

    final snapshot = GameProgressSnapshot.fromMap(raw)!;

    final Map<String, Object?> encoded = snapshot.toMap();

    expect(
      encoded['futureFeature'],
      <String, Object?>{'enabled': true, 'level': 3},
    );
    expect(
      (encoded['dailyGoal'] as Map<String, Object?>)
          ['futureGoalField'],
      'keep-me',
    );

    final updated = snapshot.copyWith(xp: snapshot.xp + 1);

    final Map<String, Object?> encodedUpdated = updated.toMap();

    expect(updated.xp, 101);
    expect(
      encodedUpdated['futureFeature'],
      <String, Object?>{'enabled': true, 'level': 3},
    );
    expect(
      (encodedUpdated['dailyGoal'] as Map<String, Object?>)
          ['futureGoalField'],
      'keep-me',
    );

    // При замене dailyGoal его неизвестные поля сохраняются.
    final replaced = snapshot.copyWith(
      dailyGoal: _newDailyGoal(),
    );

    expect(
      (replaced.toMap()['dailyGoal'] as Map<String, Object?>)
          ['futureGoalField'],
      'keep-me',
    );
  });

  test('M40-15: изменение входных коллекций после чтения не меняет модель', () {
    final Map<String, Object?> raw = validSnapshotMap()
      ..['futureFeature'] = <String, Object?>{'enabled': true}
      ..['dailyGoal'] = <String, Object?>{
        'dayKey': 20468,
        'target': 3,
        'lessonIds': <String>['lesson_001'],
        'futureGoalField': 'keep-me',
      };

    final snapshot = GameProgressSnapshot.fromMap(raw)!;

    (raw['completedLessonIds'] as List<String>).add('hacked');
    ((raw['dailyGoal'] as Map<String, Object?>)['lessonIds']
            as List<String>)
        .add('hacked');
    (raw['dailyGoal'] as Map<String, Object?>)['futureGoalField'] =
        'hacked';
    (raw['futureFeature'] as Map<String, Object?>)['enabled'] = false;

    final Map<String, Object?> encoded = snapshot.toMap();

    expect(
      encoded['completedLessonIds'],
      <String>['lesson_001'],
    );
    expect(
      (encoded['dailyGoal'] as Map<String, Object?>)['lessonIds'],
      <String>['lesson_001'],
    );
    expect(
      (encoded['dailyGoal'] as Map<String, Object?>)
          ['futureGoalField'],
      'keep-me',
    );
    expect(
      encoded['futureFeature'],
      <String, Object?>{'enabled': true},
    );
  });

  test('M40-16: изменение результата toMap() не меняет модель', () {
    final snapshot = GameProgressSnapshot.fromMap(
      validSnapshotMap()..['futureFeature'] = <String, Object?>{
        'enabled': true,
      },
    )!;

    final Map<String, Object?> first = snapshot.toMap();

    first['xp'] = 999;
    ((first['dailyGoal'] as Map<String, Object?>)['lessonIds']
            as List<String>)
        .add('hacked');
    (first['futureFeature'] as Map<String, Object?>)['enabled'] =
        false;

    final Map<String, Object?> second = snapshot.toMap();

    expect(second['xp'], 100);
    expect(
      (second['dailyGoal'] as Map<String, Object?>)['lessonIds'],
      <String>['lesson_001'],
    );
    expect(
      second['futureFeature'],
      <String, Object?>{'enabled': true},
    );
    expect(
      GameProgressSnapshot.fromMap(second)!.xp,
      100,
    );
  });

  test('M40-17: неподдерживаемые и циклические расширения дают null', () {
    // Посторонний тип.
    expect(
      GameProgressSnapshot.fromMap(
        validSnapshotMap()..['weird'] = DateTime.now(),
      ),
      isNull,
    );

    // Нестроковый ключ карты.
    expect(
      GameProgressSnapshot.fromMap(
        validSnapshotMap()..['badMap'] = <Object, Object?>{1: 'x'},
      ),
      isNull,
    );

    // Бесконечный double.
    expect(
      GameProgressSnapshot.fromMap(
        validSnapshotMap()..['infVal'] = double.infinity,
      ),
      isNull,
    );

    // Прямой цикл списка.
    final List<Object?> cyclicList = <Object?>[];
    cyclicList.add(cyclicList);

    expect(
      GameProgressSnapshot.fromMap(
        validSnapshotMap()..['futureCycle'] = cyclicList,
      ),
      isNull,
    );

    // Цикл через карту.
    final Map<String, Object?> cyclicMap = <String, Object?>{};
    cyclicMap['self'] = cyclicMap;

    expect(
      GameProgressSnapshot.fromMap(
        validSnapshotMap()..['futureCycle'] = cyclicMap,
      ),
      isNull,
    );

    // Вложенный цикл.
    final List<Object?> outer = <Object?>[];
    final Map<String, Object?> inner = <String, Object?>{
      'back': outer,
    };
    outer.add(inner);

    expect(
      GameProgressSnapshot.fromMap(
        validSnapshotMap()..['futureCycle'] = outer,
      ),
      isNull,
    );
  });

  test('M40-18: нормализация времени в UTC', () {
    final snapshot = GameProgressSnapshot.fromMap(validSnapshotMap())!;

    expect(snapshot.updatedAt.isUtc, isTrue);

    // Наивная дата без зоны: модель хранит UTC-нормализованное время.
    final Map<String, Object?> naive = validSnapshotMap()
      ..['updatedAt'] = '2026-01-15T12:00:00.000';

    final naiveSnapshot = GameProgressSnapshot.fromMap(naive)!;

    expect(naiveSnapshot.updatedAt.isUtc, isTrue);
    expect(
      naiveSnapshot.toMap()['updatedAt'],
      naiveSnapshot.updatedAt.toIso8601String(),
    );
  });

  test('M40-19: повторное декодирование и кодирование дают одинаковые карты', () {
    final Map<String, Object?> raw = validSnapshotMap()
      ..['futureFeature'] = <String, Object?>{'enabled': true};

    final snapshot = GameProgressSnapshot.fromMap(raw)!;

    final Map<String, Object?> first = snapshot.toMap();
    final Map<String, Object?> second =
        GameProgressSnapshot.fromMap(first)!.toMap();

    expect(second, equals(first));
  });
}

DailyGoalState _newDailyGoal() {
  return DailyGoalState(
    dayKey: 0,
    target: 3,
    lessonIds: <String>{},
  );
}
