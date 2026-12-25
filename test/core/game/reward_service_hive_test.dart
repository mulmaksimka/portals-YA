// Hive-интеграционные тесты идемпотентного начисления наград
// (INC-042, раздел 13: M42-29 и сохранность реестра между запусками).
//
// Реальный box на диске, как в profile_migrations_hive_test: то, что
// подстановка не проверяет — фактическое чтение List<String> из Hive
// и идемпотентность после close/reopen.

import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:portals/core/game/game_failure.dart';
import 'package:portals/core/game/reward_service.dart';
import 'package:portals/core/storage/hive_profile_store.dart';
import 'package:portals/core/storage/profile_keys.dart';

void main() {
  late Directory tempDir;

  setUp(() {
    tempDir = Directory.systemTemp.createTempSync('portals_reward_hive');
    Hive.init(tempDir.path);
  });

  tearDown(() async {
    await Hive.close();
    if (tempDir.existsSync()) {
      tempDir.deleteSync(recursive: true);
    }
  });

  test('M42-H-01: награда применяется один раз и переживает close/reopen',
      () async {
    final Box box = await Hive.openBox(ProfileKeys.profileBoxName);
    final RewardService service =
        RewardService(HiveProfileStore(box));

    final RewardResult first = await service.grant(
      eventId: 'lesson:lesson_01:attempt_1',
      reward: const Reward(xp: 25, coins: 10),
    );
    expect(first.status, RewardGrantStatus.applied);
    expect(first.totalXp, 25);
    expect(first.totalCoins, 10);

    await Hive.close();

    final Box reopened = await Hive.openBox(ProfileKeys.profileBoxName);
    final RewardService second =
        RewardService(HiveProfileStore(reopened));
    final RewardResult repeat = await second.grant(
      eventId: 'lesson:lesson_01:attempt_1',
      reward: const Reward(xp: 25, coins: 10),
    );

    expect(repeat.status, RewardGrantStatus.alreadyProcessed);
    expect(repeat.totalXp, 25);
    expect(repeat.totalCoins, 10);
  });

  test('M42-H-02: реестр сохраняется как список строк между запусками',
      () async {
    final Box box = await Hive.openBox(ProfileKeys.profileBoxName);
    final RewardService service =
        RewardService(HiveProfileStore(box));

    await service.grant(eventId: 'evt:a', reward: const Reward(xp: 1, coins: 1));
    await service.grant(eventId: 'evt:b', reward: const Reward(xp: 1, coins: 1));

    await Hive.close();

    final Box reopened = await Hive.openBox(ProfileKeys.profileBoxName);
    final Object? raw = reopened.get(ProfileKeys.processedRewardEvents);
    expect(raw, isA<List>());
    final List<Object?> ids = (raw as List);
    expect(ids, containsAll(<String>['evt:a', 'evt:b']));
  });

  test('M42-H-03: повреждённый в Hive реестр — corruptedProgress без сброса',
      () async {
    final Box box = await Hive.openBox(ProfileKeys.profileBoxName);
    await box.put(ProfileKeys.xp, 100);
    await box.put(ProfileKeys.coins, 50);
    await box.put(ProfileKeys.processedRewardEvents, 42);

    final RewardService service = RewardService(HiveProfileStore(box));

    try {
      await service.grant(eventId: 'evt', reward: const Reward(xp: 1, coins: 1));
      fail('ожидалась GameFailure, а награда применилась');
    } on GameFailure catch (error) {
      expect(error.type, GameFailureType.corruptedProgress);
    }

    // Данные не сброшены: бокс остаётся как есть до устранения повреждения.
    expect(box.get(ProfileKeys.xp), 100);
    expect(box.get(ProfileKeys.coins), 50);
    expect(box.get(ProfileKeys.processedRewardEvents), 42);
  });

  test('M42-H-04: неизвестные ключи переживают выдачу награды и reopen',
      () async {
    final Box box = await Hive.openBox(ProfileKeys.profileBoxName);
    await box.put('custom:notes', 'заметка');
    await box.put(ProfileKeys.streakCurrent, 5);

    final RewardService service =
        RewardService(HiveProfileStore(box));
    await service.grant(eventId: 'evt', reward: const Reward(xp: 5, coins: 1));

    await Hive.close();

    final Box reopened = await Hive.openBox(ProfileKeys.profileBoxName);
    expect(reopened.get('custom:notes'), 'заметка');
    expect(reopened.get(ProfileKeys.streakCurrent), 5);
    expect(reopened.get(ProfileKeys.xp), 5);
  });

  test('INC-044: два сервиса над одним Box не удваивают награду', () async {
    final Box box = await Hive.openBox(ProfileKeys.profileBoxName);
    final RewardService first = RewardService(HiveProfileStore(box));
    final RewardService second = RewardService(HiveProfileStore(box));

    final List<RewardResult> results = await Future.wait(<Future<RewardResult>>[
      first.grant(eventId: 'r:multihive:one', reward: const Reward(xp: 25, coins: 10)),
      second.grant(eventId: 'r:multihive:one', reward: const Reward(xp: 25, coins: 10)),
    ]);

    expect(results.where((r) => r.status == RewardGrantStatus.applied).length, 1);
    expect(box.get(ProfileKeys.xp), 25);
    expect(box.get(ProfileKeys.coins), 10);
    final Object? registry = box.get(ProfileKeys.processedRewardEvents);
    expect(registry, isA<List>());
    expect((registry as List).length, 1);
  });
}
