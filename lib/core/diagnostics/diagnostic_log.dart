import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:hive_flutter/hive_flutter.dart';

import '../storage/profile_keys.dart';

/// INC-058 «Чёрный ящик»: локальная запись последней ошибки приложения.
///
/// Серый экран в release-сборке (исключение при построении виджета) не
/// оставляет пользователю текста ошибки: стандартный ErrorWidget нечитаем,
/// а стек доступен только в logcat. Диагностический журнал хранит последнюю
/// запись в профильном box, а настройка «Диагностика» позволяет скопировать
/// текст ошибки и переслать разработчику без adb.
///
/// Ошибки записи журнала не прерывают работу приложения: append
/// перехватывает исключения и логирует их в debugPrint.

/// Ограничение объёма одной записи: тексты исключений бывают огромными.
const int kMaxDiagnosticSummaryChars = 2000;
const int kMaxDiagnosticStackChars = 3000;

String trimDiagnosticText(String text, int maxChars) {
  if (text.length <= maxChars) {
    return text;
  }
  return '${text.substring(0, maxChars)}… [обрезано]';
}

/// Одна запись журнала: время (ISO 8601), текст исключения и стек.
class DiagnosticRecord {
  const DiagnosticRecord({
    required this.time,
    required this.summary,
    required this.stack,
  });

  final String time;
  final String summary;
  final String stack;

  /// Текст, который пользователь копирует и пересылает разработчику.
  String asReport() =>
      'Время: $time\n\nОшибка:\n$summary\n\nСтек:\n$stack';
}

/// Журнал последней ошибки. Реализации: Hive (продакшн) и память (тесты).
abstract class DiagnosticLog {
  /// Последняя записанная ошибка или null, если записей нет (или запись
  /// повреждена — тогда она пропускается, прецедент INC-051: битые записи
  /// не читаются, а не ломают потребителя).
  DiagnosticRecord? getLast();

  Future<void> append({required String summary, required String stack});

  Future<void> clear();
}

class HiveDiagnosticLog implements DiagnosticLog {
  HiveDiagnosticLog(this.box);

  final Box box;

  @override
  DiagnosticRecord? getLast() {
    final Object? raw = box.get(ProfileKeys.diagnosticsLastError);
    if (raw is! Map) {
      return null;
    }
    final Object? time = raw['time'];
    final Object? summary = raw['summary'];
    final Object? stack = raw['stack'];
    if (time is! String || summary is! String || stack is! String) {
      return null;
    }
    return DiagnosticRecord(time: time, summary: summary, stack: stack);
  }

  @override
  Future<void> append({
    required String summary,
    required String stack,
  }) async {
    try {
      final Map<String, String> value = <String, String>{
        'time': DateTime.now().toIso8601String(),
        'summary': trimDiagnosticText(summary, kMaxDiagnosticSummaryChars),
        'stack': trimDiagnosticText(stack, kMaxDiagnosticStackChars),
      };
      await box.put(ProfileKeys.diagnosticsLastError, value);
    } catch (error) {
      debugPrint('[DIAGNOSTICS] failed to record error: $error');
    }
  }

  @override
  Future<void> clear() => box.delete(ProfileKeys.diagnosticsLastError);
}

class InMemoryDiagnosticLog implements DiagnosticLog {
  DiagnosticRecord? _last;

  @override
  DiagnosticRecord? getLast() => _last;

  @override
  Future<void> append({
    required String summary,
    required String stack,
  }) async {
    _last = DiagnosticRecord(
      time: DateTime.now().toIso8601String(),
      summary: summary,
      stack: stack,
    );
  }

  @override
  Future<void> clear() async {
    _last = null;
  }
}

/// Провайдер журнала. Без подмены в composition root — null (no-op):
/// диагностика — вспомогательная функция и не должна ронять приложение
/// (прецедент learningAttemptHistoryProvider, INC-051).
final Provider<DiagnosticLog?> diagnosticLogProvider =
    Provider<DiagnosticLog?>((Ref ref) => null);
