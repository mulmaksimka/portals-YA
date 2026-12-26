/// Валидатор учебного контента (audit A3-07).
///
/// Проверяет структуру JSON-представлений контента
/// (assets/data/*.json). Функции не полагаются на Flutter API:
/// единственный локальный импорт — village_models.dart, откуда
/// берётся детерминированная функция wordIdFor (A3-06); она чистая,
/// хотя библиотека целиком тянет IconData для диалоговых квестов. Каждый метод
/// возвращает список человекочитаемых ошибок; пустой список — контент
/// валиден. Инварианты отражают текущую схему контента Деревни (мир A1):
/// 3 уровня по 3 сессии × 5 слов + чек из 10, ровно одно редкое слово
/// на уровень, ровно одна верная реплика на шаг диалога.
library;

import 'village_models.dart';

List<String> validateVillageWordsJson(Map<String, Object?> data) {
  final errors = <String>[];

  final levelsRaw = data['levels'];
  if (levelsRaw is! List || levelsRaw.isEmpty) {
    return <String>['words.levels: ожидается непустой список уровней'];
  }

  final allEn = <String>{};
  final allIds = <String>{};
  final seenLevels = <int>{};

  for (final levelRaw in levelsRaw) {
    final levelMap =
        levelRaw is Map<String, Object?> ? levelRaw : null;
    if (levelMap == null) {
      errors.add('words.levels: элемент уровня должен быть объектом');
      continue;
    }
    final level = levelMap['level'];
    if (level is! int || level < 1) {
      errors.add('words.levels: поле level должно быть целым числом >= 1');
      continue;
    }
    if (!seenLevels.add(level)) {
      errors.add('words.levels: дубликат уровня $level');
    }

    final sessionsRaw = levelMap['sessions'];
    final sessions = sessionsRaw is List ? sessionsRaw : null;
    if (sessions == null || sessions.length != 3) {
      errors.add('words.level $level.sessions: ожидается ровно 3 сессии по 5 слов');
      continue;
    }

    var rareCount = 0;
    final levelEn = <String>{};
    final levelEnNormalized = <String>{};
    for (var i = 0; i < sessions.length; i++) {
      final sessionRaw = sessions[i];
      final words = sessionRaw is List ? sessionRaw : null;
      if (words == null || words.length != 5) {
        errors.add('words.level $level.session $i: ожидается ровно 5 слов');
        continue;
      }
      for (var j = 0; j < words.length; j++) {
        final wordRaw = words[j];
        final w =
            wordRaw is Map<String, Object?> ? wordRaw : null;
        if (w == null) {
          errors.add('words.level $level.session $i.word $j: должен быть объектом');
          continue;
        }
        final en = w['en'];
        final ru = w['ru'];
        if (en is! String || en.trim().isEmpty) {
          errors.add('words.level $level.session $i.word $j: поле en пустое');
        }
        if (ru is! String || ru.trim().isEmpty) {
          errors.add('words.level $level.session $i.word $j: поле ru пустое');
        }
        final rare = w['rare'];
        if (rare != null && rare is! bool) {
          errors.add('words.level $level.session $i.word $j: поле rare должно быть bool');
        }
        if (rare == true) rareCount++;
        if (en is String && en.trim().isNotEmpty) {
          if (!levelEn.add(en)) {
            errors.add('words.level $level: дубликат слова "$en" в сессиях');
          }
          final normalized = en.trim().toLowerCase();
          if (!levelEnNormalized.add(normalized)) {
            errors.add(
              'words.level $level: нормализованное слово "$normalized" повторяется — разным словам требуются разные идентификаторы',
            );
          }
          allEn.add(en);
        }
        // A3-06 этап 1: идентификатор слова, если задан в контенте,
        // обязан совпадать с детерминированной формулой — иначе
        // хранилища этапа 2 разойдутся с контентом.
        final rawId = w['id'];
        if (rawId != null) {
          if (rawId is! String || rawId.trim().isEmpty) {
            errors.add(
              'words.level $level.session $i.word $j: поле id должно быть непустой строкой',
            );
          } else if (en is String && en.trim().isNotEmpty) {
            final expected = wordIdFor(level, en);
            if (rawId != expected) {
              errors.add(
                'words.level $level.session $i.word $j: id "$rawId" не совпадает с детерминированным "$expected" (wordIdFor)',
              );
            }
            if (!allIds.add(rawId)) {
              errors.add('words.level $level: дубликат id "$rawId"');
            }
          }
        }
      }
    }
    if (rareCount != 1) {
      errors.add(
        'words.level $level: ожидается ровно одно редкое слово (rare), найдено $rareCount',
      );
    }

    final checkRaw = levelMap['checkWords'];
    final check = checkRaw is List ? checkRaw : null;
    if (check == null || check.length != 10) {
      errors.add('words.level $level.checkWords: ожидается ровно 10 слов');
    } else {
      for (var j = 0; j < check.length; j++) {
        final wordRaw = check[j];
        final w =
            wordRaw is Map<String, Object?> ? wordRaw : null;
        final en = w?['en'];
        if (en is! String || en.trim().isEmpty) {
          errors.add('words.level $level.checkWords[$j]: поле en пустое');
          continue;
        }
        // A3-06 этап 1: чек-слово наследует идентификатор из сессий;
        // расхождение id между сессией и чек-списком недопустимо.
        final checkRawId = w?['id'];
        if (checkRawId != null && checkRawId != wordIdFor(level, en)) {
          errors.add(
            'words.level $level.checkWords[$j]: id "$checkRawId" не совпадает с детерминированным "${wordIdFor(level, en)}" (wordIdFor)',
          );
        }
        if (!levelEn.contains(en)) {
          errors.add(
            'words.level $level.checkWords[$j]: слово "$en" отсутствует в сессиях уровня',
          );
        }
      }
    }
  }

  final topicsRaw = data['topics'];
  final topics = topicsRaw is Map ? topicsRaw : null;
  if (topics == null || topics.isEmpty) {
    errors.add('words.topics: ожидается непустой словарь тем');
  } else {
    final themes = <String>{};
    topics.forEach((key, value) {
      if (key is! String || key.trim().isEmpty) {
        errors.add('words.topics: пустой ключ');
        return;
      }
      if (value is! String || value.trim().isEmpty) {
        errors.add('words.topics: значение для "$key" пустое');
        return;
      }
      if (allEn.isNotEmpty && !allEn.contains(key)) {
        errors.add('words.topics: ключ "$key" не найден среди слов уровней');
      }
      themes.add(value);
    });

    final orderRaw = data['topicsOrder'];
    final order = orderRaw is List ? orderRaw : null;
    if (order == null || order.isEmpty) {
      errors.add('words.topicsOrder: ожидается непустой список');
    } else {
      final ordered = <String>{};
      for (final theme in order) {
        if (theme is! String || theme.trim().isEmpty) {
          errors.add('words.topicsOrder: пустой элемент');
          continue;
        }
        ordered.add(theme);
        if (!themes.contains(theme)) {
          errors.add('words.topicsOrder: тема "$theme" не из words.topics');
        }
      }
      for (final theme in themes) {
        if (!ordered.contains(theme)) {
          errors.add('words.topicsOrder: тема "$theme" не представлена в порядке');
        }
      }
    }
  }

  return errors;
}

