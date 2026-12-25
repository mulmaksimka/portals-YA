/// Единый результат игровой операции над профилем (INC-046, файл №14).
///
/// Модель различает успешное завершение, подтверждённый дубликат и
/// три типа частичного/неудачного завершения. Сервисы преобразуют
/// этот результат в собственные типы (например, LessonCompletionService
/// — в LessonCompletionResult) и не должны скрывать ошибки: флаг
/// `rewardConfirmed == false` не означает, что награда гарантированно
/// отсутствует (см. класс [GameOperationResult]).
///
/// Решения: DEC-015 PROPOSED (владение очередью), запрет на
/// преобразование ошибок RewardService в успешный дубликат (запрет F
/// мастер-инструкции пакета INC-046–048).
library;

/// Итоговый статус игровой операции (INC-046).
enum GameOperationStatus {
  /// Прогресс подтверждён, награда начислена в этой операции.
  completed,

  /// Прогресс подтверждён, награда ранее уже начислена.
  alreadyCompleted,

  /// Сохранение/проверка прогресса завершились ошибкой; награда
  /// не применялась.
  progressFailed,

  /// Прогресс подтверждён, но начисление награды завершилось
  /// ошибкой. Повтор с тем же eventId может доначислить награду.
  rewardFailed,

  /// После сохранения прогресса повторная проверка его не подтвердила.
  verificationFailed,
}

/// Статус применения награды внутри игровой операции (INC-046).
enum RewardStepStatus {
  /// Награда применена в этой операции.
  applied,

  /// Награда была применена ранее.
  alreadyApplied,
}

/// Результат игровой операции над профилем (INC-046).
///
/// Объект неизменяемый; создаётся фабриками [success] и [failure].
/// Публичный конструктор отсутствует: это защищает от конструирования
/// несогласованных результатов (например, completed без награды).
class GameOperationResult {
  const GameOperationResult._({
    required this.status,
    required this.progressConfirmed,
    required this.rewardConfirmed,
    required this.rewardAppliedNow,
    this.error,
    this.stackTrace,
  });

  /// Успешная операция: прогресс подтверждён, награда применена
  /// сейчас либо уже была применена ранее.
  factory GameOperationResult.success({
    required bool rewardAppliedNow,
  }) {
    return GameOperationResult._(
      status: rewardAppliedNow
          ? GameOperationStatus.completed
          : GameOperationStatus.alreadyCompleted,
      progressConfirmed: true,
      rewardConfirmed: true,
      rewardAppliedNow: rewardAppliedNow,
    );
  }

  /// Неудачная операция с сохранением исходной ошибки и стека.
  factory GameOperationResult.failure({
    required GameOperationStatus status,
    required Object error,
    StackTrace? stackTrace,
    required bool progressConfirmed,
  }) {
    return GameOperationResult._(
      status: status,
      progressConfirmed: progressConfirmed,
      rewardConfirmed: false,
      rewardAppliedNow: false,
      error: error,
      stackTrace: stackTrace,
    );
  }

  final GameOperationStatus status;

  /// Прогресс урока (или иного игрового события) сохранён и подтверждён.
  final bool progressConfirmed;

  /// Награда подтверждена: применена сейчас ИЛИ уже применена ранее.
  ///
  /// Внимание: `rewardConfirmed == false` не означает, что награда
  /// гарантированно отсутствует. Возможна потеря подтверждения после
  /// записи (сбой чтения реестра, сбой сети/диска между записью и
  /// ответом) — см. сценарий «запись прошла, подтверждение потеряно»
  /// в INC-046 и тестах координатора.
  final bool rewardConfirmed;

  /// Награда применена в этой операции (не была применена ранее).
  final bool rewardAppliedNow;

  /// Исходная ошибка операции; для успешных операций — null.
  final Object? error;

  /// Стек исходной ошибки; для успешных операций — null.
  final StackTrace? stackTrace;

  bool get isSuccess =>
      status == GameOperationStatus.completed ||
      status == GameOperationStatus.alreadyCompleted;

  /// Частичный успех: прогресс есть, награда не подтверждена.
  bool get isPartial => status == GameOperationStatus.rewardFailed;

  bool get requiresReview =>
      status == GameOperationStatus.rewardFailed ||
      status == GameOperationStatus.verificationFailed ||
      status == GameOperationStatus.progressFailed;
}
