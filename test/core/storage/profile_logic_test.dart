// Тесты логики хранилища профиля на уровне ProfileLogic (INC-042).
//
// Регрессии легаси-семантики наград (M42-33/34) и контракт
// applyRewardEvent: валидация, идемпотентность, нормализация реестра,
// сохранность остальных ключей. Уровень сервиса с фазовой
// классификацией ошибок — reward_service_test.dart; Hive —
// reward_service_hive_test.dart.

import 'package:flutter_test/flutter_test.dart';
import 'package:portals/core/game/reward_balance_policy.dart';
import 'package:portals/core/storage/in_memory_profile_store.dart';
import 'package:portals/core/storage/profile_keys.dart';
import 'package:portals/core/storage/profile_store.dart';

void main() {
  late InMemoryProfileStore store;

  setUp(() {
    store = InMemoryProfileStore();
  });

  group('applyRewardEvent: контракт хранилища', () {
    test('применяет награду и пишет реестр одним составным обновлением',
        () async {
      final RewardApplicationResult result = await store.applyRewardEvent(
        eventId: 'evt',
        xp: 25,
        coins: 10,
      );

      expect(result.applied, isTrue);
      expect(result.totalXp, 25);
      expect(result.totalCoins, 10);
      expect(store.xp, 25);
      expect(store.coins, 10);
      expect(
        store.rawValue(ProfileKeys.processedRewardEvents),
        contains('evt'),
      );
    });

    test('повтор события не меняет баланс и возвращает applied=false',
        () async {
      await store.applyRewardEvent(eventId: 'evt', xp: 25, coins: 10);

      final RewardApplicationResult result = await store.applyRewardEvent(
        eventId: 'evt',
        xp: 25,
        coins: 10,
      );

      expect(result.applied, isFalse);
      expect(result.totalXp, 25);
      expect(result.totalCoins, 10);
      expect(store.xp, 25);
      expect(store.coins, 10);
    });

    test('null-реестр считается начальным состоянием (R42-06)', () async {
      expect(store.rawValue(ProfileKeys.processedRewardEvents), isNull);

      await store.applyRewardEvent(eventId: 'evt', xp: 1, coins: 1);

      expect(
        store.rawValue(ProfileKeys.processedRewardEvents),
        contains('evt'),
      );
    });

    test('повреждённый реестр: не-Iterable — RewardRegistryCorruptedException',
        () async {
      await store.setRawValue(ProfileKeys.processedRewardEvents, 'garbage');

      expect(
        () => store.applyRewardEvent(eventId: 'evt', xp: 1, coins: 1),
        throwsA(isA<RewardRegistryCorruptedException>()),
      );
      // Без записи: повреждённое значение остаётся как есть.
      expect(store.rawValue(ProfileKeys.processedRewardEvents), 'garbage');
      expect(store.xp, 0);
      expect(store.coins, 0);
    });

    test('повреждённый реестр: элемент не-String — та же ошибка', () async {
      await store.setRawValue(
        ProfileKeys.processedRewardEvents,
        <Object?>['ok', 5],
      );

      expect(
        () => store.applyRewardEvent(eventId: 'evt', xp: 1, coins: 1),
        throwsA(isA<RewardRegistryCorruptedException>()),
      );
    });

    test('отрицательные суммы отклоняются до записей', () async {
      await expectLater(
        () => store.applyRewardEvent(eventId: 'evt', xp: -1, coins: 0),
        throwsArgumentError,
      );
      await expectLater(
        () => store.applyRewardEvent(eventId: 'evt', xp: 0, coins: -1),
        throwsArgumentError,
      );

      expect(store.rawValue(ProfileKeys.processedRewardEvents), isNull);
      expect(store.xp, 0);
      expect(store.coins, 0);
    });

    test('переполнение баланса — контролируемый отказ без записи', () async {
      await store.setRawValue(ProfileKeys.xp, 0x7FFFFFF0);

      expect(
        () => store.applyRewardEvent(eventId: 'evt', xp: 32, coins: 0),
        throwsArgumentError,
      );
      expect(store.xp, 0x7FFFFFF0);
      expect(store.rawValue(ProfileKeys.processedRewardEvents), isNull);
    });

    test('реестр без удаления (R42-07): старые ID не вытесняются', () async {
      final List<String> seeded = List<String>.generate(
        2000,
        (int index) => 'evt:$index',
      );
      await store.setRawValue(ProfileKeys.processedRewardEvents, seeded);

      await store.applyRewardEvent(eventId: 'evt:new', xp: 1, coins: 1);

      final Object? raw = store.rawValue(ProfileKeys.processedRewardEvents);
      expect((raw as List).length, 2001);
      expect(raw, contains('evt:0'));
      expect(raw, contains('evt:new'));
    });

    test('запись не трогает стрик, уроки, цель и снимок (R42-11)', () async {
      await store.setRawValue(ProfileKeys.streakLastDay, 20455);
      await store.setRawValue(ProfileKeys.streakCurrent, 3);
      await store.setRawValue(ProfileKeys.completedLessonIds, <String>['l1']);
      await store.setRawValue(
        ProfileKeys.dailyGoalState,
        <String, Object?>{'day': 20455, 'target': 2},
      );
      await store.setRawValue(
        ProfileKeys.gameProgressSnapshot,
        <String, Object?>{'schemaVersion': 1, 'xp': 1},
      );

      await store.applyRewardEvent(eventId: 'evt', xp: 5, coins: 1);

      expect(store.rawValue(ProfileKeys.streakLastDay), 20455);
      expect(store.rawValue(ProfileKeys.streakCurrent), 3);
      expect(store.rawValue(ProfileKeys.completedLessonIds), <String>['l1']);
      expect(
        store.rawValue(ProfileKeys.dailyGoalState),
        <String, Object?>{'day': 20455, 'target': 2},
      );
      expect(
        store.rawValue(ProfileKeys.gameProgressSnapshot),
        <String, Object?>{'schemaVersion': 1, 'xp': 1},
      );
    });
  });

  group('регрессии легаси-наград (INC-042)', () {
    test('M42-33: awardDialog начисляет один раз на уровень', () async {
      await store.awardDialog(3, coins: 5, xp: 10);
      await store.awardDialog(3, coins: 5, xp: 10);

      expect(store.coins, 5);
      expect(store.xp, 10);
      expect(store.isDialogDone(3), isTrue);
      // Дедупликация диалогов живёт в отдельных ключах, не в реестре
      // событий: запись наград диалогов по-прежнему не пишет реестр.
      expect(store.rawValue(ProfileKeys.processedRewardEvents), isNull);
    });

    test('M42-34: saveBossVictory сохраняет текущую семантику', () async {
      await store.saveBossVictory(coins: 50, xp: 120, epochDay: 20455);

      expect(store.coins, 50);
      expect(store.xp, 120);
      expect(store.bossDoneDay, 20455);
      // Босс-путь не пишет в реестр событий наград: защита от повтора
      // — по bossDoneDay (решение о смене владельца — INC-045).
      expect(store.rawValue(ProfileKeys.processedRewardEvents), isNull);
    });

    test('saveLevelResult: баланс и рекорд растут как раньше', () async {
      await store.saveLevelResult(
        level: 1,
        session: 2,
        score: 9,
        earnedCoins: 20,
        earnedXp: 40,
        isCheck: false,
        stars: 0,
        legendaryWord: null,
      );

      expect(store.xp, 40);
      expect(store.coins, 20);
      expect(store.bestScoreFor(1, 2), 9);
      expect(store.sessionsDoneFor(1), 2);
    });

    test('saveTrainingResult: тренировочный путь отделён от уроков', () async {
      await store.saveTrainingResult(
        mode: 'sniper',
        level: 1,
        score: 80,
        earnedCoins: 5,
        earnedXp: 10,
      );

      expect(store.xp, 10);
      expect(store.coins, 5);
      expect(store.trainingBestFor('sniper', 1), 80);
    });
  });

  group('INC-043/044: политика идентификаторов, балансов и очереди', () {
    test('Пустой идентификатор отклоняется до чтения и записи (R42-02/03)', () async {
      await expectLater(
        () => store.applyRewardEvent(eventId: '   ', xp: 10, coins: 5),
        throwsA(isA<ArgumentError>()),
      );
      expect(store.rawValue(ProfileKeys.processedRewardEvents), isNull);
      expect(store.xp, 0);
      expect(store.coins, 0);
    });

    test('Повтор с внешними пробелами дедуплицируется против сохранённого ID', () async {
      await store.applyRewardEvent(eventId: 'lesson:a1:first', xp: 10, coins: 5);
      final RewardApplicationResult result = await store.applyRewardEvent(
        eventId: '  lesson:a1:first  ',
        xp: 10,
        coins: 5,
      );

      expect(result.applied, isFalse);
      expect(result.totalXp, 10);
      expect(result.totalCoins, 5);
    });

    test('Повреждённый XP даёт контролируемую ошибку без перезаписи', () async {
      await store.setRawValue(ProfileKeys.xp, 'bad');

      await expectLater(
        store.applyRewardEvent(eventId: 'r:corrupt:xp', xp: 1, coins: 1),
        throwsA(isA<RewardBalanceCorruptedException>()),
      );
      expect(store.rawValue(ProfileKeys.xp), 'bad');
      expect(store.rawValue(ProfileKeys.processedRewardEvents), isNull);
    });

    test('Повреждённые монеты дают контролируемую ошибку', () async {
      await store.setRawValue(ProfileKeys.coins, 3.5);

      await expectLater(
        store.applyRewardEvent(eventId: 'r:corrupt:coins', xp: 1, coins: 1),
        throwsA(isA<RewardBalanceCorruptedException>()),
      );
      expect(store.rawValue(ProfileKeys.coins), 3.5);
    });

    test('Отрицательный сохранённый баланс считается повреждением', () async {
      await store.setRawValue(ProfileKeys.coins, -5);

      await expectLater(
        store.applyRewardEvent(eventId: 'r:corrupt:negative', xp: 1, coins: 1),
        throwsA(isA<RewardBalanceCorruptedException>()),
      );
      expect(store.rawValue(ProfileKeys.coins), -5);
    });

    test('Null-реестр при существующем ключе — повреждение, данные не сбрасываются', () async {
      await store.setRawValue(ProfileKeys.processedRewardEvents, null);

      await expectLater(
        store.applyRewardEvent(eventId: 'r:corrupt:null-registry', xp: 1, coins: 1),
        throwsA(isA<RewardRegistryCorruptedException>()),
      );
      // Значение не заменено пустым реестром: отсутствие ключа и null
      // различаются (INC-043).
      expect(store.kv.containsKey(ProfileKeys.processedRewardEvents), isTrue);
      expect(store.rawValue(ProfileKeys.processedRewardEvents), isNull);
    });

    test('Неизвестные ключи не затрагиваются начислением (R42-11)', () async {
      const String alienKey = 'r42_spare.alien_key';
      await store.setRawValue(alienKey, 'keep');

      await store.applyRewardEvent(eventId: 'r:alien', xp: 3, coins: 2);

      expect(store.rawValue(alienKey), 'keep');
    });

    test('Реестр нормализуется при чтении: пустые и пробельные элементы отбрасываются', () async {
      await store.setRawValue(
        ProfileKeys.processedRewardEvents,
        <String>['a', 'a', '  a  ', ''],
      );

      final RewardApplicationResult result = await store.applyRewardEvent(
        eventId: ' b ',
        xp: 1,
        coins: 1,
      );

      expect(result.applied, isTrue);
      final Object? registry = store.rawValue(ProfileKeys.processedRewardEvents);
      expect(registry, isA<Iterable>());
      final List<String> ids = (registry as List).cast<String>();
      expect(ids, hasLength(2));
      expect(ids.contains('a'), isTrue);
      expect(ids.contains('b'), isTrue);
    });

    test('Десять конкурентных начислений одного события дают одну награду', () async {
      final List<RewardApplicationResult> results = await Future.wait(
        List<Future<RewardApplicationResult>>.generate(
          10,
          (_) => store.applyRewardEvent(
            eventId: 'r:race:same',
            xp: 5,
            coins: 2,
          ),
        ),
      );

      expect(results.where((r) => r.applied).length, 1);
      expect(store.xp, 5);
      expect(store.coins, 2);
      final Object? registry = store.rawValue(ProfileKeys.processedRewardEvents);
      expect((registry as List).length, 1);
    });

    test('Десять конкурентных начислений разных событий применяются все', () async {
      final List<RewardApplicationResult> results = await Future.wait(
        List<Future<RewardApplicationResult>>.generate(
          10,
          (int i) => store.applyRewardEvent(
            eventId: 'r:race:multi:$i',
            xp: 1,
            coins: 0,
          ),
        ),
      );

      expect(results.every((r) => r.applied), isTrue);
      expect(store.xp, 10);
      final Object? registry = store.rawValue(ProfileKeys.processedRewardEvents);
      expect((registry as List).length, 10);
    });
  });
}
