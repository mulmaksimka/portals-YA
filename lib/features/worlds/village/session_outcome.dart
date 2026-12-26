/// Итог одной сессии «Аркадного спринта».
///
/// Вся статистика раунда пишется в лог, чтобы экран результата мог
/// показать и новые слова, и повторы, и что с ними вышло.
library;

class RoundLog {
  final String en;
  final String ru;

  /// Слово встретилось впервые (новое) или уже повторялось.
  final bool isNew;

  final bool correct;

  /// Идентификатор слова (A3-06 этап 3): wordId уровня из контента.
  /// Может отсутствовать у раундов без уровня из контента — тогда
  /// экран результата выводит слово в повторение по формуле от
  /// уровня сессии (wordIdFor(outcome.level, en)).
  final String? wordId;

  const RoundLog({
    required this.en,
    required this.ru,
    required this.isNew,
    required this.correct,
    this.wordId,
  });
}

class SessionOutcome {
  final int level; // 1..3
  final int session; // 1..3; для чека — 4
  final bool isCheck;

  final int score;

  /// Личный рекорд ДО этого запуска (0 — был не задан).
  final int previousBest;

  final int correctCount;
  final int totalCount;
  final int bestCombo;

  final int coins;
  final int xp;

  /// Звёзды за уровень. Отличное от null только для чека.
  final int? stars;

  final List<RoundLog> rounds;

  const SessionOutcome({
    required this.level,
    required this.session,
    required this.isCheck,
    required this.score,
    required this.previousBest,
    required this.correctCount,
    required this.totalCount,
    required this.bestCombo,
    required this.coins,
    required this.xp,
    required this.stars,
    required this.rounds,
  });
}
