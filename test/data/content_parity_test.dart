import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:portals/data/content/content_repository.dart';
import 'package:portals/data/dialogs_village.dart';
import 'package:portals/data/words_village.dart';

/// Паритет assets/data/*.json с Dart-константами (audit A3-07, этап 1).
/// До этапа 2 Dart остаётся источником данных для экранов; тест
/// не даёт JSON расходиться с ним.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('JSON словаря паритетен villageLevels и темам', () async {
    final content = await loadVillageContent();

    expect(content.levels.length, villageLevels.length);
    for (var i = 0; i < villageLevels.length; i++) {
      final fromJson = content.levels[i];
      final fromDart = villageLevels[i];
      expect(fromJson.level, fromDart.level, reason: 'level $i');
      expect(fromJson.sessions.length, fromDart.sessions.length,
          reason: 'level ${fromDart.level} sessions');
      for (var s = 0; s < fromDart.sessions.length; s++) {
        expect(fromJson.sessions[s].length, fromDart.sessions[s].length,
            reason: 'level ${fromDart.level} session $s size');
        for (var w = 0; w < fromDart.sessions[s].length; w++) {
          expect(fromJson.sessions[s][w].en, fromDart.sessions[s][w].en,
              reason: 'level ${fromDart.level} session $s word $w en');
          expect(fromJson.sessions[s][w].ru, fromDart.sessions[s][w].ru,
              reason: 'level ${fromDart.level} session $s word $w ru');
          expect(fromJson.sessions[s][w].rare, fromDart.sessions[s][w].rare,
              reason: 'level ${fromDart.level} session $s word $w rare');
        }
      }
      expect(fromJson.checkWords.length, fromDart.checkWords.length,
          reason: 'level ${fromDart.level} checkWords size');
      for (var w = 0; w < fromDart.checkWords.length; w++) {
        expect(fromJson.checkWords[w].en, fromDart.checkWords[w].en,
            reason: 'level ${fromDart.level} check word $w en');
        expect(fromJson.checkWords[w].ru, fromDart.checkWords[w].ru,
            reason: 'level ${fromDart.level} check word $w ru');
      }
    }

    expect(content.topics, wordTopics);
    expect(content.topicsOrder, wordTopicsOrder);
  });

  test('JSON диалогов паритетен villageDialogs', () async {
    final content = await loadVillageContent();

    expect(content.quests.length, villageDialogs.length);
    for (var i = 0; i < villageDialogs.length; i++) {
      final fromJson = content.quests[i];
      final fromDart = villageDialogs[i];
      expect(fromJson.level, fromDart.level, reason: 'quest $i level');
      expect(fromJson.scene, fromDart.scene, reason: 'quest $i scene');
      expect(fromJson.npcName, fromDart.npcName, reason: 'quest $i npcName');
      expect(fromJson.npcIcon, fromDart.npcIcon, reason: 'quest $i npcIcon');
      expect(fromJson.coins, fromDart.coins, reason: 'quest $i coins');
      expect(fromJson.xp, fromDart.xp, reason: 'quest $i xp');
      expect(fromJson.steps.length, fromDart.steps.length,
          reason: 'quest $i steps');
      for (var s = 0; s < fromDart.steps.length; s++) {
        expect(fromJson.steps[s].npcEn, fromDart.steps[s].npcEn,
            reason: 'quest $i step $s npcEn');
        expect(fromJson.steps[s].npcRu, fromDart.steps[s].npcRu,
            reason: 'quest $i step $s npcRu');
        expect(fromJson.steps[s].replies.length, fromDart.steps[s].replies.length,
            reason: 'quest $i step $s replies');
        for (var r = 0; r < fromDart.steps[s].replies.length; r++) {
          expect(fromJson.steps[s].replies[r].en, fromDart.steps[s].replies[r].en,
              reason: 'quest $i step $s reply $r en');
          expect(fromJson.steps[s].replies[r].ru, fromDart.steps[s].replies[r].ru,
              reason: 'quest $i step $s reply $r ru');
          expect(
            fromJson.steps[s].replies[r].isCorrect,
            fromDart.steps[s].replies[r].isCorrect,
            reason: 'quest $i step $s reply $r isCorrect',
          );
        }
      }
    }
  });

  test('Паритет репозитория и констант уровня 1 по типизированным объектам',
      () async {
    final content = await loadVillageContent();
    final jsonWords = content.levels[0].allWords.map((w) => w.en).toSet();
    final dartWords = villageLevels[0].allWords.map((w) => w.en).toSet();
    expect(jsonWords, dartWords);
  });
}
