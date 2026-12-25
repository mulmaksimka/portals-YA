import 'dart:async';

/// Последовательное выполнение операций одного профиля
/// (INC-044, файл №7; реализация заменена PATCH-043–045-01, INC-046).
///
/// Гарантии:
/// - следующая операция начинается после предыдущей;
/// - ошибка одной операции не блокирует очередь;
/// - вызывающий получает исходную ошибку (и стек);
/// - очередь не создаёт фоновых таймеров;
/// - порядок соответствует порядку постановки;
/// - очередь остаётся работоспособной после исключения;
/// - вложенный вызов [run] из уже выполняющейся операции НЕ зависает
///   и НЕ выполняется немедленно: он немедленно возвращает ошибку
///   [ProfileQueueReentryException] (PATCH-043–045-01).
///
/// Повторный вход: прежний реентерабельный fast-path (INC-044) не
/// гарантировал сериализацию критической секции read-check-write:
/// вложенная операция выполнялась между началом и концом внешней,
/// что допускало потерю обновлений при почти одновременных вызовах.
/// По PATCH-043–045-01 вложенный вызов — архитектурный дефект: он
/// немедленно возвращает ошибку, а вызывающий код обязан вынести
/// вложенную операцию за пределы очереди (INC-046: координатор
/// завершения урока сохраняет прогресс внутри очереди, а награду —
/// после её освобождения; DEC-015 PROPOSED).
///
/// Ограничение: действует внутри одного Dart isolate. Межпроцессной
/// защиты не заявляется (как и в R42-10 для прежней очереди сервиса).
class ProfileQueueReentryException implements Exception {
  const ProfileQueueReentryException();

  @override
  String toString() =>
      'ProfileQueueReentryException: вложенный вызов очереди операций '
      'профиля запрещён (PATCH-043–045-01). Вынесите вложенную операцию '
      'за пределы очереди.';
}

/// Внутренний маркер выполняющейся операции.
///
/// Каждый вызов [run] создаёт собственный экземпляр ключа, поэтому
/// зоны соседних операций никогда не пересекаются.
class _QueueExecution {
  bool active = false;
}

class ProfileOperationQueue {
  Future<void> _tail = Future<void>.value();
  int _pendingCount = 0;
  final Object _zoneKey = Object();

  /// Число операций, ожидающих выполнения.
  int get pendingCount => _pendingCount;

  /// Выполняется ли сейчас операция очереди.
  bool get isBusy => _pendingCount > 0;

  /// Ставит операцию в очередь; операция выполняется после завершения
  /// предыдущей. Ошибка операции возвращается вызывающему коду, а не
  /// поглощается очередью; следующие операции продолжают работу.
  ///
  /// Вложенный вызов [run] из уже выполняющейся операции этой же
  /// очереди немедленно возвращает [Future.error] с
  /// [ProfileQueueReentryException] и не ставится в очередь (PATCH-
  /// 043–045-01).
  Future<T> run<T>(FutureOr<T> Function() operation) {
    final _QueueExecution? current = Zone.current[_zoneKey] as _QueueExecution?;

    if (current != null && current.active) {
      return Future<T>.error(
        const ProfileQueueReentryException(),
        StackTrace.current,
      );
    }

    final Completer<T> result = Completer<T>();
    _pendingCount++;

    _tail = _tail.then<void>((_) async {
      final _QueueExecution execution = _QueueExecution();
      execution.active = true;

      try {
        final T value = await runZoned<Future<T>>(
          () async => await operation(),
          zoneValues: <Object?, Object?>{_zoneKey: execution},
        );
        result.complete(value);
      } catch (error, stackTrace) {
        // Ошибка не поглощается и не блокирует очередь: уходит в
        // результат операции, следующие операции продолжают работу.
        result.completeError(error, stackTrace);
      } finally {
        execution.active = false;
        _pendingCount--;
      }
    });

    return result.future;
  }

  /// Ожидает выполнения операций, уже находящихся в очереди.
  Future<void> drain() => _tail;
}
