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
}

final profileStoreProvider = Provider<ProfileStore>((ref) {
  return ProfileStore(Hive.box('profile'));
});
