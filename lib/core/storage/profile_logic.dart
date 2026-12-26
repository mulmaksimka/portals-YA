import 'dart:math';

import '../../data/content/word_id.dart';
import '../game/reward_balance_policy.dart';
import '../game/reward_calculation.dart';
import '../game/reward_event_id.dart';
import '../time/calendar_policy.dart';
import '../time/streaks.dart';
import 'profile_keys.dart';
import 'profile_operation_queue.dart';
import 'profile_operation_registry.dart';
import 'profile_store.dart';

/// Простая пара «ключ–значение», за которой спрятан реальный склад
/// данных: Hive — в приложении, карта в памяти — в тестах.
abstract class ProfileKeyValueStore {
  dynamic get(String key, {dynamic defaultValue});

  /// Есть ли ключ в хранилище (INC-043): различает «ключа нет» и
  /// «ключ сохранён со значением null» — Hive возвращает null в обоих
  /// случаях. Для реестра событий наград это разные состояния.
  bool containsKey(String key);

  Future<void> put(String key, dynamic value);
  Future<void> putAll(Map<String, dynamic> entries);
}

/// Уровень, назначаемый словарным записям моста этапа 2 A3-06.
///
/// Методы записи и чтения пока принимают написания en (сигнатуры
/// этапа 3 не менялись): внутри конвертируем en в wordId уровня 1 —
/// всё текущее содержимое контента Деревни относится к уровню 1.
/// На этапе 3 A3-06 сигнатуры перейдут на wordId и константа уйдёт.
const int kLegacyWordLevel = 1;

/// Общая реализация бизнес-правил профиля. Работает поверх любой
/// пары «ключ–значение», поэтому правила наград, стриков и разведки
/// существуют в проекте в единственном экземпляре: и приложение, и
/// тесты проверяют один и тот же код (ТЗ, этап 3).
///
/// Все ключи — только через [ProfileKeys] (файл №9 патча, адаптировано
/// под фактические ключи проекта).
/// D-01: единая защита от забытых легаси-начислений. Методы прогресса
/// (saveLevelResult/saveTrainingResult/saveBossVictory/awardDialog)
/// больше не пишут баланс: ненулевые наградные параметры — ошибка,
/// чтобы потеря награды не оставалась незамеченной. Бросок синхронный,
/// до постановки в очередь и до любых записей (R42-02/03).
void _rejectNonZeroReward({required int coins, required int xp}) {
  if (coins != 0 || xp != 0) {
    throw ArgumentError(
      'Награды начисляются только через RewardService (D-01): '
      'параметры начисления должны быть нулевыми.',
    );
  }
}

class ProfileLogic implements ProfileStore {
  ProfileLogic(this._kv, {required Object storageIdentity})
    : _operationQueue = ProfileOperationRegistry.forStorage(storageIdentity);

  final ProfileKeyValueStore _kv;

  /// Общая очередь операций одного хранилища (INC-044). Идентификатор —
  /// фактический объект хранилища (Hive Box / in-memory KV), поэтому
  /// экземпляры ProfileLogic поверх одного хранилища сериализуются
  /// между собой, а не только внутри своего экземпляра.
  final ProfileOperationQueue _operationQueue;

  @override
  bool get placementDone =>
      _kv.get(ProfileKeys.placementDone, defaultValue: false) == true;

  @override
  String get level => _kv.get(ProfileKeys.level, defaultValue: 'A1') as String;

  @override
  int get coins => _kv.get(ProfileKeys.coins, defaultValue: 0) as int;

  @override
  int get xp => _kv.get(ProfileKeys.xp, defaultValue: 0) as int;

  @override
  bool get soundOn => _kv.get(ProfileKeys.soundOn, defaultValue: true) == true;

  @override
  Future<void> setSoundOn(bool value) =>
      _kv.put(ProfileKeys.soundOn, value);

  @override
  bool get voiceOn => _kv.get(ProfileKeys.voiceOn, defaultValue: true) == true;

  @override
  Future<void> setVoiceOn(bool value) =>
      _kv.put(ProfileKeys.voiceOn, value);

  @override
  bool get shadowOn =>
      _kv.get(ProfileKeys.shadowOn, defaultValue: true) == true;

  @override
  Future<void> setShadowOn(bool value) =>
      _kv.put(ProfileKeys.shadowOn, value);

