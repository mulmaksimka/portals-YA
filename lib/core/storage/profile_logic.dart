import 'dart:math';

import '../time/calendar_policy.dart';
import '../time/streaks.dart';
import 'profile_store.dart';

/// Простая пара «ключ–значение», за которой спрятан реальный склад
/// данных: Hive — в приложении, карта в памяти — в тестах.
abstract class ProfileKeyValueStore {
  dynamic get(String key, {dynamic defaultValue});
  Future<void> put(String key, dynamic value);
  Future<void> putAll(Map<String, dynamic> entries);
}

/// Общая реализация бизнес-правил профиля. Работает поверх любой
/// пары «ключ–значение», поэтому правила наград, стриков и разведки
/// существуют в проекте в единственном экземпляре: и приложение, и
/// тесты проверяют один и тот же код (ТЗ, этап 3).
class ProfileLogic implements ProfileStore {
  ProfileLogic(this._kv);

  final ProfileKeyValueStore _kv;

  @override
  bool get placementDone => _kv.get('placementDone', defaultValue: false) == true;

  @override
  String get level => _kv.get('level', defaultValue: 'A1') as String;

  @override
  int get coins => _kv.get('coins', defaultValue: 0) as int;

  @override
  int get xp => _kv.get('xp', defaultValue: 0) as int;

  @override
  bool get soundOn => _kv.get('soundOn', defaultValue: true) == true;

  @override
  Future<void> setSoundOn(bool value) => _kv.put('soundOn', value);

  @override
  bool get voiceOn => _kv.get('voiceOn', defaultValue: true) == true;

  @override
  Future<void> setVoiceOn(bool value) => _kv.put('voiceOn', value);

  @override
  bool get shadowOn => _kv.get('shadowOn', defaultValue: true) == true;

  @override
  Future<void> setShadowOn(bool value) => _kv.put('shadowOn', value);

  @override
  bool isDialogDone(int level) =>
      (_kv.get('dialogDone', defaultValue: <int>[]) as List)
          .cast<int>()
          .contains(level);

  @override
  Future<void> markDialogDone(int level) async {
    final List<int> done =
        (_kv.get('dialogDone', defaultValue: <int>[]) as List).cast<int>();
    if (!done.contains(level)) {
      await _kv.put('dialogDone', <int>[...done, level]);
    }
  }

  @override
  Future<void> awardDialog(
    int level, {
    required int coins,
    required int xp,
  }) async {
    if (isDialogDone(level)) return;
    final List<int> done =
        (_kv.get('dialogDone', defaultValue: <int>[]) as List).cast<int>();
    final Map<String, dynamic> updates = <String, dynamic>{
      'coins': this.coins + coins,
      'xp': this.xp + xp,
      'dialogDone': <int>[...done, level],
    };
    _applyStreakTo(updates);
    await _kv.putAll(updates);
  }

  @override
  List<String> get legendaryWords =>
      (_kv.get('legendary', defaultValue: <String>[]) as List).cast<String>();

  @override
  int sessionsDoneFor(int level) =>
      _kv.get('lvl${level}_done', defaultValue: 0) as int;

  @override
  int starsFor(int level) =>
      _kv.get('lvl${level}_stars', defaultValue: 0) as int;

  @override
  int bestScoreFor(int level, int session) =>
      _kv.get('best_lvl${level}_s$session', defaultValue: 0) as int;

  @override
  int trainingBestFor(String mode, int level) =>
      _kv.get('train_${mode}_lvl$level', defaultValue: 0) as int;

  @override
  StreakState get streak => StreakState(
        current: _kv.get('streakCurrent', defaultValue: 0) as int,
        best: _kv.get('streakBest', defaultValue: 0) as int,
        lastDay: _kv.get('streakLastDay', defaultValue: 0) as int,
      );

  /// Проставляет ключи стрика в карте обновлений: отметка дня, длина
  /// серии и рекорд записываются атомарно вместе с наградой.
  void _applyStreakTo(Map<String, dynamic> updates) {
    // Стрик — по локальному календарному дню (ТЗ 2.0, раздел 3.1.18,
    // решение владельца 24.12.2026, вариант Б): игрок не теряет серию
    // из-за того, что полночь UTC не совпадает с местной полуночью.
    final StreakState s = streakAfter(streak, CalendarPolicy.streakDay());
    updates['streakCurrent'] = s.current;
    updates['streakBest'] = s.best;
    updates['streakLastDay'] = s.lastDay;
  }

  @override
  bool get reminderOn => _kv.get('reminderOn', defaultValue: false) == true;

  @override
  Future<void> setReminderOn(bool value) => _kv.put('reminderOn', value);

  @override
  int get reminderHour => _kv.get('reminderHour', defaultValue: 20) as int;

  @override
  int get reminderMinute =>
      _kv.get('reminderMinute', defaultValue: 0) as int;

  @override
  Future<void> setReminderTime(int hour, int minute) =>
      _kv.putAll(<String, dynamic>{
        'reminderHour': hour,
        'reminderMinute': minute,
      });

  @override
  List<String> get inventory =>
      (_kv.get('inventory', defaultValue: <String>[]) as List).cast<String>();

  @override
  Future<bool> addLootItem(String id) async {
    final List<String> items = inventory;
    if (items.contains(id)) return false;
    await _kv.put('inventory', <String>[...items, id]);
    return true;
  }

