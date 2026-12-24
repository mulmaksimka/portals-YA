import 'package:flutter_test/flutter_test.dart';
import 'package:portals/core/game/boss_fight.dart';

/// Юнит-тесты чистой игровой логики босс-файта (этап 3): без Flutter,
/// без Hive — только правила щитов, жизней и серий.
void main() {
  test('Начало боя: 12 щитов, 3 жизни, бой не окончен', () {
    final BossFight fight = BossFight();
    expect(fight.shields, 12);
    expect(fight.lives, 3);
    expect(fight.finished, isFalse);
    expect(fight.victory, isFalse);
    expect(fight.score, 0);
  });

  test('Верные ответы сбивают щиты, третий подряд — сразу два', () {
    final BossFight fight = BossFight();
    expect(fight.answer(true).extraShield, isFalse);
    expect(fight.shields, 11);
    expect(fight.answer(true).extraShield, isFalse);
    expect(fight.shields, 10);
    final BossRoundOutcome third = fight.answer(true);
    expect(third.extraShield, isTrue);
    // 12 - 3 обычных щита - 1 бонусный = 8.
    expect(fight.shields, 8);
    // Четвёртый верный — снова обычный щит.
    expect(fight.answer(true).extraShield, isFalse);
    expect(fight.shields, 7);
  });

  test('Ошибка сбрасывает серию и стоит жизнь', () {
    final BossFight fight = BossFight();
    fight.answer(true);
    fight.answer(true);
    final BossRoundOutcome miss = fight.answer(false);
    expect(miss.correct, isFalse);
    expect(miss.livesLost, 1);
    expect(fight.lives, 2);
    expect(fight.combo, 0);
    expect(fight.shields, 10);
  });

  test('Бонус серии срабатывает на каждой новой серии из трёх', () {
    final BossFight fight = BossFight();
    // Серия 1–3: бонус на третьем.
    fight.answer(true);
    fight.answer(true);
    expect(fight.answer(true).extraShield, isTrue);
    // Ошибка сбрасывает серию.
    fight.answer(false);
    // Новая серия 1–3: бонус снова срабатывает на третьем ответе.
    fight.answer(true);
    fight.answer(true);
    expect(fight.answer(true).extraShield, isTrue);
    // Щиты: 12 - 3 - 1 (первая серия) - 1 (ошибка) - 3 - 1 (вторая серия) = 4.
    expect(fight.shields, 4);
  });

  test('Девять верных ответов подряд побеждают босса', () {
    final BossFight fight = BossFight();
    for (int i = 0; i < 9; i++) {
      fight.answer(true);
    }
    // 9 обычных щитов + 3 бонусных = 12 сбитых.
    expect(fight.shields, 0);
    expect(fight.victory, isTrue);
    expect(fight.finished, isTrue);
    expect(fight.lives, 3);
    expect(fight.score, 12 * 50);
  });

  test('Три ошибки — жизни кончились, босс устоял', () {
    final BossFight fight = BossFight();
    fight.answer(false);
    fight.answer(false);
    expect(fight.finished, isFalse);
    fight.answer(false);
    expect(fight.lives, 0);
    expect(fight.victory, isFalse);
    expect(fight.finished, isTrue);
    expect(fight.score, 0);
  });

  test('Бой не «воскресает»: ответ после победы не нужен', () {
    final BossFight fight = BossFight();
    for (int i = 0; i < 9; i++) {
      fight.answer(true);
    }
    expect(fight.finished, isTrue);
    // Экран обязан проверять finished перед ответом; класс не ломается,
    // но и щиты ниже нуля не уходит по правилам defeatedShields.
    fight.answer(true);
    expect(fight.defeatedShields, 12);
    expect(fight.score, 12 * 50);
  });
}