  @override
  bool isDialogDone(int level) =>
      (_kv.get(ProfileKeys.dialogDone, defaultValue: <int>[]) as List)
          .cast<int>()
          .contains(level);

  @override
  Future<void> markDialogDone(int level) async {
    final List<int> done =
        (_kv.get(ProfileKeys.dialogDone, defaultValue: <int>[]) as List)
            .cast<int>();
    if (!done.contains(level)) {
      await _kv.put(ProfileKeys.dialogDone, <int>[...done, level]);
    }
  }

  @override
  Future<void> awardDialog(
    int level, {
    required int coins,
    required int xp,
  }) {
    // D-01: награда за первый диалог начисляется через RewardService
    // (eventId dialog:first:<level>); этот метод только отмечает факт.
    // Параметры сохранены для совместимости сигнатуры; ненулевые
    // значения запрещены (см. _rejectNonZeroReward).
    _rejectNonZeroReward(coins: coins, xp: xp);
    return _operationQueue.run<void>(() async {
      if (isDialogDone(level)) return;
      final List<int> done =
          (_kv.get(ProfileKeys.dialogDone, defaultValue: <int>[]) as List)
              .cast<int>();
      final Map<String, dynamic> updates = <String, dynamic>{
        ProfileKeys.dialogDone: <int>[...done, level],
      };
      _applyStreakTo(updates);
      await _kv.putAll(updates);
    });
  }

  @override
  List<String> get legendaryWords =>
      (_kv.get(ProfileKeys.legendary, defaultValue: <String>[]) as List)
          .cast<String>();

  @override
  int sessionsDoneFor(int level) =>
      _kv.get(ProfileKeys.levelDone(level), defaultValue: 0) as int;

  @override
  int starsFor(int level) =>
      _kv.get(ProfileKeys.levelStars(level), defaultValue: 0) as int;

  @override
  int bestScoreFor(int level, int session) =>
      _kv.get(ProfileKeys.bestScore(level, session), defaultValue: 0) as int;

  @override
  int trainingBestFor(String mode, int level) =>
      _kv.get(ProfileKeys.trainingBest(mode, level), defaultValue: 0) as int;

  @override
  StreakState get streak => StreakState(
        current: _kv.get(ProfileKeys.streakCurrent, defaultValue: 0) as int,
        best: _kv.get(ProfileKeys.streakBest, defaultValue: 0) as int,
        lastDay: _kv.get(ProfileKeys.streakLastDay, defaultValue: 0) as int,
      );

  /// Проставляет ключи стрика в карте обновлений: отметка дня, длина
  /// серии и рекорд записываются атомарно вместе с наградой.
  void _applyStreakTo(Map<String, dynamic> updates) {
    // Стрик — по локальному календарному дню (ТЗ 2.0, раздел 3.1.18,
    // решение владельца 24.12.2026, вариант Б): игрок не теряет серию
    // из-за того, что полночь UTC не совпадает с местной полуночью.
    final StreakState s = streakAfter(streak, CalendarPolicy.streakDay());
    updates[ProfileKeys.streakCurrent] = s.current;
    updates[ProfileKeys.streakBest] = s.best;
    updates[ProfileKeys.streakLastDay] = s.lastDay;
  }

  @override
  bool get reminderOn =>
      _kv.get(ProfileKeys.reminderOn, defaultValue: false) == true;

  @override
  Future<void> setReminderOn(bool value) =>
      _kv.put(ProfileKeys.reminderOn, value);

  @override
  int get reminderHour =>
      _kv.get(ProfileKeys.reminderHour, defaultValue: 20) as int;

  @override
  int get reminderMinute =>
      _kv.get(ProfileKeys.reminderMinute, defaultValue: 0) as int;

  @override
  Future<void> setReminderTime(int hour, int minute) =>
      _kv.putAll(<String, dynamic>{
        ProfileKeys.reminderHour: hour,
        ProfileKeys.reminderMinute: minute,
      });

  @override
  List<String> get inventory =>
      (_kv.get(ProfileKeys.inventory, defaultValue: <String>[]) as List)
          .cast<String>();

  @override
  Future<bool> addLootItem(String id) async {
    final List<String> items = inventory;
    if (items.contains(id)) return false;
    await _kv.put(ProfileKeys.inventory, <String>[...items, id]);
    return true;
  }

