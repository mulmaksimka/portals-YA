/// Планировщик интервального повторения (файл №12 патча второго
/// асистента; ТЗ 2.0 — учебное игровое ядро, SM-2 сохраняется).
///
/// Интегрирован под фактическое состояние проекта:
/// — дни — int-индексы UTC-дня через [CalendarPolicy.reviewDay], как и
///   вся временная политика проекта (строковые даты YYYY-MM-DD из
///   патча заменены: патч-класс GameDays №10 суперседирован
///   CalendarPolicy, решение владельца от 24.12.2026);
/// — ключи хранения — только из [ProfileKeys];
/// — очередь повторений живёт в хранилище профиля через
///   [ProfileStore.enqueueForReview] / [removeFromReviewQueue];
/// — планировщик не зависит от Hive: загрузку и сохранение выполняет
///   вызывающий код через ProfileStore.

library;

import '../storage/profile_keys.dart';
import '../storage/profile_store.dart';
import '../time/calendar_policy.dart';

/// Оценка ответа при повторении.
///
/// 0–2 — слово не вспомнено;
/// 3–5 — слово вспомнено с разной степенью уверенности.
enum ReviewRating {
  again(0),
  hard(3),
  good(4),
  easy(5);

  const ReviewRating(this.quality);

  final int quality;
}

/// Состояние интервального повторения для одного слова.
class ReviewCard {
  const ReviewCard({
    required this.wordId,
    required this.repetitions,
    required this.intervalDays,
    required this.easeFactor,
    required this.due,
    this.lastReviewed,
  });

  final String wordId;
  final int repetitions;
  final int intervalDays;
  final double easeFactor;

  /// Срок повторения: индекс UTC-дня (CalendarPolicy.reviewDay).
  final int due;

  /// Индекс UTC-дня последнего повторения; null — не повторялось.
  final int? lastReviewed;

  bool get isNew => repetitions == 0;

  /// Сериализует состояние в примитивы, совместимые с Hive.
  Map<String, Object?> toMap() => <String, Object?>{
        'wordId': wordId,
        'repetitions': repetitions,
        'intervalDays': intervalDays,
        'easeFactor': easeFactor,
        'due': due,
        'lastReviewed': lastReviewed,
      };

  /// Безопасно читает состояние из Map.
  ///
  /// Возвращает null, если данные повреждены или имеют неизвестный формат.
  static ReviewCard? fromMap(Object? value) {
    if (value is! Map) return null;

    final Object? rawId = value['wordId'];
    final Object? rawRepetitions = value['repetitions'];
    final Object? rawInterval = value['intervalDays'];
    final Object? rawEase = value['easeFactor'];
    final Object? rawDue = value['due'];
    final Object? rawLastReviewed = value['lastReviewed'];

    if (rawId is! String ||
        rawRepetitions is! num ||
        rawInterval is! num ||
        rawEase is! num ||
        rawDue is! num) {
      return null;
    }

    if (rawId.trim().isEmpty) {
      return null;
    }

    final int repetitions = rawRepetitions.toInt();
    final int intervalDays = rawInterval.toInt();
    final double easeFactor = rawEase.toDouble();

    if (repetitions < 0 ||
        intervalDays < 0 ||
        !easeFactor.isFinite ||
        easeFactor < 1.3) {
      return null;
    }

    final int? lastReviewed = rawLastReviewed is int ? rawLastReviewed : null;

    return ReviewCard(
      wordId: rawId,
      repetitions: repetitions,
      intervalDays: intervalDays,
      easeFactor: easeFactor,
      due: rawDue.toInt(),
      lastReviewed: lastReviewed,
    );
  }
}

/// Обновляет интервалы повторения и управляет очередью.
///
/// Карточки хранятся в хранилище профиля как Map:
/// `reviewCards: { wordId: ReviewCard.toMap() }`.
class ReviewScheduler {
  ReviewScheduler(this._profileStore);

  final ProfileStore _profileStore;

