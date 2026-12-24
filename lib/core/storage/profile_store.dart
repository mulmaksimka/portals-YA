import 'dart:math';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:hive_flutter/hive_flutter.dart';

import '../time/game_days.dart';
import '../time/streaks.dart';

/// Хранилище профиля игрока: результат входного теста, прогресс
/// по уровням Деревни новичков, монеты, опыт и легендарные слова.
/// Данные хранятся локально, в Hive.
class ProfileStore {
  ProfileStore(this._box);

  final Box _box;

  bool get placementDone => _box.get('placementDone', defaultValue: false) == true;

  String get level => _box.get('level', defaultValue: 'A1') as String;

  int get coins => _box.get('coins', defaultValue: 0) as int;

  int get xp => _box.get('xp', defaultValue: 0) as int;

  /// Звук включён? Настройка игрока, по умолчанию — включён.
  bool get soundOn => _box.get('soundOn', defaultValue: true) == true;

  Future<void> setSoundOn(bool value) => _box.put('soundOn', value);

  /// Озвучка слов (голос) в упражнениях включена? Отдельная настройка:
  /// можно заглушить эффекты, но оставить голос — и наоборот.
  bool get voiceOn => _box.get('voiceOn', defaultValue: true) == true;

  Future<void> setVoiceOn(bool value) => _box.put('voiceOn', value);

  /// Диалоговый квест уровня уже пройден?
  bool isDialogDone(int level) =>
      (_box.get('dialogDone', defaultValue: <int>[]) as List)
          .cast<int>()
          .contains(level);

  Future<void> markDialogDone(int level) async {
    final List<int> done =
        (_box.get('dialogDone', defaultValue: <int>[]) as List).cast<int>();
    if (!done.contains(level)) {
      await _box.put('dialogDone', <int>[...done, level]);
    }
  }

  /// Награда за первый полный диалог уровня. Повтор — без награды.
  /// Все изменения записываются одной операцией (putAll): сбой в
  /// середине не оставит монеты без отметки о диалоге.
  Future<void> awardDialog(
    int level, {
    required int coins,
    required int xp,
  }) async {
    if (isDialogDone(level)) return;
    final List<int> done =
        (_box.get('dialogDone', defaultValue: <int>[]) as List).cast<int>();
    final Map<String, dynamic> updates = <String, dynamic>{
      'coins': this.coins + coins,
      'xp': this.xp + xp,
      'dialogDone': <int>[...done, level],
    };
    _applyStreakTo(updates);
    await _box.putAll(updates);
  }

  /// Легендарные слова из сундуков — на английском.
  List<String> get legendaryWords =>
      (_box.get('legendary', defaultValue: <String>[]) as List).cast<String>();

  /// Сколько сессий уровня уже пройдено (0..3).
  int sessionsDoneFor(int level) =>
      _box.get('lvl${level}_done', defaultValue: 0) as int;

  /// Звёзды уровня (выдаются по финальному чеку).
  int starsFor(int level) =>
      _box.get('lvl${level}_stars', defaultValue: 0) as int;

  /// Личный рекорд по сессии или чеку уровня.
  int bestScoreFor(int level, int session) =>
      _box.get('best_lvl${level}_s$session', defaultValue: 0) as int;

  /// Личный рекорд тренировочной механики («Снайпер», «Тень страха»,
  /// «Словоед»). Тренировки не двигают прогресс сессий — только
  /// монеты, опыт и рекорд.
  int trainingBestFor(String mode, int level) =>
      _box.get('train_${mode}_lvl$level', defaultValue: 0) as int;

  /// Хоррор-механика «Тень страха» включена? ТЗ: её можно отключить —
  /// не всем по вкусу напряжение.
  bool get shadowOn => _box.get('shadowOn', defaultValue: true) == true;

  Future<void> setShadowOn(bool value) => _box.put('shadowOn', value);

  // ---------- Стрик: серия дней с тренировками ----------

  /// Серия дней с тренировками: текущая, рекорд и последний отмеченный
  /// день. Тренировкой считается любой завершённый заход — сессия или
  /// чек уровня, тренировка, диалоговый квест, рейд или босс.
  StreakState get streak => StreakState(
        current: _box.get('streakCurrent', defaultValue: 0) as int,
        best: _box.get('streakBest', defaultValue: 0) as int,
        lastDay: _box.get('streakLastDay', defaultValue: 0) as int,
      );

  /// Проставляет ключи стрика в карте обновлений: отметка дня, длина
  /// серии и рекорд записываются атомарно вместе с наградой за тренировку.
  void _applyStreakTo(Map<String, dynamic> updates) {
    final StreakState s = streakAfter(streak, dayIndexUtc(DateTime.now()));
    updates['streakCurrent'] = s.current;
    updates['streakBest'] = s.best;
    updates['streakLastDay'] = s.lastDay;
  }

  // ---------- Ежедневное напоминание ----------

  /// Ежедневное напоминание о тренировке включено?
  bool get reminderOn => _box.get('reminderOn', defaultValue: false) == true;

  Future<void> setReminderOn(bool value) => _box.put('reminderOn', value);

  /// Час и минута напоминания по местному времени устройства.
  int get reminderHour => _box.get('reminderHour', defaultValue: 20) as int;

  int get reminderMinute =>
      _box.get('reminderMinute', defaultValue: 0) as int;

