// Тесты идемпотентного начисления наград (INC-042).
//
// Матрица M42-01..06, M42-08..20, M42-22..26, M42-28 на уровне
// RewardService и подстановки хранилища. Hive-интеграционные проверки
// (close/reopen, M42-29) — в reward_service_hive_test.dart.
//
// Регрессии существующего контракта (R42-12): все тесты прежнего
// reward_service_test.dart сохранены (выдача один раз, повтор без
// начисления, независимость событий, валидация, обрезка пробелов).

import 'package:flutter_test/flutter_test.dart';
import 'package:portals/core/game/reward_service.dart';
import 'package:portals/core/storage/in_memory_profile_store.dart';
import 'package:portals/core/storage/profile_keys.dart';

/// Класс сбоя хранилища для тестов точек отказа (M42-13..17):
/// подстановка ловит исключение в колбэке и оборачивает в GameFailure.
class _TestStorageException implements Exception {
  const _TestStorageException(this.message);

  final String message;

  @override
  String toString() => '_TestStorageException($message)';
}

Future<void> _expectFailure(
  Future<Object?> Function() action,
  GameFailureType type, {
  String? causeContains,
}) async {
  try {
    await action();
  } on GameFailure catch (error) {
    expect(error.type, type);
    if (causeContains != null) {
      expect(error.cause?.toString() ?? '', contains(causeContains));
    }
    return;
  }
  fail('ожидалась GameFailure, а операция прошла успешно');
}