  /// Возвращает все корректные карточки.
  Map<String, ReviewCard> get cards {
    final Object? raw = _profileStore.rawValue(ProfileKeys.reviewCards);
    if (raw is! Map) return <String, ReviewCard>{};
    final Map<String, ReviewCard> result = <String, ReviewCard>{};
    for (final MapEntry<Object?, Object?> entry in raw.entries) {
      final ReviewCard? card = ReviewCard.fromMap(entry.value);
      if (card != null && entry.key == card.wordId) {
        result[card.wordId] = card;
      }
    }
    return result;
  }

  /// Карточки, срок которых наступил к указанному дню.
  List<ReviewCard> dueCards({DateTime? at}) {
    final int today = CalendarPolicy.reviewDay(at);
    return cards.values
        .where((ReviewCard card) => card.due <= today)
        .toList(growable: false)
          ..sort((ReviewCard a, ReviewCard b) => a.due.compareTo(b.due));
  }

  /// Создаёт карточку для нового слова, если её ещё нет.
  Future<ReviewCard> addWord(
    String wordId, {
    DateTime? at,
  }) async {
    final String id = wordId.trim();
    if (id.isEmpty) {
      throw ArgumentError.value(wordId, 'wordId', 'Не может быть пустым');
    }

    final ReviewCard? existing = cards[id];
    if (existing != null) return existing;

    final int today = CalendarPolicy.reviewDay(at);
    final ReviewCard card = ReviewCard(
      wordId: id,
      repetitions: 0,
      intervalDays: 0,
      easeFactor: 2.5,
      due: today,
    );

    final Map<String, ReviewCard> updated = cards..[id] = card;
    await _save(updated);
    await _profileStore.enqueueForReview(<String>[id]);
    return card;
  }

  /// Записывает результат повторения.
  Future<ReviewCard> review(
    String wordId,
    ReviewRating rating, {
    DateTime? at,
  }) async {
    final String id = wordId.trim();
    final Map<String, ReviewCard> updated = cards;
    final ReviewCard current = updated[id] ?? await addWord(id, at: at);
    final int today = CalendarPolicy.reviewDay(at);

    // Защита от двойного отправления одного ответа в тот же день.
    if (current.lastReviewed == today) {
      return current;
    }

    final int quality = rating.quality;
    final double nextEase = _nextEaseFactor(current.easeFactor, quality);

    final int nextRepetitions;
    final int nextInterval;
    if (quality < 3) {
      nextRepetitions = 0;
      nextInterval = 1;
    } else {
      nextRepetitions = current.repetitions + 1;
      if (nextRepetitions == 1) {
        nextInterval = 1;
      } else if (nextRepetitions == 2) {
        nextInterval = 6;
      } else {
        nextInterval = (current.intervalDays * nextEase)
            .round()
            .clamp(1, 3650)
            .toInt();
      }
    }

    final ReviewCard next = ReviewCard(
      wordId: id,
      repetitions: nextRepetitions,
      intervalDays: nextInterval,
      easeFactor: nextEase,
      due: today + nextInterval,
      lastReviewed: today,
    );

    updated[id] = next;
    await _save(updated);

    // Слова с неудачным ответом оставляем в очереди.
    // Успешно вспомненное слово убираем до следующего срока.
    if (quality < 3) {
      await _profileStore.enqueueForReview(<String>[id]);
    } else {
      await _profileStore.removeFromReviewQueue(id);
    }

    return next;
  }

  /// Удаляет карточку повторения.
  Future<void> removeWord(String wordId) async {
    final Map<String, ReviewCard> updated = cards..remove(wordId);
    await _save(updated);
    await _profileStore.removeFromReviewQueue(wordId);
  }

  Future<void> _save(Map<String, ReviewCard> value) async {
    await _profileStore.setRawValue(
      ProfileKeys.reviewCards,
      <String, Map<String, Object?>>{
        for (final MapEntry<String, ReviewCard> entry in value.entries)
          entry.key: entry.value.toMap(),
      },
    );
  }

  double _nextEaseFactor(double current, int quality) {
    final double delta =
        0.1 - (5 - quality) * (0.08 + (5 - quality) * 0.02);
    return (current + delta).clamp(1.3, 3.0).toDouble();
  }
}