  @override
  Future<void> savePlacement(String level) async {
    // Признак и уровень записываются атомарно — иначе сбой между
    // двумя записями мог оставить «тест пройден» без результата.
    await _kv.putAll(<String, dynamic>{
      ProfileKeys.placementDone: true,
      ProfileKeys.level: level,
    });
  }

  @override
  Future<void> resetPlacement() async {
    await _kv.put(ProfileKeys.placementDone, false);
  }

  @override
  Future<void> markSessionDone(int level, int session) async {
    if (session > sessionsDoneFor(level)) {
      await _kv.put(ProfileKeys.levelDone(level), session);
    }
  }

  @override
  Future<void> saveLevelResult({
    required int level,
    required int session,
    required int score,
    required int earnedCoins,
    required int earnedXp,
    required bool isCheck,
    required int stars,
    required String? legendaryWord,
  }) {
    // D-01: начисление награды перенесено в RewardService
    // (grantRepeatable); параметры сохранены для совместимости
    // сигнатуры, ненулевые значения запрещены.
    _rejectNonZeroReward(coins: earnedCoins, xp: earnedXp);
    return _operationQueue.run<void>(() async {
      final Map<String, dynamic> updates = <String, dynamic>{};

      if (score > bestScoreFor(level, session)) {
        updates[ProfileKeys.bestScore(level, session)] = score;
      }

      if (isCheck) {
        updates[ProfileKeys.levelStars(level)] = max(starsFor(level), stars);
      } else if (session > sessionsDoneFor(level)) {
        updates[ProfileKeys.levelDone(level)] = session;
      }

      final List<String> legendary = legendaryWords;
      if (legendaryWord != null && !legendary.contains(legendaryWord)) {
        updates[ProfileKeys.legendary] = <String>[...legendary, legendaryWord];
      }

      _applyStreakTo(updates);
      await _kv.putAll(updates);
    });
  }

  @override
  Future<void> saveTrainingResult({
    required String mode,
    required int level,
    required int score,
    required int earnedCoins,
    required int earnedXp,
  }) {
    // D-01: начисление награды перенесено в RewardService
    // (grantRepeatable); параметры сохранены для совместимости
    // сигнатуры, ненулевые значения запрещены.
    _rejectNonZeroReward(coins: earnedCoins, xp: earnedXp);
    return _operationQueue.run<void>(() async {
      final Map<String, dynamic> updates = <String, dynamic>{};
      if (score > trainingBestFor(mode, level)) {
        updates[ProfileKeys.trainingBest(mode, level)] = score;
      }
      _applyStreakTo(updates);
      await _kv.putAll(updates);
    });
  }

  @override
  int get bossDoneDay =>
      _kv.get(ProfileKeys.bossDoneDay, defaultValue: 0) as int;

  @override
  bool isBossReady({DateTime? now}) {
    final int today = CalendarPolicy.reviewDay(now ?? DateTime.now());
    return today - bossDoneDay >= 7;
  }

  /// Мост A3-06 этап 2: хранилище уже хранит wordId, а сигнатуры
  /// (и, значит, экраны) пока работают с написаниями en. Чтение
  /// конвертирует wordId обратно в en через [enFromWordId]; записи,
  /// не распознанные как wordId (legacy, не мигрированные), читаются
  /// как есть — данные старых профилей не теряются.
  static String _wordKey(String en) => wordIdFor(kLegacyWordLevel, en);

  @override
  List<String> get favorites => <String>[
        for (final String id
            in (_kv.get(ProfileKeys.favorites, defaultValue: <String>[])
                    as List)
                .cast<String>())
          enFromWordId(id) ?? id,
      ];

  @override
  Future<void> toggleFavorite(String en) async {
    final String id = _wordKey(en);
    final List<String> all = (_kv.get(
                ProfileKeys.favorites, defaultValue: <String>[]) as List)
            .cast<String>()
        .toList();
    final bool exists = all.any((String w) => enFromWordId(w) == en);
    final List<String> next = exists
        ? all.where((String w) => enFromWordId(w) != en).toList()
        : <String>[...all, id];
    await _kv.put(ProfileKeys.favorites, next);
  }

