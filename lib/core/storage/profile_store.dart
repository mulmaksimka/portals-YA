import 'dart:math';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:hive_flutter/hive_flutter.dart';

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
  Future<void> awardDialog(
    int level, {
    required int coins,
    required int xp,
  }) async {
    if (isDialogDone(level)) return;
    await _box.put('coins', this.coins + coins);
    await _box.put('xp', this.xp + xp);
    await markDialogDone(level);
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
    await _box.put('placementDone', true);
    await _box.put('level', level);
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
  /// личный рекорд и найденное легендарное слово.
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
    await _box.put('coins', coins + earnedCoins);
    await _box.put('xp', xp + earnedXp);

    final String bestKey = 'best_lvl${level}_s$session';
    final int currentBest = bestScoreFor(level, session);
    if (score > currentBest) {
      await _box.put(bestKey, score);
    }

    if (isCheck) {
      await _box.put('lvl${level}_stars', max(starsFor(level), stars));
    } else {
      await markSessionDone(level, session);
    }

    final List<String> legendary = legendaryWords;
    if (legendaryWord != null && !legendary.contains(legendaryWord)) {
      await _box.put('legendary', <String>[...legendary, legendaryWord]);
    }
  }

  /// Итог тренировки: монеты, опыт и рекорд — без продвижения
  /// по сессиям и звёздам уровня.
  Future<void> saveTrainingResult({
    required String mode,
    required int level,
    required int score,
    required int earnedCoins,
    required int earnedXp,
  }) async {
    await _box.put('coins', coins + earnedCoins);
    await _box.put('xp', xp + earnedXp);
    final String bestKey = 'train_${mode}_lvl$level';
    if (score > trainingBestFor(mode, level)) {
      await _box.put(bestKey, score);
    }
  }

  /// День (эпоха), когда босс был побеждён в последний раз.
  /// 0 — босс ещё не побеждён.
  int get bossDoneDay => _box.get('bossDoneDay', defaultValue: 0) as int;

  /// Босс доступен? Раз в неделю: со дня прошлой победы должно пройти
  /// не меньше 7 дней. [now] можно подменить в тестах.
  bool isBossReady({DateTime? now}) {
    final DateTime at = now ?? DateTime.now();
    final int today = at.millisecondsSinceEpoch ~/ Duration.millisecondsPerDay;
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
    final DateTime at = now ?? DateTime.now();
    final int today =
        at.millisecondsSinceEpoch ~/ Duration.millisecondsPerDay;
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
    final DateTime at = now ?? DateTime.now();
    final int today =
        at.millisecondsSinceEpoch ~/ Duration.millisecondsPerDay;
    final Map<String, Map<String, num>> stats = scoutStats;
    final List<String> due = <String>[
      for (final String en in pool)
        if (!stats.containsKey(en) || stats[en]!['due']!.toInt() <= today) en,
    ];
    due.sort((String a, String b) {
      final int da = stats[a]?['due']?.toInt() ?? 0;
      final int db = stats[b]?['due']?.toInt() ?? 0;
      return da.compareTo(db);
    });
    return due.length > limit ? due.sublist(0, limit) : due;
  }

  /// Победа над боссом: награда и отметка недели.
  Future<void> saveBossVictory({
    required int coins,
    required int xp,
    int? epochDay,
  }) async {
    await _box.put('coins', this.coins + coins);
    await _box.put('xp', this.xp + xp);
    await _box.put(
      'bossDoneDay',
      epochDay ??
          DateTime.now().millisecondsSinceEpoch ~/ Duration.millisecondsPerDay,
    );
  }
}

final profileStoreProvider = Provider<ProfileStore>((ref) {
  return ProfileStore(Hive.box('profile'));
});
