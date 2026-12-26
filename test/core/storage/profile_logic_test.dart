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
    test('M42-33: awardDialog больше не начисляет награду (D-01)', () async {
      // Ненулевые наградные параметры — ArgumentError (синхронно, до
      // записей). Награда первого диалога — через RewardService с
      // eventId dialog:first:<level>.
      await expectLater(
        () => store.awardDialog(3, coins: 5, xp: 10),
        throwsA(isA<ArgumentError>()),
      );
      expect(store.coins, 0);
      expect(store.xp, 0);

      await store.markDialogDone(3);
      await store.markDialogDone(3);
      expect(store.isDialogDone(3), isTrue);
      // Дедупликация диалогов живёт в отдельных ключах, не в реестре
      // событий: отметка диалога по-прежнему не пишет реестр.
      expect(store.rawValue(ProfileKeys.processedRewardEvents), isNull);
    });

    test('M42-34: saveBossVictory записывает только отметку дня (D-01)', () async {
      // Ненулевые наградные параметры — ArgumentError; награда за
      // первую победу недели — через RewardService
      // (boss:victory:<reviewDay>).
      await expectLater(
        () => store.saveBossVictory(coins: 50, xp: 120, epochDay: 20455),
        throwsA(isA<ArgumentError>()),
      );
      expect(store.coins, 0);
      expect(store.xp, 0);
      expect(store.bossDoneDay, 0);

      await store.saveBossVictory(coins: 0, xp: 0, epochDay: 20455);
      expect(store.bossDoneDay, 20455);
      // Босс-путь не пишет в реестр событий наград: дедупликация
      // события — в реестре RewardService.
      expect(store.rawValue(ProfileKeys.processedRewardEvents), isNull);
    });

    test('saveLevelResult: прогресс записывается, баланс не трогается (D-01)', () async {
      await store.saveLevelResult(
        level: 1,
        session: 2,
        score: 9,
        earnedCoins: 0,
        earnedXp: 0,
        isCheck: false,
        stars: 0,
        legendaryWord: null,
      );

      expect(store.xp, 0);
      expect(store.coins, 0);
      expect(store.bestScoreFor(1, 2), 9);
      expect(store.sessionsDoneFor(1), 2);
    });

    test('saveTrainingResult: рекорд пишется, баланс не трогается (D-01)', () async {
      await store.saveTrainingResult(
        mode: 'sniper',
        level: 1,
        score: 80,
        earnedCoins: 0,
        earnedXp: 0,
      );

      expect(store.xp, 0);
      expect(store.coins, 0);
      expect(store.trainingBestFor('sniper', 1), 80);
    });
  });

  group('D-01: единый контур наград', () {
    test('applyRepeatableReward начисляет каждый раз, без реестра', () async {
      await store.applyRepeatableReward(xp: 10, coins: 5);
      await store.applyRepeatableReward(xp: 10, coins: 5);

      expect(store.xp, 20);
      expect(store.coins, 10);
      // Повторяемое начисление не пишет реестр событий наград.
      expect(store.rawValue(ProfileKeys.processedRewardEvents), isNull);
    });

    test('applyRepeatableReward: отрицательные значения — ArgumentError', () async {
      await expectLater(
        () => store.applyRepeatableReward(xp: -1, coins: 5),
        throwsA(isA<ArgumentError>()),
      );
      await expectLater(
        () => store.applyRepeatableReward(xp: 5, coins: -1),
        throwsA(isA<ArgumentError>()),
      );
      expect(store.xp, 0);
      expect(store.coins, 0);
    });

    test('saveLevelResult/saveTrainingResult/saveBossVictory/awardDialog: '
        'ненулевые параметры начисления запрещены', () async {
      await expectLater(
        () => store.saveLevelResult(
          level: 1,
          session: 1,
          score: 1,
          earnedCoins: 1,
          earnedXp: 0,
          isCheck: false,
          stars: 0,
          legendaryWord: null,
        ),
        throwsA(isA<ArgumentError>()),
      );
      await expectLater(
        () => store.saveTrainingResult(
          mode: 'sniper',
          level: 1,
          score: 1,
          earnedCoins: 0,
          earnedXp: 1,
        ),
        throwsA(isA<ArgumentError>()),
      );
      await expectLater(
        () => store.saveBossVictory(coins: 1, xp: 0),
        throwsA(isA<ArgumentError>()),
      );
      await expectLater(
        () => store.awardDialog(1, coins: 0, xp: 1),
        throwsA(isA<ArgumentError>()),
      );
      // Ни одной записи не произошло.
      expect(store.xp, 0);
      expect(store.coins, 0);
      expect(store.sessionsDoneFor(1), 0);
      expect(store.trainingBestFor('sniper', 1), 0);
      expect(store.bossDoneDay, 0);
      expect(store.isDialogDone(1), isFalse);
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

  group('A3-06 этап 3: словарные сигнатуры на wordId', () {
    test('запись и чтение работают с wordId как есть, без конвертации en', () async {
      final DateTime day = DateTime.utc(2026, 12, 27);
      await store.toggleFavorite('1:cat');
      await store.addRepeatWord('2:dog');
      // Вчерашний ответ: интервал 1 день — срок наступил сегодня.
      await store.scoutAnswer(
        '1:dog',
        correct: true,
        now: day.subtract(const Duration(days: 1)),
      );

      expect(store.favorites, <String>['1:cat']);
      expect(store.repeats, <String>['2:dog']);
      expect(store.scoutStats.keys, <String>['1:dog']);

      // Пул разведки и ответ — те же wordId: оба — долги. Сначала
      // слова со наступившим сроком, потом слова без статистики.
      expect(
        store.scoutDueWords(
          pool: const <String>['1:cat', '1:dog'],
          now: day,
        ),
        <String>['1:dog', '1:cat'],
      );

      // Свежий ответ не входит в due.
      await store.scoutAnswer('1:dog', correct: true, now: day);
      expect(
        store.scoutDueWords(pool: const <String>['1:cat', '1:dog'], now: day),
        <String>['1:cat'],
      );

      // Повторное добавление не дублирует запись.
      await store.addRepeatWord('2:dog');
      expect(store.repeats, <String>['2:dog']);

      // Снятие пометки удаляет wordId точно.
      await store.removeRepeatWord('2:dog');
      expect(store.repeats, isEmpty);
      await store.toggleFavorite('1:cat');
      expect(store.favorites, isEmpty);
    });

    test('снятый мост: константа kLegacyWordLevel удалена, en не конвертируется',
        () async {
      // Записи принимаются как есть: en-написание остаётся en, это уже
      // ответственность вызывающей стороны (экраны передают wordId).
      await store.toggleFavorite('cat');
      expect(store.favorites, <String>['cat']);
    });
  });
}
