/// Конфигурация ключей диагностики профиля (INC-047, файл №18).
///
/// Значения передаются при подключении сервиса и должны совпадать с
/// фактическими [ProfileKeys] (в проекте счётчик серии называется
/// streakCurrent, а не streak). Файл не вводит новых Hive-ключей:
/// диагностика читает существующие.
library;

class ProfileIntegrityKeys {
  const ProfileIntegrityKeys({
    required this.schemaVersion,
    required this.xp,
    required this.coins,
    required this.streak,
    required this.streakLastDay,
    required this.processedRewardEvents,
  });

  /// Ключ версии схемы профиля.
  final String schemaVersion;

  /// Ключ баланса опыта.
  final String xp;

  /// Ключ баланса монет.
  final String coins;

  /// Ключ счётчика дней серии.
  final String streak;

  /// Ключ дня последнего обновления серии.
  final String streakLastDay;

  /// Ключ реестра обработанных событий наград.
  final String processedRewardEvents;
}
