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

  /// Награда за первый полный диалог уровня. Повтор — без награды.
  Future<void> awardDialog(int level, {required int coins, required int xp});

  // ---------- Прогресс уровней ----------
  List<String> get legendaryWords;
  int sessionsDoneFor(int level);
  int starsFor(int level);
  int bestScoreFor(int level, int session);
  int trainingBestFor(String mode, int level);
  Future<void> markSessionDone(int level, int session);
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

  /// Итог тренировки: монеты, опыт и рекорд — без продвижения
  /// по сессиям и звёздам уровня.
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
  List<String> get favorites;
  Future<void> toggleFavorite(String en);
  List<String> get repeats;
  Future<void> addRepeatWord(String en);
  Future<void> removeRepeatWord(String en);

  // ---------- Разведка: интервальное повторение (SM-2) ----------
  Map<String, Map<String, num>> get scoutStats;
  Future<int> scoutAnswer(String en, {required bool correct, DateTime? now});
  List<String> scoutDueWords({
    required List<String> pool,
    DateTime? now,
    int limit = 8,
  });

  // ---------- Босс ----------
  int get bossDoneDay;
  bool isBossReady({DateTime? now});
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
}

/// Провайдер профиля: приложение получает HiveProfileStore, тесты
/// подставляют свою реализацию через overrideWithValue.
final profileStoreProvider = Provider<ProfileStore>((ref) {
  return HiveProfileStore(Hive.box(ProfileKeys.profileBoxName));
});
