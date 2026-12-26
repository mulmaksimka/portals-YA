// История попыток упражнений (AUD-INTG-001, INC-051).
//
// Каркас INC-051 (ErrorReviewBuilder) принимает записи попыток из
// существующего источника и не хранит данные. Этот файл закрывает
// пробел источника:
//
// * [HiveLearningAttemptHistory] хранит записи попыток в профильном
//   боксе под ключом `learningAttemptHistory`. Ключ — расширение схемы
//   профиля: не мигрируется, не читается снимком; отсутствие ключа —
//   легитимное начальное состояние (паттерн ключа profileId из BKP-001
//   и learningActivityHistory из шага 83). Контракт —
//   docs/storage/STORAGE_SCHEMA.md (дополнение шага 84).
// * [InMemoryLearningAttemptHistory] — двойник для виджет-тестов
//   (реальный Hive-ввод-вывод внутри testWidgets запрещён: fake-async
//   зона замораживает await, см. widget_test.dart).
//
// Запись попыток идёт с экранов выбора вариантов через [recordAttempt]
// на WidgetRef: без подмены провайдера это no-op, поэтому поток награды
// и существующие виджет-тесты не зависят от истории попыток. Ошибки
// записи логируются, а не показываются: история попыток — побочный
// эффект, не влияющий на геймплей.
//
// Повреждённые записи при чтении пропускаются: одна битая запись не
// должна разрушать всю историю или ронять экран повторения ошибок.
// История ограничена [maxRecords] самыми свежими записями (по
// attemptedAt), чтобы бокс профиля не рос безгранично.

import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:hive_flutter/hive_flutter.dart';

import '../../core/learning/error_review.dart';
import '../../core/storage/profile_keys.dart';

/// Контракт истории попыток: чтение и запись записей упражнений.
abstract class LearningAttemptHistory {
  /// Возвращает записи попыток (порядок не гарантируется, но обычно —
  /// от старых к новым).
  Future<List<LearningExerciseRecord>> getAll();

  /// Добавляет запись и сохраняет её. При превышении лимита первыми
  /// удаляются старейшие записи (по attemptedAt).
  Future<void> append(LearningExerciseRecord record);
}

/// Двойник в памяти для виджет-тестов: без реального Hive-ввода-вывода.
class InMemoryLearningAttemptHistory implements LearningAttemptHistory {
  /// Создаёт пустую историю.
  InMemoryLearningAttemptHistory({this.maxRecords = 1000})
      : assert(maxRecords > 0, 'maxRecords must be positive');

  /// Тот же смысл лимита, что у Hive-реализации.
  final int maxRecords;

  final List<LearningExerciseRecord> _records =
      <LearningExerciseRecord>[];

  @override
  Future<List<LearningExerciseRecord>> getAll() async =>
      List<LearningExerciseRecord>.unmodifiable(_records);

  @override
  Future<void> append(LearningExerciseRecord record) async {
    _records.add(record);
    if (_records.length > maxRecords) {
      _records.removeAt(0);
    }
  }
}

/// Hive-реализация: записи в профильном боксе под ключом
/// [ProfileKeys.learningAttemptHistory].
class HiveLearningAttemptHistory implements LearningAttemptHistory {
  /// Создаёт историю поверх открытого профильного бокса.
  ///
  /// Hive инициализируется и бокс открывается до корневого виджета
  /// (composition root, main.dart) — инвариант проекта, поэтому
  /// асинхронное открытие бокса здесь не требуется.
  HiveLearningAttemptHistory(this._box);

  final Box _box;

  /// Лимит записей истории попыток (см. дока файла).
  static const int maxRecords = 1000;

  @override
  Future<List<LearningExerciseRecord>> getAll() async {
    final Object? raw = _box.get(ProfileKeys.learningAttemptHistory);
    if (raw is! List) {
      return const <LearningExerciseRecord>[];
    }

    final List<LearningExerciseRecord> result =
        <LearningExerciseRecord>[];
    for (final Object? item in raw) {
      final LearningExerciseRecord? record =
          _recordFromMap(item);
      if (record != null) {
        result.add(record);
      } else if (item != null) {
        debugPrint('[LEARNING_ATTEMPTS] skipping damaged record');
      }
    }
    return result;
  }