  @override
  List<String> get repeats => <String>[
        for (final String id
            in (_kv.get(ProfileKeys.repeats, defaultValue: <String>[]) as List)
                .cast<String>())
          enFromWordId(id) ?? id,
      ];

  @override
  Future<void> addRepeatWord(String en) async {
    final String id = _wordKey(en);
    final List<String> all = (_kv.get(
                ProfileKeys.repeats, defaultValue: <String>[]) as List)
            .cast<String>()
        .toList();
    if (all.any((String w) => enFromWordId(w) == en)) return;
    await _kv.put(ProfileKeys.repeats, <String>[...all, id]);
  }

  @override
  Future<void> removeRepeatWord(String en) async {
    final List<String> all = (_kv.get(
                ProfileKeys.repeats, defaultValue: <String>[]) as List)
            .cast<String>()
        .toList();
    final List<String> next =
        all.where((String w) => enFromWordId(w) != en).toList();
    if (next.length == all.length) return;
    await _kv.put(ProfileKeys.repeats, next);
  }

  /// Мост A3-06 этап 2: в хранилище ключи статистики — wordId,
  /// наружу (сигнатура этапа 3 не менялась) отдаём написания en.
  /// Записи с одинаковым en с разных уровней схлопнутся в одну —
  /// на мосте это сознательное допущение, контент пока уровень 1.
  @override
  Map<String, Map<String, num>> get scoutStats {
    final Map<dynamic, dynamic> raw = _kv.get(
        ProfileKeys.scout, defaultValue: <String, Map<String, num>>{});
    final Map<String, Map<String, num>> result = <String, Map<String, num>>{};
    for (final MapEntry<dynamic, dynamic> e in raw.entries) {
      final String en = enFromWordId(e.key as String) ?? e.key as String;
      result[en] = (e.value as Map).cast<String, num>();
    }
    return result;
  }

  @override
  Future<int> scoutAnswer(
    String en, {
    required bool correct,
    DateTime? now,
  }) async {
    final int today = CalendarPolicy.reviewDay(now ?? DateTime.now());
    final String wordId = _wordKey(en);
    final Map<dynamic, dynamic> raw = _kv.get(
        ProfileKeys.scout, defaultValue: <String, Map<String, num>>{});
    final Map<String, num> prev =
        (raw[wordId] as Map?)?.cast<String, num>() ??
            <String, num>{'n': 0, 'ef': 2.5, 'iv': 0, 'due': 0};
    int n = prev['n']!.toInt();
    double ef = prev['ef']!.toDouble();
    int iv;
    if (correct) {
      n += 1;
      if (n == 1) {
        iv = 1;
      } else if (n == 2) {
        iv = 3;
      } else if (n == 3) {
        iv = 6;
      } else {
        iv = (prev['iv']!.toInt() * ef).round();
      }
      ef = (ef + 0.05).clamp(1.3, 2.8).toDouble();
    } else {
      n = 0;
      ef = max(1.3, ef - 0.2);
      iv = 1;
    }
    final Map<String, num> next =
        <String, num>{'n': n, 'ef': ef, 'iv': iv, 'due': today + iv};
    await _kv.put(
      ProfileKeys.scout,
      <String, Map<String, num>>{
        for (final MapEntry<dynamic, dynamic> e in raw.entries)
          e.key as String: (e.value as Map).cast<String, num>(),
        wordId: next,
      },
    );
    return iv;
  }

  @override
  List<String> scoutDueWords({
    required List<String> pool,
    DateTime? now,
    int limit = 8,
  }) {
    final int today = CalendarPolicy.reviewDay(now ?? DateTime.now());
    final Map<dynamic, dynamic> raw = _kv.get(
        ProfileKeys.scout, defaultValue: <String, Map<String, num>>{});
    // Мост A3-06 этап 2: pool — написания en (сигнатура этапа 3 не
    // менялась), в хранилище ищем по wordId; наружу возвращаем en.
    final Map<String, int?> dueById = <String, int?>{
      for (final String en in pool)
        _wordKey(en): (raw[_wordKey(en)] as Map?)?['due']?.toInt(),
    };
    final List<String> due = <String>[
      for (final String en in pool)
        if (dueById[_wordKey(en)] == null ||
            dueById[_wordKey(en)]! <= today)
          en,
    ];
    // Приоритет по ТЗ: сначала старые долги — чем давнее срок, тем
    // раньше повторяем; новые слова (без статистики) — после всех долгов.
    due.sort((String a, String b) {
      final int? dueA = dueById[_wordKey(a)];
      final int? dueB = dueById[_wordKey(b)];
      if (dueA == null && dueB == null) return 0;
      if (dueA == null) return 1;
      if (dueB == null) return -1;
      return dueA.compareTo(dueB);
    });
    return due.length > limit ? due.sublist(0, limit) : due;
  }

