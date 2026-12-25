// Политика адаптации (INC-053, пакет «№53–56»).
//
// Значения порогов — первоначальная продуктовая гипотеза. Их следует
// уточнить после получения статистики реальных пользователей.

class DifficultyPolicy {
  DifficultyPolicy({
    this.windowSize = 20,
    this.minimumAttempts = 10,
    this.increaseThreshold = 0.90,
    this.decreaseThreshold = 0.55,
    this.consecutiveErrorLimit = 4,
  }) {
    if (windowSize < 1) {
      throw ArgumentError.value(windowSize, 'windowSize');
    }

    if (minimumAttempts < 1 || minimumAttempts > windowSize) {
      throw ArgumentError.value(minimumAttempts, 'minimumAttempts');
    }

    if (!increaseThreshold.isFinite ||
        !decreaseThreshold.isFinite ||
        increaseThreshold > 1 ||
        decreaseThreshold < 0 ||
        decreaseThreshold >= increaseThreshold) {
      throw ArgumentError('Некорректные пороги адаптации');
    }

    if (consecutiveErrorLimit < 1 ||
        consecutiveErrorLimit > windowSize) {
      throw ArgumentError.value(
        consecutiveErrorLimit,
        'consecutiveErrorLimit',
      );
    }
  }

  final int windowSize;

  final int minimumAttempts;

  final double increaseThreshold;

  final double decreaseThreshold;

  final int consecutiveErrorLimit;
}
