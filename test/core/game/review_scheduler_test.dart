import 'package:flutter_test/flutter_test.dart';
import 'package:portals/core/game/review_scheduler.dart';
import 'package:portals/core/storage/in_memory_profile_store.dart';
import 'package:portals/core/storage/profile_keys.dart';
import 'package:portals/core/time/calendar_policy.dart';

void main() {
  final DateTime at = DateTime.utc(2026, 12, 24, 12);
  final int today = CalendarPolicy.reviewDay(at);

  late InMemoryProfileStore store;
  late ReviewScheduler scheduler;

  setUp(() {
    store = InMemoryProfileStore();
    scheduler = ReviewScheduler(store);
  });

  List<String> queue() =>
      (store.rawValue(ProfileKeys.reviewQueue) as List? ?? <String>[])
          .cast<String>();

  test('addWord создаёт карточку с нулевыми повторениями и ставит в очередь',
      () async {
    final ReviewCard card = await scheduler.addWord('apple', at: at);

    expect(card.isNew, isTrue);
    expect(card.wordId, 'apple');
    expect(card.repetitions, 0);
    expect(card.easeFactor, 2.5);
    expect(card.due, today);

    expect(scheduler.cards.containsKey('apple'), isTrue);
    expect(queue(), contains('apple'));
  });

  test('addWord не дублирует существующую карточку', () async {
    final ReviewCard first = await scheduler.addWord('apple', at: at);
    final ReviewCard second = await scheduler.addWord('apple', at: at);

    expect(second.repetitions, first.repetitions);
    expect(second.due, first.due);
    expect(second.easeFactor, first.easeFactor);
    expect(scheduler.cards.length, 1);
    expect(queue().where((String w) => w == 'apple').length, 1);
  });

  test('addWord на пустой строке бросает ArgumentError', () async {
    await expectLater(
      scheduler.addWord('   ', at: at),
      throwsArgumentError,
    );
  });

  test('review с easy: первое повторение — интервал 1 день', () async {
    await scheduler.addWord('apple', at: at);
    final ReviewCard card =
        await scheduler.review('apple', ReviewRating.easy, at: at);

    expect(card.repetitions, 1);
    expect(card.intervalDays, 1);
    expect(card.easeFactor, 2.6);
    expect(card.due, today + 1);
    expect(card.lastReviewed, today);

    // Успешно вспомненное слово уходит из очереди.
    expect(queue(), isNot(contains('apple')));
  });

  test('прогрессия good: интервалы 1, 6, 15 при неизменном ease', () async {
    await scheduler.addWord('apple', at: at);
    final ReviewCard r1 =
        await scheduler.review('apple', ReviewRating.good, at: at);
    final DateTime day2 = DateTime.utc(2026, 12, 25, 12);
    final ReviewCard r2 =
        await scheduler.review('apple', ReviewRating.good, at: day2);
    final DateTime day8 = DateTime.utc(2026, 12, 31, 12);
    final ReviewCard r3 =
        await scheduler.review('apple', ReviewRating.good, at: day8);

    expect(r1.intervalDays, 1);
    expect(r2.intervalDays, 6);
    // При good качество 4: ease не меняется (delta = 0), 6 * 2.5 = 15.
    expect(r3.intervalDays, 15);
    expect(r3.easeFactor, 2.5);
  });

  test('review с again: сброс на нулевые повторения и возврат в очередь',
      () async {
    await scheduler.addWord('apple', at: at);
    await scheduler.review('apple', ReviewRating.easy, at: at);

    final DateTime day2 = DateTime.utc(2026, 12, 25, 12);
    final ReviewCard card =
        await scheduler.review('apple', ReviewRating.again, at: day2);

    expect(card.isNew, isTrue);
    expect(card.intervalDays, 1);
    // ease после провала: 2.6 - 0.8 = 1.8.
    expect(card.easeFactor, closeTo(1.8, 0.001));
    expect(queue(), contains('apple'));
  });

  test('повторный ответ в тот же день не меняет карточку', () async {
    await scheduler.addWord('apple', at: at);
    final ReviewCard first =
        await scheduler.review('apple', ReviewRating.easy, at: at);
    final ReviewCard second =
        await scheduler.review('apple', ReviewRating.again, at: at);

    expect(second.repetitions, first.repetitions);
    expect(second.intervalDays, first.intervalDays);
    expect(second.due, first.due);
    expect(second.easeFactor, first.easeFactor);
  });

  test('review несуществующего слова создаёт карточку', () async {
    final ReviewCard card =
        await scheduler.review('cat', ReviewRating.good, at: at);

    expect(card.repetitions, 1);
    expect(scheduler.cards.containsKey('cat'), isTrue);
  });

  test('dueCards возвращает только наступившие сроки, отсортированные',
      () async {
    await store.setRawValue(
        ProfileKeys.reviewCards, <String, Map<String, Object?>>{
      'old': ReviewCard(
        wordId: 'old',
        repetitions: 1,
        intervalDays: 1,
        easeFactor: 2.5,
        due: today - 2,
        lastReviewed: today - 3,
      ).toMap(),
      'now': ReviewCard(
        wordId: 'now',
        repetitions: 1,
        intervalDays: 1,
        easeFactor: 2.5,
        due: today,
        lastReviewed: today - 1,
      ).toMap(),
      'future': ReviewCard(
        wordId: 'future',
        repetitions: 1,
        intervalDays: 5,
        easeFactor: 2.5,
        due: today + 5,
        lastReviewed: today,
      ).toMap(),
    });

    final List<ReviewCard> due = scheduler.dueCards(at: at);

    expect(due.map((ReviewCard c) => c.wordId), <String>['old', 'now']);
  });

  test('fromMap возвращает null на повреждённые данные', () async {
    expect(ReviewCard.fromMap(null), isNull);
    expect(ReviewCard.fromMap(<String, Object?>{'wordId': 'x'}), isNull);
    expect(
      ReviewCard.fromMap(<String, Object?>{
        'wordId': 'x',
        'repetitions': 1,
        'intervalDays': 1,
        'easeFactor': 1.0,
        'due': 100,
      }),
      isNull,
    );
    expect(
      ReviewCard.fromMap(<String, Object?>{
        'wordId': 'x',
        'repetitions': -1,
        'intervalDays': 1,
        'easeFactor': 2.5,
        'due': 100,
      }),
      isNull,
    );
    expect(
      ReviewCard.fromMap(<String, Object?>{
        'wordId': '',
        'repetitions': 0,
        'intervalDays': 0,
        'easeFactor': 2.5,
        'due': 100,
      }),
      isNull,
    );
    // Повреждённая карточка не попадает в cards.
    await store.setRawValue(ProfileKeys.reviewCards, <String, Object?>{
      'bad': <String, Object?>{'wordId': 'bad'},
    });
    expect(scheduler.cards, isEmpty);
  });

  test('removeWord удаляет карточку и чистит очередь', () async {
    await scheduler.addWord('apple', at: at);
    await scheduler.removeWord('apple');

    expect(scheduler.cards, isEmpty);
    expect(queue(), isNot(contains('apple')));
  });
}
