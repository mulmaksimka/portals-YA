/// Правила «Аркадного спринта» (этап 3 — игровая логика в чистых
/// классах). Класс не знает ни про Flutter, ни про Hive: экран только
/// рисует состояние и передаёт ответы с долей пройденного времени.
///
/// Механика (как в экране со шага 12):
/// — базовые очки за верный ответ: 10 + бонус за скорость (до 10,
///   чем раньше ответ — тем больше);
/// — серия верных ответов включает множитель: 5 подряд — ×2,
///   10 подряд — ×3;
/// — ошибка сбрасывает серию (очки за раунд при этом не отбираются);
/// — верный ответ на редкое слово открывает сундук: +50 монет,
///   на сессию сундук открывается один раз на слово;
/// — итоги: монеты = очки ÷ 2 + сундуки, опыт = очки ÷ 3;
/// — звёзды ставятся только в финальном чеке уровня: 60% точности —
///   1 звезда, 70% — 2, 90% точности и серия не меньше 10 — 3.
class SprintSession {
  SprintSession({required this.totalRounds, this.isCheck = false});

  /// Всего раундов в сессии.
  final int totalRounds;

  /// True — это финальный чек уровня (только он даёт звёзды).
  final bool isCheck;

  int score = 0;

  /// Текущая серия верных ответов.
  int combo = 0;

  /// Лучшая серия за сессию.
  int bestCombo = 0;

  /// Сколько раундов отвечено верно.
  int correctCount = 0;

  /// Монеты из сундуков.
  int chestCoins = 0;

  /// Легендарные слова, найденные в этой сессии.
  final List<String> legendaryFound = <String>[];

  int _wrongCount = 0;

  /// Множитель серии: 1, 2 или 3.
  int get multiplier => combo >= 10 ? 3 : (combo >= 5 ? 2 : 1);

  /// Сколько раундов уже сыграно.
  int get answeredRounds => correctCount + _wrongCount;

  /// Сессия доиграна до конца.
  bool get finished => answeredRounds >= totalRounds;

  /// Точность: доля верных ответов, 0 при пустой сессии.
  double get accuracy =>
      totalRounds == 0 ? 0 : correctCount / totalRounds;

  /// Монеты за сессию: половина очков плюс сундуки.
  int get earnedCoins => score ~/ 2 + chestCoins;

  /// Опыт за сессию: треть очков.
  int get earnedXp => score ~/ 3;

  /// Звёзды за чек уровня; вне чека — null.
  int? get stars {
    if (!isCheck) return null;
    if (accuracy >= 0.9 && bestCombo >= 10) return 3;
    if (accuracy >= 0.7) return 2;
    if (accuracy >= 0.6) return 1;
    return 0;
  }

  /// Обрабатывает ответ игрока. Для верного ответа [timeFraction] —
  /// доля пройденного времени полёта карточки: 0 — ответ сразу после
  /// вылета, 1 — карточка почти у края экрана.
  SprintRoundOutcome answer({
    required bool correct,
    double timeFraction = 0,
  }) {
    // Прод-инцидент 26.12.2026 («Invalid argument (correctAnswers): 12»):
    // сверх-ответ после конца сессии (гонка тапа и тайм-аута) больше не
    // увеличивает счётчики — correctCount не превысит totalRounds и
    // запись статистики на экране результата не упадёт. Очки за
    // сверх-ответ не начисляются.
    if (correctCount + _wrongCount >= totalRounds) {
      return SprintRoundOutcome(
        correct: correct,
        points: 0,
        multiplier: 1,
      );
    }
    if (!correct) {
      combo = 0;
      _wrongCount += 1;
      return const SprintRoundOutcome(
        correct: false,
        points: 0,
        multiplier: 1,
      );
    }
    combo += 1;
    if (combo > bestCombo) bestCombo = combo;
    correctCount += 1;
    final int speedBonus = (10 * (1 - timeFraction)).round();
    final int points = (10 + speedBonus) * multiplier;
    score += points;
    return SprintRoundOutcome(
      correct: true,
      points: points,
      multiplier: multiplier,
    );
  }

  /// Открывает сундук за редкое слово. Возвращает true, если сундук
  /// открыт впервые; повторный вызов с тем же словом ничего не даёт.
  bool openChest(String en) {
    if (legendaryFound.contains(en)) return false;
    legendaryFound.add(en);
    chestCoins += 50;
    return true;
  }
}

/// Результат одного раунда спринта — для звука и подписей на экране.
class SprintRoundOutcome {
  const SprintRoundOutcome({
    required this.correct,
    required this.points,
    required this.multiplier,
  });

  final bool correct;

  /// Очки, начисленные (или потерянные) за этот раунд.
  final int points;

  /// Множитель серии, который действовал на момент ответа.
  final int multiplier;
}