List<String> validateVillageDialogsJson(
  Map<String, Object?> data, {
  Set<String>? allowedIcons,
  Set<int>? allowedLevels,
}) {
  final errors = <String>[];

  final questsRaw = data['quests'];
  if (questsRaw is! List || questsRaw.isEmpty) {
    return <String>['dialogs.quests: ожидается непустой список квестов'];
  }

  for (final questRaw in questsRaw) {
    final quest =
        questRaw is Map<String, Object?> ? questRaw : null;
    final level = quest?['level'];
    if (level is! int || level < 1) {
      errors.add('dialogs.quests: поле level должно быть целым числом >= 1');
      continue;
    }
    if (allowedLevels != null && !allowedLevels.contains(level)) {
      errors.add(
        'dialogs.quests: квест уровня $level не соответствует уровням словаря',
      );
    }
    final prefix = 'dialogs.quest.level $level';

    _requireNonEmpty(quest?['scene'], '$prefix.scene', errors);
    _requireNonEmpty(quest?['npcName'], '$prefix.npcName', errors);

    final icon = quest?['npcIcon'];
    if (icon is! String || icon.trim().isEmpty) {
      errors.add('$prefix.npcIcon: ожидается непустой строковый ключ иконки');
    } else if (allowedIcons != null && !allowedIcons.contains(icon)) {
      errors.add('$prefix.npcIcon: "$icon" отсутствует в белом списке иконок');
    }

    final coins = quest?['coins'];
    if (coins is! int || coins < 0) {
      errors.add('$prefix.coins: ожидается целое число >= 0');
    }
    final xp = quest?['xp'];
    if (xp is! int || xp < 0) {
      errors.add('$prefix.xp: ожидается целое число >= 0');
    }

    final stepsRaw = quest?['steps'];
    final steps = stepsRaw is List ? stepsRaw : null;
    if (steps == null || steps.isEmpty) {
      errors.add('$prefix.steps: ожидается непустой список шагов');
      continue;
    }
    for (var i = 0; i < steps.length; i++) {
      final stepRaw = steps[i];
      final step =
          stepRaw is Map<String, Object?> ? stepRaw : null;
      if (step == null) {
        errors.add('$prefix.steps[$i]: шаг должен быть объектом');
        continue;
      }
      _requireNonEmpty(step['npcEn'], '$prefix.steps[$i].npcEn', errors);
      _requireNonEmpty(step['npcRu'], '$prefix.steps[$i].npcRu', errors);

      final repliesRaw = step['replies'];
      final replies = repliesRaw is List ? repliesRaw : null;
      if (replies == null || replies.isEmpty) {
        errors.add('$prefix.steps[$i].replies: ожидается непустой список реплик');
        continue;
      }
      var correctCount = 0;
      for (var j = 0; j < replies.length; j++) {
        final replyRaw = replies[j];
        final reply =
            replyRaw is Map<String, Object?> ? replyRaw : null;
        if (reply == null) {
          errors.add('$prefix.steps[$i].replies[$j]: реплика должна быть объектом');
          continue;
        }
        _requireNonEmpty(
            reply['en'], '$prefix.steps[$i].replies[$j].en', errors);
        _requireNonEmpty(
            reply['ru'], '$prefix.steps[$i].replies[$j].ru', errors);
        final isCorrect = reply['isCorrect'];
        if (isCorrect != null && isCorrect is! bool) {
          errors.add(
            '$prefix.steps[$i].replies[$j]: поле isCorrect должно быть bool',
          );
        }
        if (isCorrect == true) correctCount++;
      }
      if (correctCount != 1) {
        errors.add(
          '$prefix.steps[$i]: ожидается ровно одна верная реплика, найдено $correctCount',
        );
      }
    }
  }

  return errors;
}

void _requireNonEmpty(Object? value, String name, List<String> errors) {
  if (value is! String || value.trim().isEmpty) {
    errors.add('$name: ожидается непустая строка');
  }
}
