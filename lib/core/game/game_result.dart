// Безопасное выполнение игровых операций (Файл № 35).
//
// Универсальный результат операции без сторонних библиотек (dartz,
// fpdart). Пригоден для завершения уроков, входного тестирования,
// начисления наград, загрузки профиля, повторения слов, ежедневных
// заданий и восстановления прогресса.
//
// Не превращаем любое исключение в обычный неуспешный результат:
// TypeError, AssertionError и ошибки программирования остаются
// заметными при разработке и тестировании.
import 'game_failure.dart';

import 'game_failure_mapper.dart';

/// Результат игровой операции: успех или типизированная ошибка.
abstract class GameResult<T> {
  const GameResult();

  bool get isSuccess => this is GameSuccess<T>;

  bool get isFailure => this is GameError<T>;

  R fold<R>({
    required R Function(T data) success,
    required R Function(GameFailure failure) failure,
  });

  T? get valueOrNull {
    return fold<T?>(
      success: (value) => value,
      failure: (_) => null,
    );
  }

  GameFailure? get failureOrNull {
    return fold<GameFailure?>(
      success: (_) => null,
      failure: (error) => error,
    );
  }
}

class GameSuccess<T> extends GameResult<T> {
  const GameSuccess(this.data);

  final T data;

  @override
  R fold<R>({
    required R Function(T data) success,
    required R Function(GameFailure failure) failure,
  }) {
    return success(data);
  }
}

class GameError<T> extends GameResult<T> {
  const GameError(this.error);

  final GameFailure error;

  @override
  R fold<R>({
    required R Function(T data) success,
    required R Function(GameFailure failure) failure,
  }) {
    return failure(error);
  }
}

Future<GameResult<T>> runGameOperation<T>({
  required GameOperation operation,
  required Future<T> Function() action,
}) async {
  try {
    final T value = await action();

    return GameSuccess<T>(value);
  } on GameFailure catch (failure) {
    return GameError<T>(failure);
  } on ArgumentError catch (error, stackTrace) {
    // Не маскируем ошибки программирования вне операций
    // с проверяемыми входными данными. RangeError — разновидность
    // ArgumentError, поэтому проверку аргументов ограничиваем
    // границей публичного API, а не всей внутренней логикой.
    if (operation != GameOperation.completeLesson &&
        operation != GameOperation.grantReward) {
      rethrow;
    }

    return GameError<T>(
      GameFailureMapper.map(
        error,
        stackTrace,
        operation: operation,
      ),
    );
  } on Exception catch (error, stackTrace) {
    return GameError<T>(
      GameFailureMapper.map(
        error,
        stackTrace,
        operation: operation,
      ),
    );
  }
}
