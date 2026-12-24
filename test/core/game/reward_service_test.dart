import 'package:flutter_test/flutter_test.dart';
import 'package:portals/core/game/reward_service.dart';
import 'package:portals/core/storage/in_memory_profile_store.dart';

void main() {
  late InMemoryProfileStore store;
  late RewardService service;

  setUp(() {
    store = InMemoryProfileStore();
    service = RewardService(store);
  });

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
      service.grant(eventId: 'x', reward: const Reward(xp: -1, coins: 0)),
      throwsArgumentError,
    );
    await expectLater(
      service.grant(eventId: 'x', reward: const Reward(xp: 0, coins: -1)),
      throwsArgumentError,
    );
  });

  test('пустой eventId бросает ArgumentError', () async {
    await expectLater(
      service.grant(eventId: '   ', reward: const Reward(xp: 1, coins: 1)),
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
}
