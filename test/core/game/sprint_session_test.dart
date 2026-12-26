import 'package:flutter_test/flutter_test.dart';

import 'package:portals/core/game/sprint_session.dart';

void main() {
  group('SprintSession — серии и множитель', () {
    test('Новая сессия: серия 0, множитель 1, не закончена', () {
      final SprintSession s = SprintSession(totalRounds: 8);
      expect(s.score, 0);
      expect(s.combo, 0);
      expect(s.multiplier, 1);
      expect(s.finished, isFalse);
    });

    test('Серия из 5 включает множитель ×2, из 10 — ×3', () {
      final SprintSession s = SprintSession(totalRounds: 12);
      for (int i = 0; i < 4; i++) {
        s.answer(correct: true);
      }
      expect(s.multiplier, 1);
      s.answer(correct: true);
      expect(s.multiplier, 2);
      for (int i = 0; i < 5; i++) {
        s.answer(correct: true);
      }
      expect(s.multiplier, 3);
    });

    test('Ошибка сбрасывает серию, но не очки', () {
      final SprintSession s = SprintSession(totalRounds: 3);
      s.answer(correct: true, timeFraction: 0);
      final int before = s.score;
      s.answer(correct: false);
      expect(s.combo, 0);
      expect(s.score, before);
      expect(s.multiplier, 1);
    });

    test('bestCombo держит максимум серии', () {
      final SprintSession s = SprintSession(totalRounds: 4);
      s.answer(correct: true);
      s.answer(correct: true);
      s.answer(correct: false);
      s.answer(correct: true);
      expect(s.bestCombo, 2);
    });
  });

  group('SprintSession — очки', () {
    test('Мгновенный ответ: (10 + 10) × 1 = 20', () {
      final SprintSession s = SprintSession(totalRounds: 1);
      final SprintRoundOutcome r =
          s.answer(correct: true, timeFraction: 0);
      expect(r.points, 20);
      expect(s.score, 20);
    });

    test('Ответ в самом конце полёта: только базовые 10', () {
      final SprintSession s = SprintSession(totalRounds: 1);
      final SprintRoundOutcome r =
          s.answer(correct: true, timeFraction: 1);
      expect(r.points, 10);
    });

    test('Множитель ×2 удваивает базу и бонус', () {
      final SprintSession s = SprintSession(totalRounds: 6);
      for (int i = 0; i < 4; i++) {
        s.answer(correct: true, timeFraction: 0.5);
      }
      // 4 раунда по (10 + 5) × 1 = 60.
      expect(s.score, 60);
      // Пятый раунд: (10 + 5) × 2 = 30, всего 90.
      final SprintRoundOutcome r =
          s.answer(correct: true, timeFraction: 0.5);
      expect(r.points, 30);
      expect(r.multiplier, 2);
      expect(s.score, 90);
    });
  });

  group('SprintSession — сундуки', () {
    test('Сундук даёт 50 монет и открывается один раз на слово', () {
      final SprintSession s = SprintSession(totalRounds: 2);
      expect(s.openChest('artifact'), isTrue);
      expect(s.chestCoins, 50);
      expect(s.openChest('artifact'), isFalse);
      expect(s.chestCoins, 50);
      expect(s.openChest('relic'), isTrue);
      expect(s.chestCoins, 100);
      expect(s.legendaryFound, <String>['artifact', 'relic']);
    });
  });

  group('SprintSession — итоги', () {
    test('Монеты: очки ÷ 2 плюс сундуки; опыт: очки ÷ 3', () {
      final SprintSession s = SprintSession(totalRounds: 10);
      for (int i = 0; i < 5; i++) {
        s.answer(correct: true, timeFraction: 0);
      }
      // Пятый ответ уже с множителем ×2: 4×20 + 40 = 120 очков
      // → 60 монет, 40 опыта.
      expect(s.score, 120);
      expect(s.earnedCoins, 60);
      expect(s.earnedXp, 40);
      s.openChest('relic');
      expect(s.earnedCoins, 110);
    });

    test('Сверх-ответ после конца сессии игнорируется (прод-инцидент)', () {
      final SprintSession s = SprintSession(totalRounds: 3);
      for (int i = 0; i < 3; i++) {
        s.answer(correct: true);
      }
      final int score = s.score;
      final int correct = s.correctCount;
      final SprintRoundOutcome extra = s.answer(correct: true);
      expect(s.correctCount, correct);
      expect(s.score, score);
      expect(extra.points, 0);
      s.answer(correct: false);
      expect(s.correctCount, correct);
      expect(s.finished, isTrue);
    });

    test('finished наступает после всех раундов', () {
      final SprintSession s = SprintSession(totalRounds: 3);
      s.answer(correct: true);
      expect(s.finished, isFalse);
      s.answer(correct: false);
      expect(s.finished, isFalse);
      s.answer(correct: true);
      expect(s.finished, isTrue);
    });
  });

  group('SprintSession — звёзды чека', () {
    test('Вне чека звёзд нет', () {
      final SprintSession s = SprintSession(totalRounds: 10);
      expect(s.stars, isNull);
    });

    test('60% — 1 звезда, 70% — 2, 90% и серия ≥10 — 3', () {
      final SprintSession s6 = SprintSession(totalRounds: 10, isCheck: true);
      for (int i = 0; i < 6; i++) {
        s6.answer(correct: true);
      }
      for (int i = 0; i < 4; i++) {
        s6.answer(correct: false);
      }
      expect(s6.stars, 1);

      final SprintSession s7 = SprintSession(totalRounds: 10, isCheck: true);
      for (int i = 0; i < 7; i++) {
        s7.answer(correct: true);
      }
      for (int i = 0; i < 3; i++) {
        s7.answer(correct: false);
      }
      expect(s7.stars, 2);

      final SprintSession s10 = SprintSession(totalRounds: 10, isCheck: true);
      for (int i = 0; i < 10; i++) {
        s10.answer(correct: true);
      }
      expect(s10.stars, 3);

      // 90% точности, но серия собьётся — только 2 звезды.
      final SprintSession s9 = SprintSession(totalRounds: 10, isCheck: true);
      for (int i = 0; i < 5; i++) {
        s9.answer(correct: true);
      }
      s9.answer(correct: false);
      for (int i = 0; i < 4; i++) {
        s9.answer(correct: true);
      }
      expect(s9.accuracy, closeTo(0.9, 0.0001));
      expect(s9.bestCombo, 5);
      expect(s9.stars, 2);
    });

    test('Меньше 60% точности — 0 звёзд', () {
      final SprintSession s = SprintSession(totalRounds: 10, isCheck: true);
      for (int i = 0; i < 5; i++) {
        s.answer(correct: true);
      }
      for (int i = 0; i < 5; i++) {
        s.answer(correct: false);
      }
      expect(s.stars, 0);
    });
  });
}