void main() {
  late InMemoryProfileStore store;
  late RewardService service;

  setUp(() {
    store = InMemoryProfileStore();
    service = RewardService(store);
  });

  group('выдача награды (регрессии существующего контракта)', () {
    test('grant начисляет награду один раз', () async {
      final RewardResult result = await service.grant(
        eventId: 'lesson:lesson_01:attempt_42',
        reward: const Reward(xp: 10, coins: 5),
      );

      expect(result.wasApplied, isTrue);
      expect(result.totalXp, 10);
      expect(result.totalCoins, 5);
      expect(store.xp, 10);
      expect(store.coins, 5);
    });

    test('повторный grant того же eventId не начисляет награду', () async {
      await service.grant(
        eventId: 'lesson:lesson_01:attempt_42',
        reward: const Reward(xp: 10, coins: 5),
      );
      final RewardResult second = await service.grant(
        eventId: 'lesson:lesson_01:attempt_42',
        reward: const Reward(xp: 10, coins: 5),
      );

      expect(second.wasApplied, isFalse);
      expect(second.totalXp, 10);
      expect(second.totalCoins, 5);
      expect(store.xp, 10);
      expect(store.coins, 5);
    });

    test('разные eventId начисляются независимо', () async {
      await service.grant(
        eventId: 'lesson:lesson_01:attempt_42',
        reward: const Reward(xp: 10, coins: 5),
      );
      final RewardResult second = await service.grant(
        eventId: 'lesson:lesson_02:attempt_43',
        reward: const Reward(xp: 3, coins: 2),
      );

      expect(second.wasApplied, isTrue);
      expect(second.totalXp, 13);
      expect(second.totalCoins, 7);
    });

    test('отрицательная награда бросает ArgumentError', () async {
      await expectLater(
        () => service.grant(
          eventId: 'x',
          reward: const Reward(xp: -1, coins: 0),
        ),
        throwsArgumentError,
      );
      await expectLater(
        () => service.grant(
          eventId: 'x',
          reward: const Reward(xp: 0, coins: -1),
        ),
        throwsArgumentError,
      );
    });

    test('пустой eventId бросает ArgumentError', () async {
      await expectLater(
        () => service.grant(
          eventId: '   ',
          reward: const Reward(xp: 1, coins: 1),
        ),
        throwsArgumentError,
      );
    });

    test('пробелы в eventId обрезаются: дубль не начисляется', () async {
      await service.grant(
        eventId: 'lesson:lesson_01:attempt_42',
        reward: const Reward(xp: 10, coins: 5),
      );
      final RewardResult second = await service.grant(
        eventId: ' lesson:lesson_01:attempt_42  ',
        reward: const Reward(xp: 10, coins: 5),
      );

      expect(second.wasApplied, isFalse);
    });

    test('Reward.isEmpty различает пустую и непустую награду', () {
      expect(const Reward(xp: 0, coins: 0).isEmpty, isTrue);
      expect(const Reward(xp: 1, coins: 0).isEmpty, isFalse);
      expect(const Reward(xp: 0, coins: 1).isEmpty, isFalse);
    });
  });

  group('идемпотентность (INC-042)', () {
    test('M42-01: первое применение даёт статус applied и записывает реестр',
        () async {
      final RewardResult result = await service.grant(
        eventId: 'lesson:lesson_01:attempt_42',
        reward: const Reward(xp: 25, coins: 10),
      );

      expect(result.status, RewardGrantStatus.applied);
      expect(result.totalXp, 25);
      expect(result.totalCoins, 10);
      expect(
        store.rawValue(ProfileKeys.processedRewardEvents),
        contains('lesson:lesson_01:attempt_42'),
      );
    });

    test('M42-02: повтор того же события не меняет баланс и реестр', () async {
      await service.grant(
        eventId: 'evt',
        reward: const Reward(xp: 25, coins: 10),
      );
      final RewardResult second = await service.grant(
        eventId: 'evt',
        reward: const Reward(xp: 25, coins: 10),
      );

      expect(second.status, RewardGrantStatus.alreadyProcessed);
      expect(second.wasApplied, isFalse);
      expect(second.totalXp, 25);
      expect(second.totalCoins, 10);
      expect(store.xp, 25);
      expect(store.coins, 10);
      expect(
        (store.rawValue(ProfileKeys.processedRewardEvents) as List).length,
        1,
      );
    });

    test('M42-03: реестр живёт в хранилище — новый сервис не сбрасывает историю',
        () async {
      await service.grant(
        eventId: 'evt',
        reward: const Reward(xp: 25, coins: 10),
      );

      final RewardService another = RewardService(store);
      final RewardResult result = await another.grant(
        eventId: 'evt',
        reward: const Reward(xp: 25, coins: 10),
      );

      expect(result.status, RewardGrantStatus.alreadyProcessed);
      expect(store.xp, 25);
    });

    test('M42-05: дубликаты и пустые строки в реестре схлопываются', () async {
      await store.setRawValue(ProfileKeys.processedRewardEvents, <String>[
        'a',
        'a',
        '',
        'b',
      ]);

      await service.grant(eventId: 'c', reward: const Reward(xp: 1, coins: 1));

      final Object? raw = store.rawValue(ProfileKeys.processedRewardEvents);
      final Set<Object?> ids = (raw as List).toSet();
      expect(ids, containsAll(<String>['a', 'b', 'c']));
      expect(ids.length, 3);
    });

    test('M42-06: нулевая награда фиксирует событие; тот же ID '
        'не примет ненулевую награду позже', () async {
      final RewardResult first = await service.grant(
        eventId: 'evt',
        reward: const Reward(xp: 0, coins: 0),
      );
      expect(first.status, RewardGrantStatus.applied);

      final RewardResult second = await service.grant(
        eventId: 'evt',
        reward: const Reward(xp: 25, coins: 10),
      );
      expect(second.status, RewardGrantStatus.alreadyProcessed);
      expect(store.xp, 0);
      expect(store.coins, 0);
    });
  });

  group('валидация до записей (INC-042)', () {
    test('M42-07: пустой ID отклоняется до записи — реестр не создаётся',
        () async {
      await expectLater(
        () => service.grant(
          eventId: '  ',
          reward: const Reward(xp: 1, coins: 1),
        ),
        throwsArgumentError,
      );

      expect(
        store.rawValue(ProfileKeys.processedRewardEvents),
        isNull,
        reason: 'реестр не должен появляться после отклонённого события',
      );
      expect(store.xp, 0);
      expect(store.coins, 0);
    });

    test('M42-08: ID из одних пробелов отклоняется без записей', () async {
      await expectLater(
        () => service.grant(
          eventId: ' \t\n',
          reward: const Reward(xp: 1, coins: 1),
        ),
        throwsArgumentError,
      );
      expect(store.rawValue(ProfileKeys.processedRewardEvents), isNull);
    });

    test('M42-09: отрицательный XP отклоняется, баланс не меняется', () async {
      await store.setRawValue(ProfileKeys.xp, 100);
      await store.setRawValue(ProfileKeys.coins, 50);

      await expectLater(
        () => service.grant(
          eventId: 'evt',
          reward: const Reward(xp: -1, coins: 0),
        ),
        throwsArgumentError,
      );

      expect(store.xp, 100);
      expect(store.coins, 50);
      expect(store.rawValue(ProfileKeys.processedRewardEvents), isNull);
    });

    test('M42-10: отрицательные монеты отклоняются, баланс не меняется',
        () async {
      await store.setRawValue(ProfileKeys.xp, 100);
      await store.setRawValue(ProfileKeys.coins, 50);

      await expectLater(
        () => service.grant(
          eventId: 'evt',
          reward: const Reward(xp: 0, coins: -1),
        ),
        throwsArgumentError,
      );

      expect(store.xp, 100);
      expect(store.coins, 50);
    });

    test('M42-11: превышение максимума — контролируемый отказ без записи',
        () async {
      await store.setRawValue(ProfileKeys.xp, 0x7FFFFFF0);

      await expectLater(
        service.grant(eventId: 'evt', reward: const Reward(xp: 32, coins: 1)),
        throwsArgumentError,
      );

      expect(store.xp, 0x7FFFFFF0);
      expect(store.rawValue(ProfileKeys.processedRewardEvents), isNull);
    });

    test('M42-12: валидация выполняется до проверки реестра', () async {
      await store.setRawValue(
        ProfileKeys.processedRewardEvents,
        <String>['evt'],
      );

      await expectLater(
        () => service.grant(
          eventId: 'evt',
          reward: const Reward(xp: -1, coins: 0),
        ),
        throwsArgumentError,
      );
    });
  });

  group('ошибки и повторы (INC-042)', () {
    test('M42-13: сбой чтения — типизированная ошибка storageRead, без записей',
        () async {
      store.failOnGet = (String key) =>
          throw _TestStorageException('read fail: $key');

      try {
        await _expectFailure(
          () => service.grant(
            eventId: 'evt',
            reward: const Reward(xp: 1, coins: 1),
          ),
          GameFailureType.storageRead,
          causeContains: 'read fail',
        );
      } finally {
        // Геттеры ниже читают хранилище через тот же колбэк: имитация сбоя
        // должна быть снята до последующих проверок сохранённого состояния.
        store.failOnGet = null;
      }

      expect(store.xp, 0);
      expect(store.coins, 0);
      expect(store.rawValue(ProfileKeys.processedRewardEvents), isNull);
    });

    test('M42-14: сбой записи — типизированная ошибка storageWrite, '
        'успех не возвращается, данных нет', () async {
      store.failOnPut = (String key) =>
          throw _TestStorageException('write fail: $key');

      await _expectFailure(
        () => service.grant(eventId: 'evt', reward: const Reward(xp: 25, coins: 10)),
        GameFailureType.storageWrite,
      );

      expect(store.xp, 0);
      expect(store.coins, 0);
      expect(store.rawValue(ProfileKeys.processedRewardEvents), isNull);
    });

    test('M42-15: сбой до записи — повтор применяет награду ровно один раз',
        () async {
      store.failOnPut = (String key) =>
          throw const _TestStorageException('write fail');

      await _expectFailure(
        () => service.grant(eventId: 'evt', reward: const Reward(xp: 25, coins: 10)),
        GameFailureType.storageWrite,
      );

      store.failOnPut = null;
      final RewardResult result = await service.grant(
        eventId: 'evt',
        reward: const Reward(xp: 25, coins: 10),
      );

      expect(result.status, RewardGrantStatus.applied);
      expect(store.xp, 25);
      expect(store.coins, 10);
    });

    test('M42-16: ошибка при повторном вызове не даёт двойного начисления',
        () async {
      await service.grant(
        eventId: 'evt',
        reward: const Reward(xp: 25, coins: 10),
      );

      store.failOnPut = (String key) =>
          throw const _TestStorageException('write fail');
      await _expectFailure(
        () => service.grant(eventId: 'evt2', reward: const Reward(xp: 1, coins: 1)),
        GameFailureType.storageWrite,
      );
      store.failOnPut = null;

      final RewardResult again = await service.grant(
        eventId: 'evt',
        reward: const Reward(xp: 25, coins: 10),
      );

      expect(again.status, RewardGrantStatus.alreadyProcessed);
      expect(store.xp, 25);
      expect(store.coins, 10);
    });

    test('M42-17: ошибка не поглощается; очередь продолжает работу', () async {
      store.failOnPut = (String key) =>
          throw const _TestStorageException('write fail');

      await _expectFailure(
        () => service.grant(eventId: 'evt1', reward: const Reward(xp: 1, coins: 1)),
        GameFailureType.storageWrite,
      );

      store.failOnPut = null;
      final RewardResult result = await service.grant(
        eventId: 'evt2',
        reward: const Reward(xp: 5, coins: 2),
      );

      expect(result.status, RewardGrantStatus.applied);
      expect(store.xp, 5);
    });

    test('M42-18: параллельные одинаковые события — начисление ровно одно',
        () async {
      final List<RewardResult> results = await Future.wait(
        List<Future<RewardResult>>.generate(
          10,
          (int index) => service.grant(
            eventId: 'evt',
            reward: const Reward(xp: 25, coins: 10),
          ),
        ),
      );

      expect(results.where((r) => r.status == RewardGrantStatus.applied).length, 1);
      expect(store.xp, 25);
      expect(store.coins, 10);
      expect(
        (store.rawValue(ProfileKeys.processedRewardEvents) as List).length,
        1,
      );
    });

    test('M42-19: параллельные разные события применяются каждое один раз',
        () async {
      final List<RewardResult> results = await Future.wait(
        List<Future<RewardResult>>.generate(
          10,
          (int index) => service.grant(
            eventId: 'evt:$index',
            reward: const Reward(xp: 5, coins: 2),
          ),
        ),
      );

      expect(
        results.every((r) => r.status == RewardGrantStatus.applied),
        isTrue,
      );
      expect(store.xp, 50);
      expect(store.coins, 20);
      expect(
        (store.rawValue(ProfileKeys.processedRewardEvents) as List).length,
        10,
      );
    });

    test('M42-20: два экземпляра сервиса поверх одного хранилища — '
        'внутри изолята повтор безопасен', () async {
      final RewardService serviceB = RewardService(store);

      final List<RewardResult> results = await Future.wait(<Future<RewardResult>>[
        service.grant(eventId: 'evt', reward: const Reward(xp: 25, coins: 10)),
        serviceB.grant(eventId: 'evt', reward: const Reward(xp: 25, coins: 10)),
      ]);

      expect(
        results.where((r) => r.status == RewardGrantStatus.applied).length,
        1,
      );
      expect(store.xp, 25);
      // Документированное ограничение (R42-10): гарантия сериализации —
      // на уровне одного экземпляра; в подстановке putAll применяется
      // синхронно, для реального Hive межэкземплярное наложение зависит
      // от синхронности внутренней карты бокса и не заявляется.
    });
  });

  group('реестр и сохранность (INC-042)', () {
    test('M42-22: повреждённый реестр — ошибка corruptedProgress без сброса',
        () async {
      await store.setRawValue(ProfileKeys.processedRewardEvents, 42);

      await _expectFailure(
        () => service.grant(eventId: 'evt', reward: const Reward(xp: 1, coins: 1)),
        GameFailureType.corruptedProgress,
      );

      // Данные не сброшены и не перезаписаны.
      expect(store.rawValue(ProfileKeys.processedRewardEvents), 42);
      expect(store.xp, 0);
      expect(store.coins, 0);
    });

    test('M42-22b: элемент реестра не-String — та же ошибка без сброса',
        () async {
      await store.setRawValue(
        ProfileKeys.processedRewardEvents,
        <Object?>['ok', 5],
      );

      await _expectFailure(
        () => service.grant(eventId: 'evt', reward: const Reward(xp: 1, coins: 1)),
        GameFailureType.corruptedProgress,
      );

      expect(
        store.rawValue(ProfileKeys.processedRewardEvents),
        <Object?>['ok', 5],
      );
    });

    test('M42-23: 2000 событий не вытесняются — старое событие остаётся '
        'неповторяемым', () async {
      final List<String> seeded = List<String>.generate(
        2000,
        (int index) => 'evt:$index',
      );
      await store.setRawValue(ProfileKeys.processedRewardEvents, seeded);

      await service.grant(eventId: 'evt:new', reward: const Reward(xp: 1, coins: 1));

      final List<Object?> raw =
          (store.rawValue(ProfileKeys.processedRewardEvents) as List);
      expect(raw.length, 2001);
      expect(raw, contains('evt:0'));
      expect(raw, contains('evt:new'));

      // Требование решения владельца (DEC-013): первое событие остаётся
      // неповторяемым — повтор даёт alreadyProcessed.
      final RewardResult repeatFirst = await service.grant(
        eventId: 'evt:0',
        reward: const Reward(xp: 5, coins: 1),
      );
      expect(repeatFirst.status, RewardGrantStatus.alreadyProcessed);
    });

    test('M42-24: большой реестр читается и пишется без потери событий',
        () async {
      final List<String> seeded = List<String>.generate(
        5000,
        (int index) => 'evt:$index',
      );
      await store.setRawValue(ProfileKeys.processedRewardEvents, seeded);

      await service.grant(eventId: 'evt:new', reward: const Reward(xp: 1, coins: 1));

      final Object? raw = store.rawValue(ProfileKeys.processedRewardEvents);
      expect((raw as List).length, 5001);
      expect(raw, contains('evt:4999'));
    });

    test('M42-25: существующие XP и монеты сохраняются с ожидаемым изменением',
        () async {
      await store.setRawValue(ProfileKeys.xp, 100);
      await store.setRawValue(ProfileKeys.coins, 50);

      final RewardResult result = await service.grant(
        eventId: 'evt',
        reward: const Reward(xp: 25, coins: 10),
      );

      expect(result.totalXp, 125);
      expect(result.totalCoins, 60);
      expect(store.xp, 125);
      expect(store.coins, 60);
    });

    test('M42-26: выдача награды не трогает стрик', () async {
      await store.setRawValue(ProfileKeys.streakLastDay, 20455);
      await store.setRawValue(ProfileKeys.streakCurrent, 7);
      await store.setRawValue(ProfileKeys.streakBest, 12);

      await service.grant(eventId: 'evt', reward: const Reward(xp: 5, coins: 1));

      expect(store.rawValue(ProfileKeys.streakLastDay), 20455);
      expect(store.rawValue(ProfileKeys.streakCurrent), 7);
      expect(store.rawValue(ProfileKeys.streakBest), 12);
    });

    test('M42-28: неизвестные ключи сохраняются без изменений', () async {
      await store.setRawValue('custom:notes', <String, Object?>{'v': 1});
      await store.setRawValue('inventory', <String>['shield']);

      await service.grant(eventId: 'evt', reward: const Reward(xp: 5, coins: 1));

      expect(
        store.rawValue('custom:notes'),
        <String, Object?>{'v': 1},
      );
      expect(store.rawValue('inventory'), <String>['shield']);
    });
  });

  group('grantRepeatable: повторяемые награды (D-01)', () {
    test('начисляет каждый раз и не ведёт реестр', () async {
      final RewardResult first = await service.grantRepeatable(
        xp: 10,
        coins: 5,
      );
      final RewardResult second = await service.grantRepeatable(
        xp: 10,
        coins: 5,
      );

      expect(first.wasApplied, isTrue);
      expect(second.wasApplied, isTrue);
      expect(store.xp, 20);
      expect(store.coins, 10);
      // Повторяемое начисление не пишет реестр событий наград.
      expect(store.rawValue(ProfileKeys.processedRewardEvents), isNull);
    });

    test('отрицательные значения — ArgumentError до любых записей', () async {
      await expectLater(
        () => service.grantRepeatable(xp: -1, coins: 5),
        throwsA(isA<ArgumentError>()),
      );
      await expectLater(
        () => service.grantRepeatable(xp: 5, coins: -1),
        throwsA(isA<ArgumentError>()),
      );
      expect(store.xp, 0);
      expect(store.coins, 0);
      expect(store.rawValue(ProfileKeys.processedRewardEvents), isNull);
    });

    test('сбой записи — storageWrite, успех не возвращается', () async {
      store.failOnPut = (String key) =>
          throw _TestStorageException('write fail: $key');

      await _expectFailure(
        () => service.grantRepeatable(xp: 10, coins: 5),
        GameFailureType.storageWrite,
        causeContains: 'write fail',
      );
      expect(store.xp, 0);
      expect(store.coins, 0);
    });

    test('сбой чтения баланса — storageWrite (фаз чтения нет), без записей',
        () async {
      // В отличие от grant (реестр читается отдельной фазой),
      // applyRepeatableReward читает баланс в критической секции
      // хранилища — сбой классифицируется как storageWrite (R42-09).
      store.failOnGet = (String key) =>
          throw _TestStorageException('read fail: $key');

      await _expectFailure(
        () => service.grantRepeatable(xp: 10, coins: 5),
        GameFailureType.storageWrite,
        causeContains: 'read fail',
      );
      // Проверки отсутствия записей — после снятия перехватчика: геттеры
      // баланса тоже читают хранилище.
      store.failOnGet = null;
      expect(store.xp, 0);
      expect(store.coins, 0);
    });

    test('параллельные вызовы сериализуются: баланс равен сумме', () async {
      final List<Future<RewardResult>> calls = <Future<RewardResult>>[
        for (int i = 0; i < 10; i++)
          service.grantRepeatable(xp: 2, coins: 1),
      ];
      await Future.wait(calls);

      expect(store.xp, 20);
      expect(store.coins, 10);
    });
  });
}