  @override
  Future<void> saveBossVictory({
    required int coins,
    required int xp,
    int? epochDay,
  }) {
    // D-01: награда за первую победу недели начисляется через
    // RewardService (eventId boss:victory:<reviewDay>); этот метод
    // только отмечает день. Ненулевые coins/xp запрещены.
    _rejectNonZeroReward(coins: coins, xp: xp);
    return _operationQueue.run<void>(() async {
      final Map<String, dynamic> updates = <String, dynamic>{
        ProfileKeys.bossDoneDay:
            epochDay ?? CalendarPolicy.reviewDay(DateTime.now()),
      };
      _applyStreakTo(updates);
      await _kv.putAll(updates);
    });
  }

  // ---------- Универсальное хранилище (файлы №12–13 патча) ----------
  @override
  Object? rawValue(String key) => _kv.get(key);

  @override
  Future<void> setRawValue(String key, Object? value) async {
    await _kv.put(key, value);
  }

  // ---------- Очередь повторений ----------
  @override
  Future<void> enqueueForReview(List<String> wordIds) async {
    final List<String> queue = (_kv.get(
      ProfileKeys.reviewQueue,
      defaultValue: <String>[],
    ) as List).cast<String>();
    final List<String> updated = <String>[...queue];
    for (final String raw in wordIds) {
      final String id = raw.trim();
      if (id.isNotEmpty && !updated.contains(id)) {
        updated.add(id);
      }
    }
    if (updated.length != queue.length) {
      await _kv.put(ProfileKeys.reviewQueue, updated);
    }
  }

  @override
  Future<void> removeFromReviewQueue(String wordId) async {
    final List<String> queue = (_kv.get(
      ProfileKeys.reviewQueue,
      defaultValue: <String>[],
    ) as List).cast<String>();
    if (queue.contains(wordId)) {
      await _kv.put(
        ProfileKeys.reviewQueue,
        queue.where((String w) => w != wordId).toList(),
      );
    }
  }

  // ---------- Начисление ресурсов (сервис наград) ----------
  @override
  Future<int> addCoins(int amount) {
    // Общий баланс обновляется внутри общей очереди операций
    // хранилища (INC-044), как и начисление наград через сервис.
    return _operationQueue.run<int>(() async {
      if (amount < 0) {
        throw ArgumentError.value(
          amount,
          'amount',
          'Начисление не может быть отрицательным.',
        );
      }
      final int updated = coins + amount;
      await _kv.put(ProfileKeys.coins, updated);
      return updated;
    });
  }

  @override
  Future<int> addXp(int amount) {
    // Общий баланс обновляется внутри общей очереди операций
    // хранилища (INC-044), как и начисление наград через сервис.
    return _operationQueue.run<int>(() async {
      if (amount < 0) {
        throw ArgumentError.value(
          amount,
          'amount',
          'Начисление не может быть отрицательным.',
        );
      }
      final int updated = xp + amount;
      await _kv.put(ProfileKeys.xp, updated);
      return updated;
    });
  }

  // ---------- Идемпотентное начисление наград (INC-042/043/044/045) ----------

  /// Читает сохранённый баланс для начисления награды (INC-043).
  ///
  /// Отсутствие ключа — легитимное начальное состояние (ноль);
  /// сохранённое значение неверного типа или вне допустимого диапазона —
  /// [RewardBalanceCorruptedException]: повреждённые данные не сбрасываются
  /// и не заменяются автоматически (DEC-013).
  int _readRewardBalance(String key) {
    if (!_kv.containsKey(key)) {
      return 0;
    }
    final Object? raw = _kv.get(key);
    return RewardBalancePolicy.decodeBalance(raw, name: key);
  }