  Future<void> setReminderTime(int hour, int minute) =>
      _box.putAll(<String, dynamic>{
        'reminderHour': hour,
        'reminderMinute': minute,
      });

  /// Инвентарь: id предметов лута из рейдов.
  List<String> get inventory =>
      (_box.get('inventory', defaultValue: <String>[]) as List).cast<String>();

  /// Добавляет предмет лута в инвентарь. Возвращает false, если такой
  /// предмет уже есть — рейд может обменять повтор на монеты.
  Future<bool> addLootItem(String id) async {
    final List<String> items = inventory;
    if (items.contains(id)) return false;
    await _box.put('inventory', <String>[...items, id]);
    return true;
  }

  Future<void> savePlacement(String level) async {
    // Признак и уровень записываются атомарно — иначе сбой между
    // двумя записями мог оставить «тест пройден» без результата.
    await _box.putAll(<String, dynamic>{
      'placementDone': true,
      'level': level,
    });
  }

  /// Пока тест можно перепройти сколько угодно раз.
  Future<void> resetPlacement() async {
    await _box.put('placementDone', false);
  }

  Future<void> markSessionDone(int level, int session) async {
    if (session > sessionsDoneFor(level)) {
      await _box.put('lvl${level}_done', session);
    }
  }

  /// Сохраняет итог сессии или чека: очки, монеты, опыт, звёзды,
  /// личный рекорд и найденное легендарное слово. Всё записывается
  /// одной операцией putAll: сбой в середине не оставит полусделанного.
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
    await _box.putAll(updates);
  }

  /// Итог тренировки: монеты, опыт и рекорд — без продвижения
  /// по сессиям и звёздам уровня. Атомарно, одной операцией.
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
    await _box.putAll(updates);
  }

  /// День (эпоха), когда босс был побеждён в последний раз.
  /// 0 — босс ещё не побеждён. Дни считаются по UTC — см. game_days.dart.
  int get bossDoneDay => _box.get('bossDoneDay', defaultValue: 0) as int;

  /// Босс доступен? Раз в неделю: со дня прошлой победы должно пройти
  /// не меньше 7 дней. Дни — по UTC. [now] можно подменить в тестах.
  bool isBossReady({DateTime? now}) {
    final int today = dayIndexUtc(now ?? DateTime.now());
    return today - bossDoneDay >= 7;
  }

  /// Избранные слова (en) — помечаются звёздочкой в словаре.
  List<String> get favorites =>
      (_box.get('favorites', defaultValue: <String>[]) as List).cast<String>();

  Future<void> toggleFavorite(String en) async {
    final List<String> favs = favorites;
    if (favs.contains(en)) {
      await _box.put('favorites',
          favs.where((String w) => w != en).toList());
    } else {
      await _box.put('favorites', <String>[...favs, en]);
    }
  }

  /// Слова, отложенные «на повторение» после урока.
  List<String> get repeats =>
      (_box.get('repeats', defaultValue: <String>[]) as List).cast<String>();

  Future<void> addRepeatWord(String en) async {
    if (!repeats.contains(en)) {
      await _box.put('repeats', <String>[...repeats, en]);
    }
  }

  Future<void> removeRepeatWord(String en) async {
    final List<String> r = repeats;
    if (r.contains(en)) {
      await _box.put(
          'repeats', r.where((String w) => w != en).toList());
    }
  }

  // ---------- Разведка: интервальное повторение (SM-2) ----------

  /// Статистика разведки по каждому слову: n — серия успехов,
  /// ef — коэффициент лёгкости, iv — интервал в днях,
  /// due — день (эпохи) следующего повтора.
  Map<String, Map<String, num>> get scoutStats {
    final Map<dynamic, dynamic> raw = _box.get(
        'scout', defaultValue: <String, Map<String, num>>{});
    return <String, Map<String, num>>{
      for (final MapEntry<dynamic, dynamic> e in raw.entries)
        (e.key as String): (e.value as Map).cast<String, num>(),
    };
  }

  /// Обновление интервала повторения по упрощённому SM-2.
  /// Верные ответы растят интервал (1 → 3 → 6 дней, дальше ×ef),
  /// ошибка возвращает слово на завтра. Возвращает новый интервал.
  Future<int> scoutAnswer(
    String en, {
    required bool correct,
    DateTime? now,
  }) async {
    final int today = dayIndexUtc(now ?? DateTime.now());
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
    await _box.put('scout', stats);
    return iv;
  }

  /// Слова пула, которые пора повторять: у новых слов записи нет —
  /// они ждут разведку сразу; у знакомых — с приходом срока due.
  /// Приоритет: сначала более просроченные, потом новые.
  List<String> scoutDueWords({
    required List<String> pool,
    DateTime? now,
    int limit = 8,
  }) {
    final int today = dayIndexUtc(now ?? DateTime.now());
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

  /// Победа над боссом: награда и отметка недели — атомарно, одной
  /// операцией putAll.
  Future<void> saveBossVictory({
    required int coins,
    required int xp,
    int? epochDay,
  }) async {
    final Map<String, dynamic> updates = <String, dynamic>{
      'coins': this.coins + coins,
      'xp': this.xp + xp,
      'bossDoneDay': epochDay ?? dayIndexUtc(DateTime.now()),
    };
    _applyStreakTo(updates);
    await _box.putAll(updates);
  }
}

final profileStoreProvider = Provider<ProfileStore>((ref) {
  return ProfileStore(Hive.box('profile'));
});
