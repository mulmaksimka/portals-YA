/// Репозиторий учебного контента Деревни (audit A3-07, этап 1).
///
/// Загружает JSON из assets/data/, валидирует его ContentValidator'ом
/// и собирает экземпляры существующих типизированных классов
/// (SprintWord, VillageLevelWords, VillageDialogQuest). До этапа 2
/// экраны продолжают читать Dart-константы; паритет-тест защищает
/// JSON от расхождения с ними.
library;

import 'dart:convert';

import 'package:flutter/material.dart' show Icons, IconData;
import 'package:flutter/services.dart' show rootBundle;

import 'village_models.dart';
import 'content_validator.dart';

/// Белый список иконок NPC: строковый ключ из JSON -> IconData.
const Map<String, IconData> npcIcons = <String, IconData>{
  'storefront': Icons.storefront,
  'terrain': Icons.terrain,
  'construction': Icons.construction,
};

/// Контент Деревни целиком: словарь, темы, диалоговые квесты.
class VillageContent {
  final List<VillageLevelWords> levels;
  final Map<String, String> topics;
  final List<String> topicsOrder;
  final List<VillageDialogQuest> quests;

  const VillageContent({
    required this.levels,
    required this.topics,
    required this.topicsOrder,
    required this.quests,
  });
}

/// Ошибка валидации контента: собирает все нарушения в один список,
/// чтобы редактор контента починил их за один проход.
class ContentValidationError implements Exception {
  final List<String> errors;

  ContentValidationError(this.errors);

  @override
  String toString() => 'ContentValidationError:\n${errors.join('\n')}';
}

/// Загружает и валидирует контент Деревни из assets/data/.
///
/// Бросает [ContentValidationError], если контент не проходит валидацию.
Future<VillageContent> loadVillageContent() async {
  final wordsRaw = jsonDecode(
    await rootBundle.loadString('assets/data/village_words.json'),
  );
  final dialogsRaw = jsonDecode(
    await rootBundle.loadString('assets/data/village_dialogs.json'),
  );
  if (wordsRaw is! Map<String, Object?>) {
    throw StateError('assets/data/village_words.json: ожидается JSON-объект');
  }
  if (dialogsRaw is! Map<String, Object?>) {
    throw StateError('assets/data/village_dialogs.json: ожидается JSON-объект');
  }

  final errors = <String>[
    ...validateVillageWordsJson(wordsRaw),
    ...validateVillageDialogsJson(
      dialogsRaw,
      allowedIcons: npcIcons.keys.toSet(),
      allowedLevels: wordsRaw['levels'] is List
          ? (wordsRaw['levels'] as List)
              .whereType<Map<String, Object?>>()
              .map((l) => l['level'])
              .whereType<int>()
              .toSet()
          : null,
    ),
  ];
  if (errors.isNotEmpty) {
    throw ContentValidationError(errors);
  }

  final levels = (wordsRaw['levels'] as List).map<VillageLevelWords>((raw) {
    final l = raw as Map<String, Object?>;
    return VillageLevelWords(
      level: l['level'] as int,
      sessions: (l['sessions'] as List)
          .map<List<SprintWord>>(
            (session) => (session as List)
                .map<SprintWord>(
                  (word) => _wordFromJson(word as Map<String, Object?>),
                )
                .toList(),
          )
          .toList(),
      checkWords: (l['checkWords'] as List)
          .map<SprintWord>(
            (word) => _wordFromJson(word as Map<String, Object?>),
          )
          .toList(),
    );
  }).toList();

  final topics = <String, String>{
    for (final entry in (wordsRaw['topics'] as Map).entries)
      entry.key as String: entry.value as String,
  };
  final topicsOrder =
      (wordsRaw['topicsOrder'] as List).map((e) => e as String).toList();

  final quests = (dialogsRaw['quests'] as List).map<VillageDialogQuest>((raw) {
    final q = raw as Map<String, Object?>;
    final iconKey = q['npcIcon'] as String;
    final icon = npcIcons[iconKey];
    if (icon == null) {
      throw ContentValidationError([
        'dialogs.quest.level ${q['level']}: неизвестная иконка "$iconKey"',
      ]);
    }
    return VillageDialogQuest(
      level: q['level'] as int,
      scene: q['scene'] as String,
      npcName: q['npcName'] as String,
      npcIcon: icon,
      coins: q['coins'] as int,
      xp: q['xp'] as int,
      steps: (q['steps'] as List).map<DialogStep>((stepRaw) {
        final s = stepRaw as Map<String, Object?>;
        return DialogStep(
          npcEn: s['npcEn'] as String,
          npcRu: s['npcRu'] as String,
          replies: (s['replies'] as List).map<DialogReply>((replyRaw) {
            final r = replyRaw as Map<String, Object?>;
            return DialogReply(
              r['en'] as String,
              r['ru'] as String,
              isCorrect: r['isCorrect'] as bool? ?? false,
            );
          }).toList(),
        );
      }).toList(),
    );
  }).toList();

  return VillageContent(
    levels: levels,
    topics: topics,
    topicsOrder: topicsOrder,
    quests: quests,
  );
}

SprintWord _wordFromJson(Map<String, Object?> json) {
  return SprintWord(
    json['en'] as String,
    json['ru'] as String,
    rare: json['rare'] as bool? ?? false,
    // A3-06 этап 1: id опционален; отсутствующее поле означает
    // детерминированный идентификатор wordIdFor(level, en) на экранах.
    id: json['id'] as String?,
  );
}
