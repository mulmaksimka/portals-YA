import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:hive_flutter/hive_flutter.dart';

import 'hive_profile_store.dart';

// Экспорт Hive-реализации вместе с контрактом: игровые файлы и
// тесты патчей второго асистента ожидают получить всё хранилище
// (включая HiveProfileStore) из одного файла profile_store.dart.
// Исправление CI-сборки V19: без экспорта тесты с
// HiveProfileStore(box) не компилировались.
export 'hive_profile_store.dart';
import 'profile_keys.dart';
import '../time/streaks.dart';

/// Контракт хранилища профиля игрока (этап 3): результат входного
/// теста, прогресс уровней, монеты, опыт, стрики, словарные пометки
/// и статистика разведки.
///
/// Интерфейс не зависит ни от Hive, ни от UI: под него подставляется
/// любая реализация — HiveProfileStore в приложении и
/// InMemoryProfileStore в быстрых тестах. Экраны и сервисы видят
/// только [ProfileStore] и не знают, откуда приходят данные.
abstract class ProfileStore {
  // ---------- Входной тест и уровень ----------
  bool get placementDone;
  String get level;
  Future<void> savePlacement(String level);
  Future<void> resetPlacement();

  // ---------- Ресурсы ----------
  int get coins;
  int get xp;

  // ---------- Настройки ----------
  bool get soundOn;
  Future<void> setSoundOn(bool value);
  bool get voiceOn;
  Future<void> setVoiceOn(bool value);
  bool get shadowOn;
  Future<void> setShadowOn(bool value);

  // ---------- Диалоговые квесты ----------
  bool isDialogDone(int level);
  Future<void> markDialogDone(int level);

  /// Отметка первого полного диалога уровня. Баланс не меняет:
  /// награды — только через RewardService (D-01), ненулевые coins/xp —
  /// [ArgumentError]. Экраны вызывают grant('dialog:first:<level>'),
  /// затем markDialogDone.
  Future<void> awardDialog(int level, {required int coins, required int xp});

  // ---------- Прогресс уровней ----------
  List<String> get legendaryWords;
  int sessionsDoneFor(int level);
  int starsFor(int level);
  int bestScoreFor(int level, int session);
  int trainingBestFor(String mode, int level);
  Future<void> markSessionDone(int level, int session);

  /// Прогресс уровня: рекорд, звёзды/сессии, легендарное слово, стрик.
  ///
  /// С D-01 награды начисляются ТОЛЬКО через RewardService: параметры
  /// earnedCoins/earnedXp сохранены для совместимости сигнатуры, но
  /// баланс не меняют. Ненулевые значения — [ArgumentError].
  Future<void> saveLevelResult({
    required int level,
    required int session,
    required int score,
    required int earnedCoins,
    required int earnedXp,
    required bool isCheck,
    required int stars,
    required String? legendaryWord,
  });

  /// Итог тренировки: рекорд и стрик — без продвижения
  /// по сессиям и звёздам уровня.
  ///
  /// С D-01 награды начисляются ТОЛЬКО через RewardService: параметры
  /// earnedCoins/earnedXp сохранены для совместимости сигнатуры, но
  /// баланс не меняют. Ненулевые значения — [ArgumentError].
  Future<void> saveTrainingResult({
    required String mode,
    required int level,
    required int score,
    required int earnedCoins,
    required int earnedXp,
  });

  // ---------- Стрик: серия дней с тренировками ----------
  /// Серия дней с тренировками: текущая, рекорд и последний отмеченный
  /// день. Дни считаются по локальному календарю (CalendarPolicy).
  StreakState get streak;

  // ---------- Ежедневное напоминание ----------
  bool get reminderOn;
  Future<void> setReminderOn(bool value);
  int get reminderHour;
  int get reminderMinute;
  Future<void> setReminderTime(int hour, int minute);

  // ---------- Инвентарь ----------
  List<String> get inventory;
  Future<bool> addLootItem(String id);

  // ---------- Словарные пометки ----------
  // A3-06 этап 3: идентификаторы слов — wordId уровня из контента
  // (lib/data/content/word_id.dart), а не написания en.
  List<String> get favorites;
  Future<void> toggleFavorite(String wordId);
  List<String> get repeats;
  Future<void> addRepeatWord(String wordId);
  Future<void> removeRepeatWord(String wordId);

  // ---------- Разведка: интервальное повторение (SM-2) ----------
  // Ключи статистики, аргументы и результаты scoutDueWords — wordId.
  Map<String, Map<String, num>> get scoutStats;
  Future<int> scoutAnswer(String wordId, {required bool correct, DateTime? now});
  List<String> scoutDueWords({
    required List<String> pool,
    DateTime? now,
    int limit = 8,
  });

  // ---------- Босс ----------
  int get bossDoneDay;
  bool isBossReady({DateTime? now});

  /// Отметка победы над боссом (bossDoneDay) и стрик. Баланс не меняет:
  /// награды — только через RewardService (D-01), ненулевые coins/xp —
  /// [ArgumentError].
  Future<void> saveBossVictory({
    required int coins,
    required int xp,
    int? epochDay,
  });

  // ---------- Универсальное хранилище (файлы №12–13 патча) ----------
  /// Читает значение по внутреннему ключу.
  ///
  /// Используется игровыми подсистемами (планировщик повторений,
  /// сервис наград), которым требуется хранить собственную структуру
  /// данных. Для обычных полей лучше применять типизированные методы
  /// ProfileStore.
  Object? rawValue(String key);

  /// Записывает значение по внутреннему ключу.
  Future<void> setRawValue(String key, Object? value);

