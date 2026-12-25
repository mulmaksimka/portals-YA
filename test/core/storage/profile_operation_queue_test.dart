// Тесты очереди операций профиля и реестра очередей (INC-044; семантика
// повторного входа заменена PATCH-043–045-01, INC-046).
//
// Прежний тест «вложенный вызов реентерабелен» снят патчем: вложенный
// захват очереди признан архитектурным дефектом и теперь немедленно
// возвращает ошибку вместо немедленного выполнения.

import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:portals/core/storage/profile_operation_queue.dart';
import 'package:portals/core/storage/profile_operation_registry.dart';

void main() {
  group('ProfileOperationQueue', () {
    test('операции выполняются последовательно, в порядке постановки', () async {
      final queue = ProfileOperationQueue();
      final List<String> order = <String>[];

      await Future.wait(<Future<void>>[
        queue.run(() async {
          order.add('a-start');
          await Future<void>.delayed(const Duration(milliseconds: 20));
          order.add('a-end');
        }),
        queue.run(() async {
          order.add('b-start');
          await Future<void>.delayed(const Duration(milliseconds: 1));
          order.add('b-end');
        }),
      ]);

      expect(order, <String>[
        'a-start',
        'a-end',
        'b-start',
        'b-end',
      ]);
    });

    test('ошибка одной операции не блокирует очередь', () async {
      final queue = ProfileOperationQueue();

      await expectLater(
        queue.run(() => throw Exception('fail')),
        throwsA(isException),
      );

      final int result = await queue.run(() async => 42);
      expect(result, 42);
    });

    test('вызывающий получает исходную ошибку со стеком', () async {
      final queue = ProfileOperationQueue();
      StateError? caughtError;
      StackTrace? caughtTrace;

      try {
        await queue.run(() => throw StateError('original'));
      } on StateError catch (error, stackTrace) {
        caughtError = error;
        caughtTrace = stackTrace;
      }

      expect(caughtError, isNotNull);
      expect(caughtError.message, 'original');
      expect(caughtTrace, isNotNull);
    });

    test('INC-046: вложенный вызов очереди не зависает', () async {
      final queue = ProfileOperationQueue();

      final Future<void> operation = queue.run(() async {
        await queue.run(() async {});
      });

      await expectLater(
        operation.timeout(const Duration(seconds: 2)),
        throwsA(isA<ProfileQueueReentryException>()),
      );

      // Очередь не заблокирована: счётчики восстановлены, следующие
      // операции выполняются.
      expect(queue.pendingCount, 0);
      final int result = await queue.run(() async => 42);
      expect(result, 42);
    });

    test('pendingCount и isBusy отражают состояние очереди', () async {
      final queue = ProfileOperationQueue();
      final Completer<void> gate = Completer<void>();

      final Future<int> pending = queue.run(() async {
        await gate.future;
        return 1;
      });

      expect(queue.isBusy, isTrue);
      expect(queue.pendingCount, greaterThanOrEqualTo(1));

      gate.complete();
      await pending;
      expect(queue.isBusy, isFalse);
      expect(queue.pendingCount, 0);
    });

    test('drain дожидается уже поставленных операций', () async {
      final queue = ProfileOperationQueue();
      unawaited(queue.run(() async => 1));
      unawaited(queue.run(() async => 2));

      await queue.drain();

      expect(queue.isBusy, isFalse);
    });
  });

  group('ProfileOperationRegistry', () {
    test('одна очередь на один объект хранилища', () {
      final storage1 = Object();
      final storage2 = Object();

      final queue1a = ProfileOperationRegistry.forStorage(storage1);
      final queue1b = ProfileOperationRegistry.forStorage(storage1);
      final queue2 = ProfileOperationRegistry.forStorage(storage2);

      expect(identical(queue1a, queue1b), isTrue);
      expect(identical(queue1a, queue2), isFalse);
    });
  });
}
