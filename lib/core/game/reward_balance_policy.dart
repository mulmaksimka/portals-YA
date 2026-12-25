/// Общая политика проверки игровых ресурсов (INC-043, файл №2).
///
/// Не выполняет операций ввода-вывода и не изменяет хранилище:
/// только валидация и арифметика с контролем диапазона.
abstract final class RewardBalancePolicy {
  /// Верхняя граница баланса из игрового ядра: снимок прогресса
  /// насыщается на 0x7FFFFFFF (game_progress_repository), поэтому и
  /// начисление не должно уводить баланс за эту границу.
  static const int maxBalance = 0x7FFFFFFF;

  /// Проверяет входное начисление: неотрицательное и не выше максимума.
  static void validateAmount(int amount, {required String name}) {
    if (amount < 0) {
      throw ArgumentError.value(
        amount,
        name,
        'Начисление не может быть отрицательным.',
      );
    }
    if (amount > maxBalance) {
      throw ArgumentError.value(
        amount,
        name,
        'Начисление превышает допустимый максимум.',
      );
    }
  }

  /// Складывает баланс и начисление с контролем переполнения.
  ///
  /// Неверное входное начисление — [ArgumentError]; уже сохранённый
  /// повреждённый баланс — [RewardBalanceCorruptedException]. Вторая
  /// ситуация не исправляется автоматически присваиванием нуля.
  static int checkedAdd(int current, int amount, {required String name}) {
    validateAmount(amount, name: name);
    if (current < 0 || current > maxBalance) {
      throw RewardBalanceCorruptedException(field: name, value: current);
    }
    if (amount > maxBalance - current) {
      throw ArgumentError.value(
        amount,
        name,
        'Баланс превысил допустимый максимум ($maxBalance).',
      );
    }
    return current + amount;
  }

  /// Декодирует сохранённый баланс: строго int в допустимом диапазоне.
  ///
  /// Отсутствие ключа обрабатывается вызывающим кодом (containsKey);
  /// здесь проверяется только само сохранённое значение.
  static int decodeBalance(Object? value, {required String name}) {
    if (value is! int || value < 0 || value > maxBalance) {
      throw RewardBalanceCorruptedException(field: name, value: value);
    }
    return value;
  }
}

/// Повреждение уже сохранённого баланса (INC-043).
///
/// Это ошибка читаемости данных, а не ошибка входного начисления.
/// Не разрешает автоматический сброс значения: данные остаются как
/// есть, восстановление — только после устранения повреждения.
class RewardBalanceCorruptedException implements Exception {
  const RewardBalanceCorruptedException({required this.field, required this.value});

  final String field;
  final Object? value;

  @override
  String toString() {
    return 'RewardBalanceCorruptedException: '
        'некорректное значение $field.';
  }
}