  @override
  Future<RewardApplicationResult> applyRewardEvent({
    required String eventId,
    required int xp,
    required int coins,
  }) {
    // Валидация до постановки в очередь и до любых записей (R42-02/03,
    // INC-043): единая политика RewardEventId и RewardBalancePolicy.
    final String normalizedEventId = RewardEventId.normalize(eventId);
    RewardBalancePolicy.validateAmount(xp, name: 'xp');
    RewardBalancePolicy.validateAmount(coins, name: 'coins');

    // Критическая секция (R42-04, INC-044): чтение реестра и баланса,
    // проверка дедупликации и вычисление новых значений выполняются
    // внутри общей очереди операций хранилища — синхронно до первой
    // await-точки — затем одна составная запись (putAll). Вложенный
    // вызов из уже выполняющейся операции очереди (например,
    // завершение урока → grant) выполняется немедленно и не меняет
    // порядок операций.
    return _operationQueue.run<RewardApplicationResult>(() async {
      final bool registryExists =
          _kv.containsKey(ProfileKeys.processedRewardEvents);
      final Object? rawRegistry =
          registryExists ? _kv.get(ProfileKeys.processedRewardEvents) : null;
      final Set<String> processed = decodeRewardRegistry(
        rawRegistry,
        keyExists: registryExists,
      );

      final int currentXp = _readRewardBalance(ProfileKeys.xp);
      final int currentCoins = _readRewardBalance(ProfileKeys.coins);

      if (processed.contains(normalizedEventId)) {
        // Повтор того же eventId: баланс не меняется (R42-01).
        return RewardApplicationResult(
          applied: false,
          totalXp: currentXp,
          totalCoins: currentCoins,
        );
      }

      // Чистое вычисление баланса без обращений к хранилищу (INC-045).
      final RewardBalanceUpdate update = RewardCalculation.calculate(
        currentXp: currentXp,
        currentCoins: currentCoins,
        rewardXp: xp,
        rewardCoins: coins,
      );

      // Одна составная запись: XP + монеты + реестр (R42-04). Другие
      // ключи не затрагиваются (R42-11): стрик, уроки, ежедневная цель,
      // неизвестные ключи и снимок остаются неизменными. putAll не
      // считается Hive-транзакцией — риск прерывания процесса
      // задокументирован (DEC-013); повтор безопасен благодаря
      // идемпотентности.
      await _kv.putAll(<String, dynamic>{
        ProfileKeys.xp: update.newXp,
        ProfileKeys.coins: update.newCoins,
        // Новый список (не toList(growable: false)..add): фиксированный
        // список запрещает изменение длины — реестр должен расти
        // (DEC-013). Найдено ревью PRE-043-001.
        ProfileKeys.processedRewardEvents: <String>[
          ...processed,
          normalizedEventId,
        ],
      });

      return RewardApplicationResult(
        applied: true,
        totalXp: update.newXp,
        totalCoins: update.newCoins,
      );
    });
  }

  @override
  Future<RewardApplicationResult> applyRepeatableReward({
    required int xp,
    required int coins,
  }) {
    // Валидация до постановки в очередь и до любых записей (R42-02/03,
    // INC-043): единая политика RewardBalancePolicy.
    RewardBalancePolicy.validateAmount(xp, name: 'xp');
    RewardBalancePolicy.validateAmount(coins, name: 'coins');

    // Повторяемая награда (D-01): реестр не читается и не пишется,
    // дедупликации нет — каждая сессия начисляется заново. Критическая
    // секция в общей очереди операций (INC-044): чтение баланса и
    // вычисление выполняются синхронно до первой await-точки, затем
    // одна составная запись (R42-04); другие ключи не затрагиваются
    // (R42-11).
    return _operationQueue.run<RewardApplicationResult>(() async {
      final int currentXp = _readRewardBalance(ProfileKeys.xp);
      final int currentCoins = _readRewardBalance(ProfileKeys.coins);

      final RewardBalanceUpdate update = RewardCalculation.calculate(
        currentXp: currentXp,
        currentCoins: currentCoins,
        rewardXp: xp,
        rewardCoins: coins,
      );

      await _kv.putAll(<String, dynamic>{
        ProfileKeys.xp: update.newXp,
        ProfileKeys.coins: update.newCoins,
      });

      return RewardApplicationResult(
        applied: true,
        totalXp: update.newXp,
        totalCoins: update.newCoins,
      );
    });
  }
}
