// Регрессионные тесты сборки тренировочных раундов (STABILIZATION-001, FIX-B01).
//
// REVIEW-005: прежняя генерация вариантов использовала цикл добора,
// который зависал навсегда, если уникальных переводов в пуле меньше
// optionCount (например, optionCount=100 при пуле уровня в 15 слов).
// Фикс заменяет цикл детерминированным сбором уникальных отвлекающих:
// недостающие варианты просто не добираются.

import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:portals/data/content/content_repository.dart';
import 'package:portals/data/content/village_models.dart';
import 'package:portals/features/worlds/village/training_data.dart';

late final List<VillageLevelWords> villageLevels;

void main() {
  setUpAll(() async {
    TestWidgetsFlutterBinding.ensureInitialized();
    villageLevels = (await loadVillageContent()).levels;
  });

  group('buildTrainingRounds', () {
    test('собирает стандартные раунды: без дубликатов, верный ответ внутри', () {
      final List<TrainingRound> rounds = buildTrainingRounds(
        pool: villageLevels[0].allWords,
        count: 5,
        optionCount: 4,
        random: Random(7),
      );

      expect(rounds.length, 5);
      for (final TrainingRound round in rounds) {
        expect(round.options.toSet().length, round.options.length);
        expect(round.options.length, 4);
        expect(round.correctIndex, inInclusiveRange(0, round.options.length - 1));
        expect(round.options[round.correctIndex], round.word.ru);
      }
    });

    test('FIX-B01/REVIEW-005: optionCount больше пула не приводит к зависанию', () {
      // Пул уровня — 15 уникальных переводов; optionCount=100 заведомо больше.
      final List<TrainingRound> rounds = buildTrainingRounds(
        pool: villageLevels[0].allWords,
        count: 3,
        optionCount: 100,
        random: Random(7),
      );

      expect(rounds.length, 3);
      for (final TrainingRound round in rounds) {
        expect(round.options.length, lessThanOrEqualTo(15));
        expect(round.options.contains(round.word.ru), isTrue);
        expect(round.options.toSet().length, round.options.length);
      }
    });

    test('FIX-B01: optionCount <= 1 — только правильный вариант, без RangeError', () {
      final List<TrainingRound> rounds = buildTrainingRounds(
        pool: villageLevels[0].allWords,
        count: 1,
        optionCount: 0,
        random: Random(2),
      );

      expect(rounds.length, 1);
      expect(rounds.first.options, <String>[rounds.first.word.ru]);
      expect(rounds.first.correctIndex, 0);
    });

    test('optionCount = 1: единственный вариант — правильный', () {
      final List<TrainingRound> rounds = buildTrainingRounds(
        pool: villageLevels[0].allWords,
        count: 2,
        optionCount: 1,
        random: Random(3),
      );
      for (final TrainingRound round in rounds) {
        expect(round.options, <String>[round.word.ru]);
        expect(round.correctIndex, 0);
      }
    });
  });

  group('buildScoutRounds', () {
    test('FIX-B01/REVIEW-005: малый optionPool не приводит к зависанию', () {
      final List<SprintWord> optionPool = villageLevels[0].allWords.sublist(0, 2);
      final List<TrainingRound> rounds = buildScoutRounds(
        dueWords: <String>[optionPool[0].en, optionPool[1].en],
        optionPool: optionPool,
        optionCount: 5,
        random: Random(5),
      );

      expect(rounds.length, 2);
      for (final TrainingRound round in rounds) {
        expect(round.options.length, 2);
        expect(round.options[round.correctIndex], round.word.ru);
      }
    });

    test('FIX-B01: дубликаты переводов в пуле отфильтровываются', () {
      final List<SprintWord> optionPool = <SprintWord>[
        const SprintWord('cat', 'кот'),
        const SprintWord('dog', 'собака'),
        const SprintWord('cow', 'кот'),
      ];
      final List<TrainingRound> rounds = buildScoutRounds(
        dueWords: <String>['cat'],
        optionPool: optionPool,
        optionCount: 3,
        random: Random(9),
      );

      expect(rounds.length, 1);
      expect(rounds.first.options.toSet().length, rounds.first.options.length);
      expect(rounds.first.options.length, 2);
      expect(rounds.first.options.contains('кот'), isTrue);
    });

    test('слова вне пула пропускаются', () {
      final List<SprintWord> optionPool = villageLevels[0].allWords.sublist(0, 3);
      final List<TrainingRound> rounds = buildScoutRounds(
        dueWords: <String>['unknown_word'],
        optionPool: optionPool,
        optionCount: 4,
        random: Random(5),
      );
      expect(rounds, isEmpty);
    });
  });

  group('buildMixedRounds', () {
    test('FIX-B01/REVIEW-005: optionCount больше всех уровней не приводит к зависанию', () {
      // Весь словарь Деревни — 45 уникальных переводов; optionCount=100 больше.
      final List<TrainingRound> rounds = buildMixedRounds(
        pool: <SprintWord>[
          for (final VillageLevelWords data in villageLevels) ...data.allWords,
        ],
        count: 2,
        optionCount: 100,
        random: Random(11),
      );

      expect(rounds.length, 2);
      for (final TrainingRound round in rounds) {
        expect(round.options.length, lessThanOrEqualTo(45));
        expect(round.options.contains(round.word.ru), isTrue);
        expect(round.options.toSet().length, round.options.length);
      }
    });
  });

  group('isTrainingChoiceCorrect', () {
    test('верный и неверный выбор распознаются', () {
      final List<TrainingRound> rounds = buildTrainingRounds(
        pool: villageLevels[0].allWords,
        count: 1,
        optionCount: 4,
        random: Random(7),
      );
      final TrainingRound round = rounds.single;
      final int correct = round.correctIndex;
      final int wrong = (correct + 1) % round.options.length;

      expect(
        isTrainingChoiceCorrect(
          options: round.options,
          correctIndex: correct,
          selectedIndex: correct,
        ),
        isTrue,
      );
      expect(
        isTrainingChoiceCorrect(
          options: round.options,
          correctIndex: correct,
          selectedIndex: wrong,
        ),
        isFalse,
      );
    });

    test('индексы вне диапазона отвечают false и не бросают исключение', () {
      final List<TrainingRound> rounds = buildTrainingRounds(
        pool: villageLevels[0].allWords,
        count: 1,
        optionCount: 4,
        random: Random(7),
      );
      final TrainingRound round = rounds.single;

      // Выбор ещё не сделан (до ответа) и время истекло (timeUp).
      expect(
        isTrainingChoiceCorrect(
          options: round.options,
          correctIndex: round.correctIndex,
          selectedIndex: -1,
        ),
        isFalse,
      );
      // Повреждённая/устаревшая разметка раунда не ломает экран.
      expect(
        isTrainingChoiceCorrect(
          options: round.options,
          correctIndex: -1,
          selectedIndex: 0,
        ),
        isFalse,
      );
    });
  });
}
