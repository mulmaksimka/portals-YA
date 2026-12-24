/// Правила босс-файта: щиты, жизни и серии (ТЗ, этап 3 — игровая
/// логика в чистых классах). Класс не знает ни про Flutter, ни про
/// Hive: экран босса только рисует состояние и передаёт ответы.
///
/// Механика (по ТЗ, шаг 14):
/// — верный ответ сбивает щит;
/// — каждая серия из трёх верных ответов подряд сбивает сразу два щита;
///   бонус срабатывает на каждой новой серии, в том числе после ошибки
///   (раньше бонус срабатывал только один раз на значение серии за весь
///   бой — расхождение зафиксировано в DECISIONS.md, поведение выровнено
///   с ТЗ 24.12.2026);
/// — ошибка или опоздание стоят жизнь и сбрасывают серию;
/// — босс повержен, когда щиты кончились, а жизни ещё есть;
/// — очки: 50 за каждый сбитый щит.
class BossFight {
  BossFight({this.totalShields = 12, this.maxLives = 3}) {
    shields = totalShields;
    lives = maxLives;
  }

  final int totalShields;
  final int maxLives;

  /// Целые щиты босса.
  int shields = 0;

  /// Оставшиеся жизни игрока.
  int lives = 0;

  /// Текущая серия верных ответов.
  int combo = 0;

  /// Босс повержен: щиты кончились.
  bool get victory => shields <= 0;

  /// Бой окончен по любой причине: победа или конец жизней.
  bool get finished => victory || lives <= 0;

  /// Сколько щитов сбито — для очков и итогового экрана.
  int get defeatedShields {
    int defeated = totalShields - shields;
    if (defeated < 0) defeated = 0;
    if (defeated > totalShields) defeated = totalShields;
    return defeated;
  }

  /// Очки: 50 за каждый сбитый щит.
  int get score => defeatedShields * 50;

  /// Обрабатывает ответ игрока (верный или нет; опоздание = ошибка)
  /// и возвращает то, что нужно показать: сыграл ли бонус серии.
  BossRoundOutcome answer(bool correct) {
    if (correct) {
      combo += 1;
      shields -= 1;
      bool extra = false;
      if (combo % 3 == 0) {
        // Серия из трёх (в том числе новая после ошибки): сносим ещё один щит.
        shields -= 1;
        extra = true;
      }
      return BossRoundOutcome(
        correct: true,
        extraShield: extra,
        livesLost: 0,
      );
    }
    combo = 0;
    lives -= 1;
    return const BossRoundOutcome(
      correct: false,
      extraShield: false,
      livesLost: 1,
    );
  }
}

/// Результат одного раунда боя — для звука и подписей на экране.
class BossRoundOutcome {
  const BossRoundOutcome({
    required this.correct,
    required this.extraShield,
    required this.livesLost,
  });

  final bool correct;

  /// Сработал ли бонус «серия из трёх» — снести ещё один щит.
  final bool extraShield;

  /// Сколько жизней стоил раунд (0 или 1).
  final int livesLost;
}