  // ---------- Очередь повторений ----------
  /// Добавляет слова в очередь повторений (без дублей).
  Future<void> enqueueForReview(List<String> wordIds);

  /// Убирает слово из очереди повторений.
  Future<void> removeFromReviewQueue(String wordId);

  // ---------- Начисление ресурсов (сервис наград) ----------
  /// Добавляет монеты и возвращает новое значение. Отрицательные
  /// значения запрещены: бросает ArgumentError.
  Future<int> addCoins(int amount);

  /// Добавляет опыт и возвращает новое значение. Отрицательные
  /// значения запрещены: бросает ArgumentError.
  Future<int> addXp(int amount);

  /// Идемпотентное применение награды (INC-042, R42-01/04/05).
  ///
  /// Проверяет eventId в авторитетном реестре
  /// [ProfileKeys.processedRewardEvents] и при отсутствии события
  /// записывает одним составным обновлением (putAll): новые XP, новые
  /// монеты и ID события. Повтор того же eventId не меняет баланс и
  /// возвращает applied=false (уже обработано).
  ///
  /// Повреждённый реестр (не список строк) —
  /// [RewardRegistryCorruptedException] без каких-либо записей.
  /// Реестр не обрезается (R42-07, вариант «без удаления»).
  Future<RewardApplicationResult> applyRewardEvent({
    required String eventId,
    required int xp,
    required int coins,
  });

  /// Повторяемое начисление награды без eventId (D-01): реестр не
  /// читается и не пишется, дедупликации нет — каждый вызов начисляет
  /// заново. Критическая секция в общей очереди операций и одна
  /// составная запись (putAll) — как в [applyRewardEvent] (R42-04,
  /// INC-044); другие ключи не затрагиваются (R42-11). Отрицательные
  /// значения — [ArgumentError]; повреждённый баланс —
  /// [RewardBalanceCorruptedException] без сброса данных.
  Future<RewardApplicationResult> applyRepeatableReward({
    required int xp,
    required int coins,
  });
}

/// Результат идемпотентного применения награды (INC-042, R42-08).
///
/// applied=true — награда применена одной согласованной записью;
/// applied=false — событие уже было обработано ранее, баланс не менялся.
class RewardApplicationResult {
  const RewardApplicationResult({
    required this.applied,
    required this.totalXp,
    required this.totalCoins,
  });

  final bool applied;
  final int totalXp;
  final int totalCoins;
}

/// Реестр обработанных событий наград повреждён (INC-042, R42-06).
///
/// Это ошибка читаемости данных, а не сбоя хранилища: профиль НЕ
/// сбрасывается и НЕ очищается, записи не происходит. Данные остаются
/// как есть; восстановление возможно только после устранения повреждения.
class RewardRegistryCorruptedException implements Exception {
  const RewardRegistryCorruptedException(this.message);

  final String message;

  @override
  String toString() => 'RewardRegistryCorruptedException: $message';
}

/// Разбирает реестр обработанных событий наград (INC-042/043).
///
/// - null — ключ отсутствует: событие ещё не было записано, возвращается
///   пустой набор (легитимное начальное состояние, R42-06);
/// - null при СУЩЕСТВУЮЩЕМ ключе ([keyExists] == true) — повреждение
///   (правило INC-043; политика предложена, см. docs/DECISIONS.md);
/// - Iterable — каждый элемент обязан быть строкой; не-String считается
///   повреждением и бросает [RewardRegistryCorruptedException];
/// - элементы нормализуются обрезкой внешних пробелов (RewardEventId,
///   R42-02/R42-12); пустые и пробельные строки отбрасываются,
///   дубликаты схлопываются (M42-05): в реестре каждый ID хранится
///   один раз;
/// - любой другой тип значения — повреждение.
Set<String> decodeRewardRegistry(Object? raw, {bool? keyExists}) {
  if (raw == null) {
    if (keyExists == true) {
      throw const RewardRegistryCorruptedException(
        'Реестр событий наград повреждён: ключ существует, но значение null.',
      );
    }
    return <String>{};
  }
  if (raw is! Iterable) {
    throw const RewardRegistryCorruptedException(
      'Реестр событий наград повреждён: ожидается список строк.',
    );
  }
  final Set<String> result = <String>{};
  for (final Object? item in raw) {
    if (item is! String) {
      throw RewardRegistryCorruptedException(
        'Реестр событий наград повреждён: элемент «$item» не является строкой.',
      );
    }
    final String normalized = item.trim();
    if (normalized.isNotEmpty) result.add(normalized);
  }
  return result;
}

/// Провайдер открытого профильного Box. Перенесён сюда из
/// core/game/game_providers.dart (аудит A3-11): Box — понятие
/// хранилища, а не игрового ядра, и провайдер обязан жить в
/// storage-слое. Приложение переопределяет его в composition root
/// тем же Box, который уже открыт до корневого виджета.
final profileBoxProvider = Provider<Box<dynamic>>((ref) {
  throw StateError(
    'profileBoxProvider не настроен. '
    'Передайте открытый Hive Box через ProviderScope.overrides.',
  );
});

/// Провайдер профиля: приложение получает HiveProfileStore, тесты
/// подставляют свою реализацию через overrideWithValue.
/// Единственный провайдер ProfileStore в приложении (аудит A3-11):
/// и экраны, и игровое ядро получают один и тот же экземпляр.
final profileStoreProvider = Provider<ProfileStore>((ref) {
  return HiveProfileStore(ref.watch(profileBoxProvider));
});
