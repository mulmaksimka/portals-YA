/// Типизированные модели учебного контента Деревни (мир A1).
///
/// Источник данных контента — assets/data/*.json (ContentRepository,
/// loadVillageContent). Dart-литералы удалены после этапа 2 A3-07:
/// JSON — единственный источник истины (docs/CONTENT_GUIDE.md).
/// Типы живут здесь; провайдер villageContentProvider реэкспортирует их,
/// экранам отдельные импорты литеральных файлов больше не нужны.

library;

import 'package:flutter/material.dart';

/// Детерминированный идентификатор слова (A3-06, схема v2).
///
/// Единая функция для всего проекта: хранилища (SM-2, попытки,
/// избранное) в этапах 2–4 A3-06 переезжают с ключей-написаний на
/// эти идентификаторы. Правило: `<уровень>:<en в нижнем регистре,
/// без внешних пробелов>`. Смена регистра или пробелов в en НЕ меняет
/// идентификатор; разные уровни дают разные идентификаторы одного слова.
String wordIdFor(int level, String en) {
  final String normalized = en.trim().toLowerCase();
  if (normalized.isEmpty) {
    throw ArgumentError.value(en, 'en', 'пустое английское слово');
  }
  return '$level:$normalized';
}

/// Смысл слова по ТЗ этапа 4 (schemaVersion 2): одно значение —
/// один контекст. На этапе 1 A3-06 модель подключается к схеме
/// контента, но рантайм её ещё не читает — миграция и экраны идут
/// следующими этапами A3-06.
class WordSense {
  /// Каноническое английское написание слова.
  final String en;

  /// Детерминированный идентификатор из [wordIdFor].
  final String id;

  /// Принимаемые варианты перевода, кроме основного (ru). Пустой
  /// список — принимается только основное значение.
  final List<String> acceptedAnswers;

  const WordSense({
    required this.en,
    required this.id,
    this.acceptedAnswers = const <String>[],
  });
}

class SprintWord {
  final String en;
  final String ru;

  /// Редкое слово: за верный ответ открывается сундук с наградой.
  final bool rare;

  /// Явный идентификатор слова (A3-06). Необязателен: если не задан,
  /// идентификатор вычисляется детерминированно [wordIdFor] от уровня.
  final String? id;

  const SprintWord(this.en, this.ru, {this.rare = false, this.id});

  /// Идентификатор слова в контексте уровня [level]: явный из контента
  /// или детерминированный по единой формуле.
  String idFor(int level) => id ?? wordIdFor(level, en);

  /// Смысл слова по схеме v2 (этап 4 ТЗ). На этапе 1 A3-06 не читается
  /// рантаймом — подготовка почвы для миграции хранилищ.
  WordSense sense(int level) => WordSense(en: en, id: idFor(level));
}

class VillageLevelWords {
  final int level; // 1..3
  final List<List<SprintWord>> sessions; // по 5 новых слов в каждой
  final List<SprintWord> checkWords; // 10 слов для финального чека

  const VillageLevelWords({
    required this.level,
    required this.sessions,
    required this.checkWords,
  });

  /// Все слова уровня — из них собираются варианты ответа.
  List<SprintWord> get allWords => <SprintWord>[for (final s in sessions) ...s];
}

class DialogReply {
  final String en;
  final String ru;
  final bool isCorrect;

  const DialogReply(this.en, this.ru, {this.isCorrect = false});
}

class DialogStep {
  final String npcEn;
  final String npcRu;
  final List<DialogReply> replies;

  const DialogStep({
    required this.npcEn,
    required this.npcRu,
    required this.replies,
  });
}

class VillageDialogQuest {
  final int level; // 1..3
  final String scene; // название сценки
  final String npcName;
  final IconData npcIcon;
  final int coins; // награда за первый полный разговор
  final int xp;
  final List<DialogStep> steps;

  const VillageDialogQuest({
    required this.level,
    required this.scene,
    required this.npcName,
    required this.npcIcon,
    required this.coins,
    required this.xp,
    required this.steps,
  });
}