  @override
  Future<void> savePlacement(String level) async {
    // Признак и уровень записываются атомарно — иначе сбой между
    // двумя записями мог оставить «тест пройден» без результата.
    await _kv.putAll(<String, dynamic>{
      'placementDone': true,
      'level': level,
    });
  }

  @override
  Future<void> resetPlacement() async {
    await _kv.put('placementDone', false);
  }

  @override
  Future<void> markSessionDone(int level, int session) async {
    if (session > sessionsDoneFor(level)) {
      await _kv.put('lvl${level}_done', session);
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
  }) async {
    final Map<String, dynamic> updates = <String, dynamic>{
      'coins': coins + earnedCoins,
      'xp': xp + earnedXp,
    };

    if (score > bestScoreFor(level, session)) {
      updates['best_lvl${level}_s$session'] = score;
    }

    if (isCheck) {
      updates['lvl${level}_stars'] = max(starsFor(level), stars);
    } else if (session > sessionsDoneFor(level)) {
      updates['lvl${level}_done'] = session;
    }

    final List<String> legendary = legendaryWords;
    if (legendaryWord != null && !legendary.contains(legendaryWord)) {
      updates['legendary'] = <String>[...legendary, legendaryWord];
    }

    _applyStreakTo(updates);
    await _kv.putAll(updates);
  }

  @override
  Future<void> saveTrainingResult({
    required String mode,
    required int level,
    required int score,
    required int earnedCoins,
    required int earnedXp,
  }) async {
    final Map<String, dynamic> updates = <String, dynamic>{
      'coins': coins + earnedCoins,
      'xp': xp + earnedXp,
    };
    if (score > trainingBestFor(mode, level)) {
      updates['train_${mode}_lvl$level'] = score;
    }
    _applyStreakTo(updates);
    await _kv.putAll(updates);
  }

  @override
  int get bossDoneDay => _kv.get('bossDoneDay', defaultValue: 0) as int;

  @override
  bool isBossReady({DateTime? now}) {
    final int today = CalendarPolicy.reviewDay(now ?? DateTime.now());
    return today - bossDoneDay >= 7;
  }

  @override
  List<String> get favorites =>
      (_kv.get('favorites', defaultValue: <String>[]) as List).cast<String>();

  @override
  Future<void> toggleFavorite(String en) async {
    final List<String> favs = favorites;
    if (favs.contains(en)) {
      await _kv.put('favorites',
          favs.where((String w) => w != en).toList());
    } else {
      await _kv.put('favorites', <String>[...favs, en]);
    }
  }

  @override
  List<String> get repeats =>
      (_kv.get('repeats', defaultValue: <String>[]) as List).cast<String>();

  @override
  Future<void> addRepeatWord(String en) async {
    if (!repeats.contains(en)) {
      await _kv.put('repeats', <String>[...repeats, en]);
    }
  }

  @override
  Future<void> removeRepeatWord(String en) async {
    final List<String> r = repeats;
    if (r.contains(en)) {
      await _kv.put(
          'repeats', r.where((String w) => w != en).toList());
    }
  }

  @override
  Map<String, Map<String, num>> get scoutStats {
    final Map<dynamic, dynamic> raw = _kv.get(
        'scout', defaultValue: <String, Map<String, num>>{});
    return <String, Map<String, num>>{
      for (final MapEntry<dynamic, dynamic> e in raw.entries)
        (e.key as String): (e.value as Map).cast<String, num>(),
    };
  }

  @override
  Future<int> scoutAnswer(
    String en, {
    required bool correct,
    DateTime? now,
  }) async {
    final int today = CalendarPolicy.reviewDay(now ?? DateTime.now());
    final Map<String, Map<String, num>> stats = scoutStats;
    final Map<String, num> prev = stats[en] ??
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
    stats[en] = {'n': n, 'ef': ef, 'iv': iv, 'due': today + iv};
    await _kv.put('scout', stats);
    return iv;
  }

  @override
  List<String> scoutDueWords({
    required List<String> pool,
    DateTime? now,
    int limit = 8,
  }) {
    final int today = CalendarPolicy.reviewDay(now ?? DateTime.now());
    final Map<String, Map<String, num>> stats = scoutStats;
    final List<String> due = <String>[
      for (final String en in pool)
        if (!stats.containsKey(en) || stats[en]!['due']!.toInt() <= today) en,
    ];
    // Приоритет по ТЗ: сначала старые долги — чем давнее срок, тем
    // раньше повторяем; новые слова (без статистики) — после всех долгов.
    due.sort((String a, String b) {
      final num? dueA = stats[a]?['due'];
      final num? dueB = stats[b]?['due'];
      if (dueA == null && dueB == null) return 0;
      if (dueA == null) return 1;
      if (dueB == null) return -1;
      return dueA.toInt().compareTo(dueB.toInt());
    });
    return due.length > limit ? due.sublist(0, limit) : due;
  }

  @override
  Future<void> saveBossVictory({
    required int coins,
    required int xp,
    int? epochDay,
  }) async {
    final Map<String, dynamic> updates = <String, dynamic>{
      'coins': this.coins + coins,
      'xp': this.xp + xp,
      'bossDoneDay': epochDay ?? CalendarPolicy.reviewDay(DateTime.now()),
    };
    _applyStreakTo(updates);
    await _kv.putAll(updates);
  }
}
