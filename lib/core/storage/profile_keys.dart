/// Централизованные ключи локального профиля Portals ENG.
///
/// Идея из файла №9 патча второго асистента: все ключи хранилища
/// живут в одном месте, и игровые экраны никогда не пишут в базу
/// напрямую. Интегрировано под фактические ключи проекта.
///
/// ВАЖНО. Не переименовывать существующие ключи без отдельной
/// миграции: сохранённые данные пользователя привязаны к этим строкам.
///
/// Отличия от исходного патча: патч предлагал ключи `placementLevel`,
/// `experience`, `energy`, `lastVisitDay` (строка YYYY-MM-DD),
/// `learnedWords`, `reviewQueue`, `completedLessons`,
/// `completedQuests`, `settings` и `currentWorld`. В проекте уже
/// используются `level` + `placementDone`, `xp`, `streakLastDay`
/// (номер суток через CalendarPolicy) и составные ключи уровней.
/// Подменять их патч-строками нельзя — это потеря прогресса игроков,
/// поэтому здесь закреплены фактические ключи проекта.
// Публикуется и как верхнеуровневая константа (совместимость).
const String profileBoxName = ProfileKeys.profileBoxName;

abstract final class ProfileKeys {
  // ---------- Контейнер ----------
  /// Имя Hive-бокса профиля (исправление сборок №33–34: раньше
  /// ProfileKeys.profileBoxName использовался в profile_store.dart и
  /// main.dart, но существовал только как верхнеуровневая константа).
  static const String profileBoxName = 'profile';

  // ---------- Схема ----------
  /// Версия схемы профиля (миграция v3, CalendarPolicy).
  static const String schemaVersion = 'schemaVersion';

  // ---------- Входной тест и уровень ----------
  static const String placementDone = 'placementDone';
  static const String level = 'level';

  // ---------- Ресурсы ----------
  static const String coins = 'coins';
  static const String xp = 'xp';

  // ---------- Настройки ----------
  static const String soundOn = 'soundOn';
  static const String voiceOn = 'voiceOn';
  static const String shadowOn = 'shadowOn';

  // ---------- Диалоговые квесты ----------
  /// Список номеров уровней с пройденными диалогами.
  static const String dialogDone = 'dialogDone';

  // ---------- Легендарные слова ----------
  static const String legendary = 'legendary';

  // ---------- Прогресс уровней ----------
  /// Пройдено сессий на уровне: `lvl{N}_done`.
  static String levelDone(int level) => 'lvl${level}_done';

  /// Лучшие звёзды уровня: `lvl{N}_stars`.
  static String levelStars(int level) => 'lvl${level}_stars';

  /// Лучший результат сессии: `best_lvl{N}_s{S}`.
  static String bestScore(int level, int session) =>
      'best_lvl${level}_s$session';

  /// Рекорд тренировки: `train_{mode}_lvl{N}`.
  static String trainingBest(String mode, int level) =>
      'train_${mode}_lvl$level';

  // ---------- Стрик ----------
  /// Дни считаются по локальному календарю (CalendarPolicy.streakDay,
  /// решение владельца 24.12.2026, вариант Б).
  static const String streakCurrent = 'streakCurrent';
  static const String streakBest = 'streakBest';
  /// Номер локального календарного дня последней тренировки.
  static const String streakLastDay = 'streakLastDay';

  // ---------- Ежедневное напоминание ----------
  static const String reminderOn = 'reminderOn';
  static const String reminderHour = 'reminderHour';
  static const String reminderMinute = 'reminderMinute';

  // ---------- Инвентарь ----------
  static const String inventory = 'inventory';

  // ---------- Словарные пометки ----------
  static const String favorites = 'favorites';
  static const String repeats = 'repeats';

  // ---------- Разведка (SM-2) ----------
  /// Карта слово → {n, ef, iv, due}; дни — UTC (CalendarPolicy.reviewDay).
  static const String scout = 'scout';

  // ---------- Босс ----------
  /// Номер UTC-дня последней победы над боссом.
  static const String bossDoneDay = 'bossDoneDay';

  // ---------- Планировщик повторений (файл №12 патча) ----------
  /// Карта слово → ReviewCard.toMap(); дни — UTC (CalendarPolicy.reviewDay).
  static const String reviewCards = 'reviewCards';

  /// Очередь слов, которые нужно повторить (ведёт ReviewScheduler).
  static const String reviewQueue = 'reviewQueue';

  // ---------- Награды (файл №13 патча) ----------
  /// Обработанные eventId — защита от повторного начисления наград.
  static const String processedRewardEvents = 'processedRewardEvents';

  // ---------- Завершённые уроки (файлы №16-17 патча) ----------
  /// Список ID завершённых уроков. Источник истины: счётчик
  /// пройденных уроков вычисляется из этого списка.
  static const String completedLessonIds = 'completedLessonIds';

  // ---------- Ежедневная цель (файл №21 патча) ----------
  /// Состояние ежедневной цели: UTC-день (epoch-day), target и
  /// список пройденных за день уроков.
  static const String dailyGoalState = 'dailyGoalState';

  // ---------- Резервное копирование (BKP-001) ----------
  /// Стабильный идентификатор профиля (32 hex). Генерируется при первом
  /// экспорте копии; отсутствующий ключ — легитимное начальное состояние.
  /// Не трогается миграциями и снимком.
  static const String profileId = 'profileId';

  // ---------- Снимок игрового прогресса (файлы №24-26 патча) ----------
  /// Согласованный снимок игрового прогресса (репозиторий №25).
  /// Старые ключи (xp, coins, completedLessonIds, ...) не удаляются
  /// до подтверждённой миграции.
  static const String gameProgressSnapshot = 'gameProgressSnapshot';

  /// История учебных сессий (AUD-INTG-002, INC-054): List<Map> со
  /// статистикой завершённых сессий. Новый ключ — расширение схемы
  /// профиля: не мигрируется, не читается снимком; отсутствие ключа =
  /// пустая история (легитимное начальное состояние). Формат и лимиты —
  /// docs/storage/STORAGE_SCHEMA.md (раздел 3 и дополнение шага 83).
  static const String learningActivityHistory = 'learningActivityHistory';

  /// История попыток упражнений (AUD-INTG-001, INC-051): List<Map> с
  /// записями отдельных ответов на упражнения (exerciseId, prompt,
  /// answer, expectedAnswers, isCorrect, attemptedAt — мс). Новый ключ —
  /// расширение схемы профиля: не мигрируется, не читается снимком;
  /// отсутствие ключа = пустая история (легитимное начальное состояние).
  /// Формат и лимиты — docs/storage/STORAGE_SCHEMA.md (дополнение шага 84).
  static const String learningAttemptHistory = 'learningAttemptHistory';

  /// Последняя записанная ошибка приложения (INC-058 «Чёрный ящик»).
  /// Map<String, String> {time, summary, stack}; отсутствует — записей нет.
  /// Пишется глобальным перехватчиком installErrorSurface до runApp;
  /// просмотр и очистка — «Настройки → Диагностика». Расширение схемы
  /// без миграций: ключ в старых профилях отсутствует — это «записей нет».
  static const String diagnosticsLastError = 'diagnosticsLastError';
}

/// Ошибка операции с профилем.
///
/// Используется сервисами (файлы №13–16 патча) для валидации данных,
/// например отрицательных начислений.
class ProfileStoreException implements Exception {
  const ProfileStoreException(this.message);

  final String message;

  @override
  String toString() => 'ProfileStoreException: $message';
}