  @override
  Future<void> append(LearningExerciseRecord record) async {
    // Копия обязательна: getAll может вернуть const/неизменяемый список
    // (пустой ключ — const []), а append обязан быть мутацией.
    final List<LearningExerciseRecord> existing =
        List<LearningExerciseRecord>.from(await getAll());
    existing.add(record);
    existing.sort((LearningExerciseRecord a, LearningExerciseRecord b) =>
        a.attemptedAt.compareTo(b.attemptedAt));
    final List<LearningExerciseRecord> trimmed = existing.length > maxRecords
        ? existing.sublist(existing.length - maxRecords)
        : existing;
    await _box.put(
      ProfileKeys.learningAttemptHistory,
      trimmed.map(_recordToMap).toList(growable: false),
    );
  }

  LearningExerciseRecord? _recordFromMap(Object? value) {
    if (value is! Map) return null;

    final Object? rawExerciseId = value['exerciseId'];
    final Object? rawPrompt = value['prompt'];
    final Object? rawAnswer = value['answer'];
    final Object? rawExpected = value['expectedAnswers'];
    final Object? rawCorrect = value['isCorrect'];
    final Object? rawAttemptedAt = value['attemptedAt'];

    if (rawExerciseId is! String ||
        rawPrompt is! String ||
        rawAnswer is! String ||
        rawCorrect is! bool ||
        rawAttemptedAt is! int) {
      return null;
    }
    if (rawExpected is! List ||
        rawExpected.any((Object? e) => e is! String)) {
      return null;
    }

    return LearningExerciseRecord(
      exerciseId: rawExerciseId,
      prompt: rawPrompt,
      answer: rawAnswer,
      expectedAnswers: List<String>.from(rawExpected),
      isCorrect: rawCorrect,
      attemptedAt: DateTime.fromMillisecondsSinceEpoch(rawAttemptedAt),
    );
  }

  Map<String, Object?> _recordToMap(LearningExerciseRecord record) =>
      <String, Object?>{
        'exerciseId': record.exerciseId,
        'prompt': record.prompt,
        'answer': record.answer,
        'expectedAnswers':
            List<String>.unmodifiable(record.expectedAnswers),
        'isCorrect': record.isCorrect,
        'attemptedAt': record.attemptedAt.millisecondsSinceEpoch,
      };
}

/// Провайдер истории попыток: null — запись пропускается (no-op).
///
/// Composition root подменяет значение на Hive-реализацию (см.
/// main.dart). Умышленно не бросает ошибку без подмены, в отличие от
/// learningActivityRepositoryProvider пакета INC-054: попытка —
/// побочный эффект на экранах-механиках, и ронять геймплей из-за
/// неинициализированной статистики недопустимо.
final learningAttemptHistoryProvider = Provider<LearningAttemptHistory?>(
  (ref) => null,
);

/// Запись одной попытки из экрана выбора вариантов.
///
/// Без настроенного [learningAttemptHistoryProvider] — no-op. Ошибка
/// записи не прерывает геймплей: она логируется в debug.
extension AttemptRecording on WidgetRef {
  /// Записывает попытку ответа (INC-051). Ничего не возвращает:
  /// запись асинхронная, ошибки логируются.
  void recordAttempt({
    required String exerciseId,
    required String prompt,
    required String answer,
    required List<String> expectedAnswers,
    required bool isCorrect,
  }) {
    final LearningAttemptHistory? history =
        read(learningAttemptHistoryProvider);
    if (history == null) {
      return;
    }

    final LearningExerciseRecord record = LearningExerciseRecord(
      exerciseId: exerciseId,
      prompt: prompt,
      answer: answer,
      expectedAnswers: List<String>.unmodifiable(expectedAnswers),
      isCorrect: isCorrect,
      attemptedAt: DateTime.now(),
    );

    unawaited(
      history.append(record).then<void>(
            (void _) {},
            onError: (Object error, StackTrace stackTrace) {
              debugPrint('[LEARNING_ATTEMPTS] запись попытки не удалась: $error');
            },
          ),
    );
  }
}
