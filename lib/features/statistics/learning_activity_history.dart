// История учебной активности (AUD-INTG-002, интеграция INC-054/055/056).
//
// Пакет INC-054 даёт только read-only контракт LearningActivityRepository
// без реализации: карточка аудита (AUD-INTG-002) фиксирует, что
// learningActivityRepositoryProvider без подмены бросает StateError, а
// источник истории оставлен на следующий интегральный инкремент. Этот
// файл закрывает пробел:
//
// * [HiveLearningActivityHistory] хранит записи завершённых сессий в
//   профильном боксе под ключом `learningActivityHistory`. Ключ —
//   расширение схемы профиля: не мигрируется, не читается снимком,
//   отсутствие ключа — легитимное начальное состояние (тот же паттерн,
//   что у ключа profileId из BKP-001). Контракт —
//   docs/storage/STORAGE_SCHEMA.md (раздел 3 и дополнение шага 83).
// * [InMemoryLearningActivityHistory] — двойник для виджет-тестов
//   (реальный Hive-ввод-вывод внутри testWidgets запрещён: fake-async
//   зона замораживает await, см. widget_test.dart).
//
// Повреждённые записи при чтении пропускаются: одна битая запись не
// должна разрушать всю историю или ронять статистику. История ограничена
// [maxRecords] самыми свежими записями, чтобы бокс профиля не рос
// безгранично: при превышении лимита удаляются старейшие записи
// (по completedAt).

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:hive_flutter/hive_flutter.dart';

import '../../core/statistics/learning_activity_record.dart';
import '../../core/statistics/learning_activity_repository.dart';
import '../../core/storage/profile_keys.dart';

/// Контракт истории: чтение из репозитория INC-054 плюс запись.
///
/// Ядро пакета не трогаем: класс реализует его интерфейс и добавляет
/// недостающий путь записи.
abstract class LearningActivityHistory implements LearningActivityRepository {
  /// Добавляет запись и сохраняет её. При превышении лимита первыми
  /// удаляются старейшие записи (по [LearningActivityRecord.completedAt]).
  Future<void> append(LearningActivityRecord record);
}

/// Двойник в памяти для виджет-тестов: без реального Hive-ввода-вывода.
class InMemoryLearningActivityHistory implements LearningActivityHistory {
  /// Создаёт пустую историю.
  InMemoryLearningActivityHistory({this.maxRecords = 1000})
      : assert(maxRecords > 0, 'maxRecords must be positive');

  /// Тот же смысл лимита, что у Hive-реализации.
  final int maxRecords;

  final List<LearningActivityRecord> _records =
      <LearningActivityRecord>[];

  @override
  Future<List<LearningActivityRecord>> getAll() async =>
      List<LearningActivityRecord>.unmodifiable(_records);

  @override
  Future<void> append(LearningActivityRecord record) async {
    _records.add(record);
    _records.sort((LearningActivityRecord a, LearningActivityRecord b) =>
        a.completedAt.compareTo(b.completedAt));
    if (_records.length > maxRecords) {
      _records.removeRange(0, _records.length - maxRecords);
    }
  }
}

/// Hive-история в существующем профильном боксе.
///
/// Бокс открывается в main.dart до запуска корневого виджета, поэтому
/// адаптер не открывает и не закрывает его: только читает и пишет один
/// ключ — так же, как HiveProfileStore относится к боксу.
class HiveLearningActivityHistory implements LearningActivityHistory {
  /// Сохраняет записи в [box]. Бокс должен быть уже открыт.
  HiveLearningActivityHistory(this._box, {this.maxRecords = 1000})
      : assert(maxRecords > 0, 'maxRecords must be positive');

  final Box _box;
  final int maxRecords;

  @override
  Future<List<LearningActivityRecord>> getAll() async {
    final Object? raw = _box.get(ProfileKeys.learningActivityHistory);
    if (raw is! List) {
      return const <LearningActivityRecord>[];
    }

    final List<LearningActivityRecord> result =
        <LearningActivityRecord>[];
    for (final Object? entry in raw) {
      final LearningActivityRecord? record = _decode(entry);
      if (record != null) {
        result.add(record);
      }
    }
    return List<LearningActivityRecord>.unmodifiable(result);
  }

  @override
  Future<void> append(LearningActivityRecord record) async {
    final List<LearningActivityRecord> records =
        List<LearningActivityRecord>.of(await getAll());
    records.add(record);
    records.sort((LearningActivityRecord a, LearningActivityRecord b) =>
        a.completedAt.compareTo(b.completedAt));
    if (records.length > maxRecords) {
      records.removeRange(0, records.length - maxRecords);
    }
    await _box.put(
      ProfileKeys.learningActivityHistory,
      <Object?>[
        for (final LearningActivityRecord item in records) _encode(item)
      ],
    );
  }

  Map<String, Object?> _encode(LearningActivityRecord record) =>
      <String, Object?>{
        'id': record.id,
        'startedAt': record.startedAt.millisecondsSinceEpoch,
        'completedAt': record.completedAt.millisecondsSinceEpoch,
        'totalExercises': record.totalExercises,
        'correctAnswers': record.correctAnswers,
      };

  LearningActivityRecord? _decode(Object? entry) {
    if (entry is! Map) {
      return null;
    }
    try {
      final Object? idRaw = entry['id'];
      final Object? startedAtRaw = entry['startedAt'];
      final Object? completedAtRaw = entry['completedAt'];
      final Object? totalRaw = entry['totalExercises'];
      final Object? correctRaw = entry['correctAnswers'];
      if (idRaw is! String ||
          startedAtRaw is! int ||
          completedAtRaw is! int ||
          totalRaw is! int ||
          correctRaw is! int) {
        return null;
      }
      return LearningActivityRecord(
        id: idRaw,
        startedAt: DateTime.fromMillisecondsSinceEpoch(startedAtRaw),
        completedAt: DateTime.fromMillisecondsSinceEpoch(completedAtRaw),
        totalExercises: totalRaw,
        correctAnswers: correctRaw,
      );
    } on Object catch (error) {
      // Пропуск намеренный: одна повреждённая запись не разрушает
      // историю. Пропуск логируется, чтобы молчаливая потеря данных
      // была видна в логах — в стиле диагностики PROFILE_INTEGRITY.
      debugPrint('[LEARNING_HISTORY] skipping damaged record: $error');
      return null;
    }
  }
}

/// Прод-история; по умолчанию null.
///
/// Composition root (main.dart) подменяет значение Hive-реализацией.
/// Экраны и виджет-тесты без подмены видят null и пропускают запись
/// вместо падения: запись активности — побочный эффект статистики,
/// она не должна блокировать экран результата и поток награды.
final activityHistoryProvider = Provider<LearningActivityHistory?>(
  (ref) => null,
);
