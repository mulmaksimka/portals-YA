import 'dart:io';
import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive_flutter/hive_flutter.dart';

import 'package:portals/app.dart';
import 'package:portals/core/dictionary/dictionary_service.dart';
import 'package:portals/core/game/reward_service.dart';
import 'package:portals/core/speech/speech_service.dart';
import 'package:portals/core/storage/profile_migrations.dart';
import 'package:portals/core/storage/in_memory_profile_store.dart';
import 'package:portals/core/time/calendar_policy.dart';
import 'package:portals/core/storage/profile_keys.dart';
import 'package:portals/core/storage/profile_store.dart';
import 'package:portals/core/time/game_days.dart';
import 'package:portals/core/time/streaks.dart';
import 'package:portals/data/content/content_repository.dart';
import 'package:portals/data/content/village_content_provider.dart';
import 'package:portals/features/worlds/village/session_outcome.dart';
import 'package:portals/core/statistics/learning_activity_record.dart';
import 'package:portals/features/statistics/learning_activity_history.dart';
import 'package:portals/features/worlds/village/session_result_screen.dart';
import 'package:portals/features/worlds/village/sniper_screen.dart';
import 'package:portals/features/worlds/village/training_widgets.dart';
import 'package:portals/features/dictionary/repeat_game_screen.dart';
import 'package:portals/features/hero/hero_progress.dart';
import 'package:portals/features/hero/hero_screen.dart';
import 'package:portals/features/worlds/boss/boss_screen.dart';
import 'package:portals/features/worlds/scout/scout_screen.dart';
import 'package:portals/features/worlds/village/village_level_screen.dart';
import 'package:portals/features/worlds/world_map_screen.dart';
import 'package:portals/features/home/home_shell.dart';
import 'package:portals/features/worlds/world_info.dart';
import 'package:portals/features/profile/profile_screen.dart';
import 'package:portals/features/settings/settings_screen.dart';

/// Фейковое хранилище профиля в памяти.
///
/// Оно заменяет настоящий Hive в виджет-тестах: внутри testWidgets
/// реальный файловый ввод-вывод не выполняется (тестовая зона
/// «замораживает» асинхронность), поэтому await на записи в бокс
/// зависал до таймаута. Подменяем провайдер — и тесты становятся
/// быстрыми и предсказуемыми.
/// Фейковый словарь: всегда отдаёт транскрипцию и не играет аудио.
class FakeDictionaryService extends DictionaryService {
  FakeDictionaryService(super.profile);

  @override
  Future<DictionaryEntry?> lookup(String word) async =>
      const DictionaryEntry(word: 'test', phonetic: '/tɛst/', audioUrl: 'x');

  @override
  Future<bool> playPronunciation(String word) async => false;
}

class FakeProfileStore implements ProfileStore {
  FakeProfileStore({
    this.placementDone = false,
    this.level = 'A1',
    int sessionsDoneLevel1 = 0,
    this.shadowOn = true,
  }) {
    if (sessionsDoneLevel1 > 0) {
      _done[1] = sessionsDoneLevel1;
    }
  }

  @override
  bool placementDone;

  @override
  String level;

  @override
  int coins = 0;

  @override
  int xp = 0;

  @override
  bool soundOn = true;

  /// D-01: имитация сбоя записи награды (для проверки экранной ветки
  /// SnackBar: прогресс не пишется, повтор безопасен).
  bool failRewardWrite = false;

  @override
  Future<void> setSoundOn(bool value) async {
    soundOn = value;
  }

  @override
  bool voiceOn = true;

  @override
  Future<void> setVoiceOn(bool value) async {
    voiceOn = value;
  }

  @override
  bool shadowOn = true;

  @override
  Future<void> setShadowOn(bool value) async {
    shadowOn = value;
  }

  // Стрик: серия дней с тренировками.
  StreakState _streak = StreakState.empty;

  @override
  StreakState get streak => _streak;

  /// Отмечает тренировку сегодня — как это делает настоящий ProfileStore.
  void touchStreak() {
    _streak = streakAfter(_streak, dayIndexUtc(DateTime.now()));
  }

  // Ежедневное напоминание.
  @override
  bool reminderOn = false;

  @override
  Future<void> setReminderOn(bool value) async {
    reminderOn = value;
  }

  @override
  int reminderHour = 20;

  @override
  int reminderMinute = 0;

  @override
  Future<void> setReminderTime(int hour, int minute) async {
    reminderHour = hour;
    reminderMinute = minute;
  }

  final Set<String> _inventory = <String>{};

  @override
  List<String> get inventory => List.of(_inventory);

  @override
  Future<bool> addLootItem(String id) async {
    if (_inventory.contains(id)) return false;
    _inventory.add(id);
    return true;
  }

  @override
  int bossDoneDay = 0;

  @override
  bool isBossReady({DateTime? now}) {
    final DateTime at = now ?? DateTime.now();
    final int today =
        at.millisecondsSinceEpoch ~/ Duration.millisecondsPerDay;
    return today - bossDoneDay >= 7;
  }

  @override
  Future<void> saveBossVictory({
    required int coins,
    required int xp,
    int? epochDay,
  }) {
    _rejectNonZeroReward(coins, xp);
    return _doSaveBossVictory(epochDay: epochDay);
  }

  Future<void> _doSaveBossVictory({int? epochDay}) async {
    bossDoneDay = epochDay ??
        DateTime.now().millisecondsSinceEpoch ~/ Duration.millisecondsPerDay;
    touchStreak();
  }

  final Map<String, Map<String, num>> _scout = <String, Map<String, num>>{};

  /// Когда true — у всех слов срок ещё не пришёл (для теста экрана отдыха).
  bool scoutAllFresh = false;

  @override
  Map<String, Map<String, num>> get scoutStats =>
      <String, Map<String, num>>{
        for (final MapEntry<String, Map<String, num>> e in _scout.entries)
          e.key: Map<String, num>.of(e.value),
      };

  @override
  Future<int> scoutAnswer(
    String en, {
    required bool correct,
    DateTime? now,
  }) async {
    final DateTime at = now ?? DateTime.now();
    final int today =
        at.millisecondsSinceEpoch ~/ Duration.millisecondsPerDay;
    final Map<String, num> prev = _scout[en] ??
        <String, num>{'n': 0, 'ef': 2.5, 'iv': 0, 'due': 0};
    int n = prev['n']!.toInt();
    int iv;
    if (correct) {
      n += 1;
      if (n == 1) {
        iv = 1;
      } else if (n == 2) {
        iv = 3;
      } else if (n == 3) {
        iv = 6;
      } else {
        iv = (prev['iv']!.toInt() * prev['ef']!.toDouble()).round();
      }
    } else {
      n = 0;
      iv = 1;
    }
    _scout[en] = {
      'n': n,
      'ef': correct ? prev['ef']!.toDouble() + 0.05 : 1.3,
      'iv': iv,
      'due': today + iv,
    };
    return iv;
  }

  @override
  List<String> scoutDueWords({
    required List<String> pool,
    DateTime? now,
    int limit = 8,
  }) {
    if (scoutAllFresh) return const <String>[];
    final DateTime at = now ?? DateTime.now();
    final int today =
        at.millisecondsSinceEpoch ~/ Duration.millisecondsPerDay;
    final List<String> due = <String>[
      for (final String en in pool)
        if (!_scout.containsKey(en) || _scout[en]!['due']!.toInt() <= today) en,
    ];
    return due.length > limit ? due.sublist(0, limit) : due;
  }

  final List<int> _dialogsDone = <int>[];

  @override
  bool isDialogDone(int level) => _dialogsDone.contains(level);

  @override
  Future<void> markDialogDone(int level) async {
    if (!_dialogsDone.contains(level)) {
      _dialogsDone.add(level);
    }
  }

  /// D-01: контракт совпадает с ProfileLogic — бросок синхронный,
  /// до любых записей (см. тесты R3 про expectLater).
  void _rejectNonZeroReward(int coins, int xp) {
    if (coins != 0 || xp != 0) {
      throw ArgumentError(
        'Награды начисляются только через RewardService (D-01): '
        'параметры начисления должны быть нулевыми.',
      );
    }
  }

  @override
  Future<void> awardDialog(
    int level, {
    required int coins,
    required int xp,
  }) {
    _rejectNonZeroReward(coins, xp);
    return _doAwardDialog(level);
  }

  Future<void> _doAwardDialog(int level) async {
    if (isDialogDone(level)) return;
    await markDialogDone(level);
    touchStreak();
  }

  final List<String> _favorites = <String>[];

  @override
  List<String> get favorites => List.of(_favorites);

  @override
  Future<void> toggleFavorite(String en) async {
    if (_favorites.contains(en)) {
      _favorites.remove(en);
    } else {
      _favorites.add(en);
    }
  }

  final List<String> _repeats = <String>[];

  @override
  List<String> get repeats => List.of(_repeats);

  @override
  Future<void> addRepeatWord(String en) async {
    if (!_repeats.contains(en)) {
      _repeats.add(en);
    }
  }

  @override
  Future<void> removeRepeatWord(String en) async {
    _repeats.remove(en);
  }

  /// Сид для тестов: слова сразу в повторении.
  void seedRepeats(List<String> words) => _repeats.addAll(words);

  @override
  List<String> legendaryWords = <String>[];

  final Map<int, int> _stars = <int, int>{};
  final Map<int, int> _done = <int, int>{};
  final Map<String, int> _best = <String, int>{};
  final Map<String, int> _trainBest = <String, int>{};

  @override
  int trainingBestFor(String mode, int level) =>
      _trainBest['$mode:$level'] ?? 0;

  @override
  Future<void> saveTrainingResult({
    required String mode,
    required int level,
    required int score,
    required int earnedCoins,
    required int earnedXp,
  }) {
    _rejectNonZeroReward(earnedCoins, earnedXp);
    return _doSaveTrainingResult(
      mode: mode,
      level: level,
      score: score,
    );
  }

  Future<void> _doSaveTrainingResult({
    required String mode,
    required int level,
    required int score,
  }) async {
    final String key = '$mode:$level';
    if (score > trainingBestFor(mode, level)) {
      _trainBest[key] = score;
    }
    touchStreak();
  }

  @override
  int sessionsDoneFor(int level) => _done[level] ?? 0;

  @override
  int starsFor(int level) => _stars[level] ?? 0;

  @override
  int bestScoreFor(int level, int session) => _best['$level:$session'] ?? 0;

  @override
  Future<void> markSessionDone(int level, int session) async {
    if (session > sessionsDoneFor(level)) {
      _done[level] = session;
    }
  }

  @override
  Future<void> savePlacement(String newLevel) async {
    placementDone = true;
    level = newLevel;
  }

  @override
  Future<void> resetPlacement() async {
    placementDone = false;
  }

  @override
  Future<void> saveLevelResult({
    required int level,
    required int session,
    required int score,
    required int earnedCoins,
    required int earnedXp,
    required bool isCheck,
    required int stars,
    required String? legendaryWord,
  }) {
    _rejectNonZeroReward(earnedCoins, earnedXp);
    return _doSaveLevelResult(
      level: level,
      session: session,
      score: score,
      isCheck: isCheck,
      stars: stars,
      legendaryWord: legendaryWord,
    );
  }

  Future<void> _doSaveLevelResult({
    required int level,
    required int session,
    required int score,
    required bool isCheck,
    required int stars,
    required String? legendaryWord,
  }) async {
    if (isCheck) {
      _stars[level] = max(starsFor(level), stars);
    } else {
      await markSessionDone(level, session);
    }
    final String bestKey = '$level:$session';
    if (score > bestScoreFor(level, session)) {
      _best[bestKey] = score;
    }
    if (legendaryWord != null && !legendaryWords.contains(legendaryWord)) {
      legendaryWords = List.of(legendaryWords)..add(legendaryWord);
    }
    touchStreak();
  }

  // ---------- Универсальное хранилище, очередь повторений, награды ----------
  final Map<String, Object?> _raw = <String, Object?>{};

  @override
  Object? rawValue(String key) => _raw[key];

  @override
  Future<void> setRawValue(String key, Object? value) async {
    _raw[key] = value;
  }

  final List<String> _reviewQueue = <String>[];

  @override
  Future<void> enqueueForReview(List<String> wordIds) async {
    for (final String raw in wordIds) {
      final String id = raw.trim();
      if (id.isNotEmpty && !_reviewQueue.contains(id)) {
        _reviewQueue.add(id);
      }
    }
  }

  @override
  Future<void> removeFromReviewQueue(String wordId) async {
    _reviewQueue.remove(wordId);
  }

  /// Текущая очередь повторений — для проверок в тестах.
  List<String> get reviewQueue => List.of(_reviewQueue);

  @override
  Future<int> addCoins(int amount) async {
    if (amount < 0) {
      throw ArgumentError.value(amount, 'amount', 'Не может быть отрицательным');
    }
    coins += amount;
    return coins;
  }

  @override
  Future<int> addXp(int amount) async {
    if (amount < 0) {
      throw ArgumentError.value(amount, 'amount', 'Не может быть отрицательным');
    }
    xp += amount;
    return xp;
  }

  final int _maxRewardTotal = 0x7FFFFFFF;

  @override
  Future<RewardApplicationResult> applyRewardEvent({
    required String eventId,
    required int xp,
    required int coins,
  }) async {
    if (xp < 0) {
      throw ArgumentError.value(xp, 'xp', 'Не может быть отрицательным');
    }
    if (coins < 0) {
      throw ArgumentError.value(coins, 'coins', 'Не может быть отрицательным');
    }
    if (failRewardWrite) {
      throw Exception('write fail: reward (fake)');
    }
    final Set<String> processed =
        decodeRewardRegistry(_raw[ProfileKeys.processedRewardEvents]);
    if (processed.contains(eventId)) {
      return RewardApplicationResult(
        applied: false,
        totalXp: this.xp,
        totalCoins: this.coins,
      );
    }
    if (this.xp + xp > _maxRewardTotal || this.coins + coins > _maxRewardTotal) {
      throw ArgumentError.value(xp, 'xp', 'Баланс превысил допустимый максимум');
    }
    this.xp += xp;
    this.coins += coins;
    _raw[ProfileKeys.processedRewardEvents] =
        <String>[...processed, eventId];
    return RewardApplicationResult(
      applied: true,
      totalXp: this.xp,
      totalCoins: this.coins,
    );
  }

  @override
  Future<RewardApplicationResult> applyRepeatableReward({
    required int xp,
    required int coins,
  }) async {
    if (xp < 0) {
      throw ArgumentError.value(xp, 'xp', 'Не может быть отрицательным');
    }
    if (coins < 0) {
      throw ArgumentError.value(coins, 'coins', 'Не может быть отрицательным');
    }
    if (this.xp + xp > _maxRewardTotal || this.coins + coins > _maxRewardTotal) {
      throw ArgumentError.value(xp, 'xp', 'Баланс превысил допустимый максимум');
    }
    if (failRewardWrite) {
      throw Exception('write fail: reward (fake)');
    }
    this.xp += xp;
    this.coins += coins;
    return RewardApplicationResult(
      applied: true,
      totalXp: this.xp,
      totalCoins: this.coins,
    );
  }
}

late final VillageContent villageContent;
late final List<VillageLevelWords> villageLevels;

void main() {
  setUpAll(() async {
    // Для юнит-теста ProfileStore нужен настоящий Hive во временной папке.
    // В виджет-тестах Hive больше не используется совсем.
    Hive.init(Directory.systemTemp.createTempSync('portals_test').path);
    await Hive.openBox('profile');
    // Реальный контент Деревни из assets/data — единственный источник истины.
    TestWidgetsFlutterBinding.ensureInitialized();
    villageContent = await loadVillageContent();
    villageLevels = villageContent.levels;
  });

  test('ProfileStore сохраняет и сбрасывает результат теста уровня', () async {
    final store = HiveProfileStore(Hive.box('profile'));

    expect(store.placementDone, isFalse);
    expect(store.level, 'A1');

    await store.savePlacement('B1');
    expect(store.placementDone, isTrue);
    expect(store.level, 'B1');

    await store.resetPlacement();
    expect(store.placementDone, isFalse);
  });

  test('ProfileStore хранит прогресс уровней, монеты и звёзды', () async {
    final store = HiveProfileStore(Hive.box('profile'));

    await store.markSessionDone(1, 1);
    expect(store.sessionsDoneFor(1), 1);

    // D-01: награды через RewardService, прогресс — отдельно (без
    // начисления; ненулевые earnedCoins/earnedXp запрещены).
    final RewardService rewards = RewardService(store);
    await rewards.grantRepeatable(xp: 73, coins: 130);
    await store.saveLevelResult(
      level: 1,
      session: 4,
      score: 220,
      earnedCoins: 0,
      earnedXp: 0,
      isCheck: true,
      stars: 2,
      legendaryWord: 'lantern',
    );

    expect(store.coins, 130);
    expect(store.xp, 73);
    expect(store.starsFor(1), 2);
    expect(store.bestScoreFor(1, 4), 220);
    expect(store.legendaryWords, contains('lantern'));

    // Второй чек с меньшим результатом не ухудшает звёзды и рекорд.
    await rewards.grantRepeatable(xp: 30, coins: 45);
    await store.saveLevelResult(
      level: 1,
      session: 4,
      score: 90,
      earnedCoins: 0,
      earnedXp: 0,
      isCheck: true,
      stars: 1,
      legendaryWord: 'lantern',
    );
    expect(store.starsFor(1), 2);
    expect(store.bestScoreFor(1, 4), 220);
    expect(store.coins, 175);
    expect(store.legendaryWords.length, 1);

    // Диалоговый квест: награда только за первый полный разговор
    // (идемпотентное событие dialog:first:<level>).
    expect(store.isDialogDone(1), isFalse);
    await rewards.grant(
      eventId: 'dialog:first:1',
      reward: const Reward(xp: 20, coins: 30),
    );
    await store.markDialogDone(1);
    expect(store.isDialogDone(1), isTrue);
    expect(store.coins, 205);
    // Повтор диалога: экран пропускает grant, отметка уже стоит.
    await store.markDialogDone(1);
    expect(store.coins, 205);
  });

  test('Подсказка голоса называет движок по имени пакета', () {
    expect(SpeechService.engineName('com.google.android.tts'), 'Google TTS');
    expect(SpeechService.engineName('com.github.olga_yakovleva.rhvoice.android'),
        'RHVoice');
    expect(SpeechService.engineName('org.woheller69.ttsengine'), 'SherpaTTS');
    // Незнакомый движок — показываем пакет как есть, чтобы по нему
    // можно было найти приложение на телефоне.
    expect(SpeechService.engineName('com.example.custom.tts'),
        'com.example.custom.tts');
  });

  testWidgets(
    'Сплэш показывает название игры и при пройденном тесте открывает карту миров',
    (WidgetTester tester) async {
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            profileStoreProvider
                .overrideWithValue(FakeProfileStore(placementDone: true)),
          ],
          child: const PortalsApp(),
        ),
      );

      // Заставка — анимированная: фон-сцена + собирающийся логотип,
      // поэтому проверяем наличие арта и версии сборки.
      expect(find.byType(Image), findsWidgets);
      // Версия показывается на заставке — сразу видно, какая сборка стоит.
      expect(find.text('v0.19.76'), findsOneWidget);

      // Хореография заставки длится 5.2 секунды, после этого — переход.
      await tester.pump(const Duration(seconds: 5, milliseconds: 400));
      await tester.pump(const Duration(milliseconds: 500));

      expect(find.text('Порталы'), findsOneWidget);
    },
  );

  testWidgets(
    'Без пройденного теста сплэш ведёт на портал-квест',
    (WidgetTester tester) async {
      await tester.pumpWidget(
        ProviderScope(
          overrides: [profileStoreProvider.overrideWithValue(FakeProfileStore())],
          child: const PortalsApp(),
        ),
      );

      // Хореография заставки длится 5.2 секунды, после этого — переход.
      await tester.pump(const Duration(seconds: 5, milliseconds: 400));
      await tester.pump(const Duration(milliseconds: 500));

      expect(find.text('Хранитель порталов'), findsOneWidget);
    },
  );

  testWidgets(
    'Карта миров открывает Деревню новичков',
    (WidgetTester tester) async {
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            profileStoreProvider
                .overrideWithValue(FakeProfileStore(placementDone: true)),
          ],
          child: const PortalsApp(),
        ),
      );

      // Заставка длится 5.2 секунды: доводим таймер перехода.
      await tester.pump(const Duration(seconds: 5, milliseconds: 400));
      await tester.pump(const Duration(milliseconds: 500));

      await tester.tap(find.text('Деревня новичков'));
      await tester.pump(const Duration(milliseconds: 700));
      // Ещё один кадр: переход маршрута завершается в первом кадре,
      // а обновление оверлея навигатора происходит в следующем — без
      // этого кадра виджеты Деревни остаются «за кулисами» (offstage)
      // и find.text их не находит.
      await tester.pump();

      expect(find.text('Сессия 1'), findsOneWidget);
      expect(find.text('Финальный чек'), findsOneWidget);
      // Заголовок «Уровень 1» + чип выбора уровня.
      expect(find.text('Уровень 1'), findsNWidgets(2));
    },
  );

  testWidgets(
    'На карте нет тумблера звука — настройка только в «Настройках»',
    (WidgetTester tester) async {
      final FakeProfileStore fake = FakeProfileStore(placementDone: true);
      await tester.pumpWidget(
        ProviderScope(
          overrides: [profileStoreProvider.overrideWithValue(fake)],
          child: const PortalsApp(),
        ),
      );

      // Заставка длится 5.2 секунды: доводим таймер перехода.
      await tester.pump(const Duration(seconds: 5, milliseconds: 400));
      await tester.pump(const Duration(milliseconds: 500));

      expect(find.text('Порталы'), findsOneWidget);
      // Тумблера звука в шапке больше нет: он дублировал настройку
      // из «Настроек». Остаётся настройка «Звуки игры» в «Настройках».
      expect(find.byIcon(Icons.volume_up), findsNothing);
      // Кнопки «Герой» и «Перепройти тест» на месте.
      expect(find.byIcon(Icons.backpack), findsOneWidget);
      expect(find.byIcon(Icons.restart_alt), findsOneWidget);
    },
  );

  testWidgets(
    'Слово можно прослушать в аркадном спринте',
    (WidgetTester tester) async {
      final FakeProfileStore fake = FakeProfileStore(placementDone: true);
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
          profileStoreProvider.overrideWithValue(fake),
            villageContentProvider.overrideWith((ref) => Future.value(villageContent)),
        ],
          child: const PortalsApp(),
        ),
      );

      // Заставка длится 5.2 секунды: доводим таймер перехода.
      await tester.pump(const Duration(seconds: 5, milliseconds: 400));
      await tester.pump(const Duration(milliseconds: 500));

      await tester.tap(find.text('Деревня новичков'));
      await tester.pump(const Duration(milliseconds: 700));
      await tester.pump();

      // Открываем первую сессию: сначала доводим переход,
      // затем ждём, пока карточка долетит до центра экрана.
      await tester.tap(find.text('Сессия 1'));
      await tester.pump(const Duration(milliseconds: 700));
      await tester.pump(const Duration(milliseconds: 2300));
      await tester.pump();

      // Кнопка прослушивания есть на карточке слова.
      expect(
          find.byKey(const ValueKey<String>('speakWord')), findsOneWidget);

      // Тап по кнопке не должен ломать игру: в тестовой среде TTS
      // недоступен, но сервис молча проглатывает такие ошибки.
      await tester.tap(find.byKey(const ValueKey<String>('speakWord')));
      await tester.pump();
      expect(
          find.byKey(const ValueKey<String>('speakWord')), findsOneWidget);
    },
  );

  testWidgets(
    'Озвучку в спринте можно выключить отдельной кнопкой',
    (WidgetTester tester) async {
      final FakeProfileStore fake = FakeProfileStore(placementDone: true);
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
          profileStoreProvider.overrideWithValue(fake),
            villageContentProvider.overrideWith((ref) => Future.value(villageContent)),
        ],
          child: const PortalsApp(),
        ),
      );

      // Заставка длится 5.2 секунды: доводим таймер перехода.
      await tester.pump(const Duration(seconds: 5, milliseconds: 400));
      await tester.pump(const Duration(milliseconds: 500));

      await tester.tap(find.text('Деревня новичков'));
      await tester.pump(const Duration(milliseconds: 700));
      await tester.pump();

      await tester.tap(find.text('Сессия 1'));
      await tester.pump(const Duration(milliseconds: 700));
      // Дозреваем переход: иначе шапка ещё в сдвинутом снапшоте M3
      // и тап по кнопкам у правого края промахивается.
      await tester.pump(const Duration(milliseconds: 500));
      await tester.pump();

      // Отдельный тумблер озвучки в шапке спринта.
      expect(
          find.byKey(const ValueKey<String>('voiceToggle')), findsOneWidget);

      await tester.tap(find.byKey(const ValueKey<String>('voiceToggle')));
      await tester.pump();

      expect(find.byIcon(Icons.volume_off), findsOneWidget);
      expect(fake.voiceOn, isFalse);
    },
  );

  testWidgets(
    'Диалоговый квест можно пройти и получить награду',
    (WidgetTester tester) async {
      final FakeProfileStore fake = FakeProfileStore(
        placementDone: true,
        sessionsDoneLevel1: 1,
      );
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            profileStoreProvider.overrideWithValue(fake),
villageContentProvider.overrideWith((ref) => Future.value(villageContent)),
          ],
          child: const PortalsApp(),
        ),
      );

      // Заставка длится 5.2 секунды: доводим таймер перехода.
      await tester.pump(const Duration(seconds: 5, milliseconds: 400));
      await tester.pump(const Duration(milliseconds: 500));

      await tester.tap(find.text('Деревня новичков'));
      await tester.pump(const Duration(milliseconds: 700));
      await tester.pump();

      await tester.tap(find.text('Диалог: Рынок'));
      await tester.pump(const Duration(milliseconds: 700));
      await tester.pump();

      // Шаг 1: NPC говорит по-английски.
      expect(find.textContaining('bread, water and milk'), findsOneWidget);

      // Ошибка не наказывается: подсказка предлагает попробовать снова.
      await tester.tap(find.text('My cat is big.'));
      await tester.pump();
      expect(find.textContaining('другого ответа'), findsOneWidget);

      // Шаг 1: верная реплика.
      await tester.tap(find.text('I want bread, please.'));
      await tester.pump();
      await tester.pump();
      expect(find.textContaining('Ten coins, please'), findsOneWidget);

      // История длинная — докручиваем список к варианту оплаты.
      await tester.dragUntilVisible(
        find.text('Here is the money. Thank you!'),
        find.byKey(const ValueKey<String>('dialogList')),
        const Offset(0, -120),
      );
      await tester.pump();
      await tester.tap(find.text('Here is the money. Thank you!'));
      await tester.pump();
      await tester.pump();
      expect(find.textContaining('Do you want milk too'), findsOneWidget);

      // История длинная — докручиваем список к вариантам ответа.
      await tester.dragUntilVisible(
        find.text('Yes, milk and water, please.'),
        find.byKey(const ValueKey<String>('dialogList')),
        const Offset(0, -120),
      );
      await tester.pump();
      await tester.tap(find.text('Yes, milk and water, please.'));
      await tester.pump();
      await tester.pump();
      expect(find.textContaining('Good shopping! See you!'), findsOneWidget);

      await tester.dragUntilVisible(
        find.text('Bye! See you!'),
        find.byKey(const ValueKey<String>('dialogList')),
        const Offset(0, -120),
      );
      await tester.pump();
      await tester.tap(find.text('Bye! See you!'));
      await tester.pump();
      await tester.pump();

      // Награда за первый полный разговор.
      expect(find.text('Разговор состоялся!'), findsOneWidget);
      expect(fake.isDialogDone(1), isTrue);
      expect(fake.coins, 30);
    },
  );

  testWidgets(
    'Кнопка «Пропустить» сохраняет старт и открывает карту',
    (WidgetTester tester) async {
      final FakeProfileStore fake = FakeProfileStore();
      await tester.pumpWidget(
        ProviderScope(
          overrides: [profileStoreProvider.overrideWithValue(fake)],
          child: const PortalsApp(),
        ),
      );

      // Заставка длится 5.2 секунды: доводим таймер перехода.
      await tester.pump(const Duration(seconds: 5, milliseconds: 400));
      await tester.pump(const Duration(milliseconds: 500));

      await tester.tap(find.text('Войти в портал'));
      // Сразу один кадр без времени: переход стартует с нуля, иначе
      // снапшот перехода Material 3 оставляет экран сдвинутым и тап
      // по «Пропустить» промахивается.
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 700));
      await tester.pump();
      expect(find.text('Портал-квест'), findsOneWidget);

      await tester.tap(find.text('Пропустить'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 700));
      await tester.pump();

      expect(find.text('Порталы'), findsOneWidget);
      expect(fake.placementDone, isTrue);
      expect(fake.level, 'A1');
    },
  );

  test('Словарь: ответ API разбирается в транскрипцию и аудио', () {
    final dynamic json = <dynamic>[<String, dynamic>{
      'word': 'bread',
      'phonetic': '/brɛd/',
      'phonetics': <dynamic>[
        <String, dynamic>{'text': '/brɛd/', 'audio': ''},
        <String, dynamic>{
          'text': '/brɛd/',
          'audio':
              'https://api.dictionaryapi.dev/media/pronunciations/en/bread-us.mp3',
        },
      ],
      'meanings': <dynamic>[],
    }];

    final DictionaryEntry? entry = DictionaryService.parseEntry(json, 'bread');
    expect(entry, isNotNull);
    expect(entry!.phonetic, '/brɛd/');
    expect(entry.audioUrl, endsWith('bread-us.mp3'));
  });

  test('Словарь: без аудио и транскрипции — null, игра не ломается', () {
    final dynamic json = <dynamic>[<String, dynamic>{
      'word': 'xyzzy',
      'meanings': <dynamic>[],
    }];
    expect(DictionaryService.parseEntry(json, 'xyzzy'), isNull);
    expect(DictionaryService.parseEntry(<dynamic>[], 'xyzzy'), isNull);
    expect(DictionaryService.parseEntry(<String, dynamic>{}, 'xyzzy'), isNull);
  });

  testWidgets(
    'На экране результата показывается транскрипция слов',
    (WidgetTester tester) async {      final FakeProfileStore fake = FakeProfileStore(placementDone: true);
      const SessionOutcome outcome = SessionOutcome(
        level: 1,
        session: 1,
        isCheck: false,
        score: 100,
        previousBest: 60,
        correctCount: 1,
        totalCount: 2,
        bestCombo: 1,
        coins: 30,
        xp: 20,
        stars: null,
        rounds: <RoundLog>[
          RoundLog(en: 'bread', ru: 'хлеб', isNew: true, correct: true),
          RoundLog(en: 'water', ru: 'вода', isNew: false, correct: false),
        ],
      );

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            profileStoreProvider.overrideWithValue(fake),
            dictionaryServiceProvider
                .overrideWithValue(FakeDictionaryService(fake)),
          ],
          child: MaterialApp(
            home: SessionResultScreen(
              world: worlds.first,
              outcome: outcome,
            ),
          ),
        ),
      );
      await tester.pump();
      await tester.pump();

      expect(find.text('bread — хлеб'), findsOneWidget);
      expect(find.text('water — вода'), findsOneWidget);
      // Фейковый словарь возвращает одну транскрипцию для всех слов.
      expect(find.textContaining('/tɛst/'), findsNWidgets(2));
    },
  );

  test('ProfileStore хранит рекорды тренировок и настройку Тени', () async {
    final store = HiveProfileStore(Hive.box('profile'));

    expect(store.trainingBestFor('sniper', 1), 0);
    expect(store.shadowOn, isTrue);

    final RewardService rewards = RewardService(store);
    await rewards.grantRepeatable(xp: 166, coins: 250);
    await store.saveTrainingResult(
      mode: 'sniper',
      level: 1,
      score: 500,
      earnedCoins: 0,
      earnedXp: 0,
    );
    expect(store.trainingBestFor('sniper', 1), 500);

    // Слабый повтор не ухудшает рекорд, но награда начисляется заново
    // (повторяемое событие, D-01).
    await rewards.grantRepeatable(xp: 100, coins: 150);
    await store.saveTrainingResult(
      mode: 'sniper',
      level: 1,
      score: 300,
      earnedCoins: 0,
      earnedXp: 0,
    );
    expect(store.trainingBestFor('sniper', 1), 500);
    // Баланс box общий для Hive-тестов — не привязываем ожидания к порядку
    // тестов; начисление проверено выше и в тесте «ProfileStore хранит
    // прогресс уровней».

    await store.setShadowOn(false);
    expect(store.shadowOn, isFalse);
  });

  test('Инвентарь: предмет добавляется один раз, повтор отклоняется', () async {
    final store = HiveProfileStore(Hive.box('profile'));

    expect(store.inventory, isEmpty);
    expect(await store.addLootItem('torch'), isTrue);
    expect(await store.addLootItem('torch'), isFalse);
    expect(store.inventory, contains('torch'));
    expect(store.inventory.length, 1);
  });

  test('Босс доступен раз в неделю, победа отмечается в профиле', () async {
    final store = HiveProfileStore(Hive.box('profile'));

    // Босс, который не побеждали, всегда доступен.
    expect(store.isBossReady(now: DateTime.now()), isTrue);

    final int coinsBefore = store.coins;
    const int dayT = 1000;
    // D-01: награда босса — идемпотентное событие, отметка дня — отдельно.
    await RewardService(store).grant(
      eventId: 'boss:victory:$dayT',
      reward: const Reward(xp: 150, coins: 200),
    );
    await store.saveBossVictory(coins: 0, xp: 0, epochDay: dayT);
    expect(store.coins, coinsBefore + 200);
    expect(store.bossDoneDay, dayT);

    // Три дня спустя босс ещё недоступен, через неделю — доступен.
    expect(
      store.isBossReady(
          now: DateTime.fromMillisecondsSinceEpoch((dayT + 3) * Duration.millisecondsPerDay)),
      isFalse,
    );
    expect(
      store.isBossReady(
          now: DateTime.fromMillisecondsSinceEpoch((dayT + 7) * Duration.millisecondsPerDay)),
      isTrue,
    );
  });

  test('Уровень героя считается от опыта, звание меняется редко', () {
    expect(heroLevelFor(0), 1);
    expect(heroLevelFor(99), 1);
    expect(heroLevelFor(100), 2);
    expect(heroLevelFor(250), 3);
    expect(heroLevelXpProgress(250), 50);

    expect(heroRankFor(1), 'Новичок');
    expect(heroRankFor(3), 'Искатель');
    expect(heroRankFor(5), 'Странник');
    expect(heroRankFor(7), 'Хранитель порталов');
  });

  testWidgets(
    'Герой: уровень, прогресс и сумка с лутом',
    (WidgetTester tester) async {
      final FakeProfileStore fake = FakeProfileStore(placementDone: true);
      fake.xp = 250;
      fake.coins = 120;
      await fake.addLootItem('torch');
      await fake.addLootItem('compass');

      await tester.pumpWidget(
        ProviderScope(
          overrides: [profileStoreProvider.overrideWithValue(fake)],
          child: const MaterialApp(home: HeroScreen()),
        ),
      );
      await tester.pump();

      expect(find.text('Уровень 3'), findsOneWidget);
      expect(find.text('Искатель'), findsOneWidget);
      expect(find.textContaining('Факел путника'), findsOneWidget);
      expect(find.textContaining('Лунный компас'), findsOneWidget);
      expect(find.textContaining('Сумка пуста'), findsNothing);
    },
  );

  testWidgets(
    'Герой: пустая сумка показывает подсказку про рейд',
    (WidgetTester tester) async {
      final FakeProfileStore fake = FakeProfileStore(placementDone: true);
      fake.xp = 40;

      await tester.pumpWidget(
        ProviderScope(
          overrides: [profileStoreProvider.overrideWithValue(fake)],
          child: const MaterialApp(home: HeroScreen()),
        ),
      );
      await tester.pump();

      expect(find.text('Уровень 1'), findsOneWidget);
      expect(find.text('Новичок'), findsOneWidget);
      expect(find.textContaining('Сумка пуста'), findsOneWidget);
    },
  );

  /// Находит на экране английское слово текущего тренировочного раунда.
  SprintWord? shownTrainingWord() {
    for (final SprintWord word in villageLevels[0].allWords) {
      if (find.text(word.en).evaluate().isNotEmpty) {
        return word;
      }
    }
    return null;
  }

  /// Возвращает текст любого неверного варианта на экране.
  String wrongOption(WidgetTester tester, String correctRu) {
    final Finder chips = find.byType(AnswerChip);
    for (int i = 0; i < chips.evaluate().length; i++) {
      final AnswerChip chip = tester.widget<AnswerChip>(chips.at(i));
      if (chip.label != correctRu) {
        return chip.label;
      }
    }
    throw StateError('Неверный вариант не найден');
  }

  /// Тапает по мишени снайпера, когда её центр на экране: с wrap-around
  /// мишени уходят за край — ждём их возвращения (до 20 тиков).
  Future<void> tapVisibleSniperTarget(WidgetTester tester, String text) async {
    final Rect screen = tester.getRect(find.byType(SniperScreen));
    for (int i = 0; i < 20; i++) {
      final Finder f = find.text(text);
      if (f.evaluate().isNotEmpty) {
        final Offset center = tester.getCenter(f.first);
        if (center.dx > screen.left && center.dx < screen.right) {
          await tester.tap(f.first);
          await tester.pump();
          return;
        }
      }
      await tester.pump(const Duration(milliseconds: 200));
      await tester.pump();
    }
    fail('снайпер: мишень «$text» не появилась на экране');
  }

  Future<void> pumpVillage(WidgetTester tester, FakeProfileStore fake) async {
    // Увеличиваем тестовый экран: карточек тренировок теперь семь, и без
    // этого нижние не строятся (ListView ленивый) — find и tap их не видят.
    tester.view.physicalSize = const Size(1200, 5200);
    tester.view.devicePixelRatio = 3.0;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          profileStoreProvider.overrideWithValue(fake),
            villageContentProvider.overrideWith((ref) => Future.value(villageContent)),
        ],
        child: MaterialApp(
          home: VillageLevelScreen(world: worlds.first),
        ),
      ),
    );
    await tester.pump();
    await tester.pump();
  }

  testWidgets(
    'Снайпер: полное прохождение приводит на экран результата',
    (WidgetTester tester) async {
      final FakeProfileStore fake = FakeProfileStore(placementDone: true);
      await pumpVillage(tester, fake);

      await tester.tap(find.text('Снайпер'));
      await tester.pump(const Duration(milliseconds: 400));
      await tester.pump();

      for (int round = 0; round < 10; round++) {
        final SprintWord? word = shownTrainingWord();
        expect(word, isNotNull, reason: 'раунд ${round + 1}: нет слова');
        await tapVisibleSniperTarget(tester, word!.ru);
        await tester.pump(const Duration(milliseconds: 1200));
        await tester.pump();
      }

      await tester.pump(const Duration(milliseconds: 400));
      await tester.pump();

      expect(find.text('Снайпер'), findsOneWidget);
      expect(find.textContaining('из 10'), findsOneWidget);
      expect(fake.coins, greaterThan(0));
      expect(fake.trainingBestFor('sniper', 1), greaterThan(0));
    },
  );

  testWidgets(
    'Снайпер: сбой начисления награды — SnackBar и без записи прогресса (D-01)',
    (WidgetTester tester) async {
      final FakeProfileStore fake = FakeProfileStore(placementDone: true);
      fake.failRewardWrite = true;
      await pumpVillage(tester, fake);

      await tester.tap(find.text('Снайпер'));
      await tester.pump(const Duration(milliseconds: 400));
      await tester.pump();

      for (int round = 0; round < 10; round++) {
        final SprintWord? word = shownTrainingWord();
        expect(word, isNotNull, reason: 'раунд ${round + 1}: нет слова');
        await tapVisibleSniperTarget(tester, word!.ru);
        await tester.pump(const Duration(milliseconds: 1200));
        await tester.pump();
      }

      await tester.pump(const Duration(milliseconds: 400));
      await tester.pump();

      // Экран показывает сбой начисления вместо экрана результата.
      expect(
        find.textContaining('Не удалось начислить награду'),
        findsOneWidget,
      );
      // grant-first: сбой до записи — награда не начислена, рекорд не записан.
      expect(fake.coins, 0);
      expect(fake.xp, 0);
      expect(fake.trainingBestFor('sniper', 1), 0);
    },
  );

  testWidgets(
    'Тень страха: верный ответ отгоняет, неверный приближает',
    (WidgetTester tester) async {
      final FakeProfileStore fake = FakeProfileStore(placementDone: true);
      await pumpVillage(tester, fake);

      await tester.tap(find.text('Тень страха'));
      await tester.pump(const Duration(milliseconds: 400));
      await tester.pump();

      // Старт: тень на расстоянии 4.
      expect(find.text('4/10'), findsOneWidget);

      // Верный ответ: тень отступает на шаг.
      final SprintWord? word = shownTrainingWord();
      expect(word, isNotNull);
      await tester.tap(find.text(word!.ru));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 1200));
      await tester.pump();
      expect(find.text('5/10'), findsOneWidget);

      // Неверный ответ: тень приближается обратно.
      final SprintWord? word2 = shownTrainingWord();
      expect(word2, isNotNull);
      await tester.tap(find.text(wrongOption(tester, word2!.ru)));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 1200));
      await tester.pump();
      expect(find.text('4/10'), findsOneWidget);
      expect(fake.shadowOn, isTrue);
    },
  );

  testWidgets(
    'Повторное прохождение: пройденная сессия запускается заново и повторяется с результата',
    (WidgetTester tester) async {
      final FakeProfileStore fake = FakeProfileStore(
        placementDone: true,
        sessionsDoneLevel1: 1,
      );
      await pumpVillage(tester, fake);

      // Пройденная сессия остаётся доступной и открывается заново.
      await tester.tap(find.text('Сессия 1'));
      await tester.pump(const Duration(milliseconds: 700));
      await tester.pump(const Duration(milliseconds: 2300));
      await tester.pump();

      // Повторная сессия собирается из реального контента: 5 новых слов
      // сессии плюс 3 закрепления (_reviewRounds; повторяемых ещё нет -
      // закрепляются новые слова).
      for (int round = 0; round < 8; round++) {
        final SprintWord? word = shownTrainingWord();
        expect(word, isNotNull, reason: 'раунд ${round + 1}: нет слова');
        await tester.tap(find.text(word!.ru));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 1200));
        await tester.pump();
      }
      await tester.pump(const Duration(milliseconds: 400));
      await tester.pump();

      expect(find.text('Сессия завершена'), findsOneWidget);
      // Повторяемая награда (D-01): начисляется за каждую сессию.
      expect(fake.coins, greaterThan(0));
      // Повтор не сбрасывает отметку сессии.
      expect(fake.sessionsDoneFor(1), 1);

      // Кнопка «Ещё раз» возвращает в спринт той же сессии.
      await tester.tap(find.text('Ещё раз'));
      await tester.pump(const Duration(milliseconds: 700));
      await tester.pump(const Duration(milliseconds: 2300));
      await tester.pump();
      expect(
          find.byKey(const ValueKey<String>('speakWord')), findsOneWidget);
      expect(fake.sessionsDoneFor(1), 1);
    },
  );

  testWidgets(
    'Аркадный спринт: время истекло — раунд улетает, экран не ломается',
    (WidgetTester tester) async {
      final FakeProfileStore fake = FakeProfileStore(
        placementDone: true,
        sessionsDoneLevel1: 1,
      );
      await pumpVillage(tester, fake);

      await tester.tap(find.text('Сессия 1'));
      await tester.pump(const Duration(milliseconds: 700));
      await tester.pump(const Duration(milliseconds: 2300));
      await tester.pump();

      // Не отвечаем: карточка летит 6 секунд и уходит без ответа.
      await tester.pump(const Duration(milliseconds: 6100));
      await tester.pump();

      // После timeUp карточка показывает правильный перевод.
      await tester.pump(const Duration(milliseconds: 1100));
      expect(find.textContaining('Правильный ответ:'), findsOneWidget);
      // Пауза после ошибки вдвое дольше: переход к следующему раунду
      // происходит после 2200 мс, а не после прежних 1100.
      await tester.pump(const Duration(milliseconds: 1400));
      await tester.pump();
      expect(find.textContaining('Раунд 2'), findsOneWidget);
      expect(find.byKey(const ValueKey<String>('speakWord')), findsOneWidget);
    },
  );


  testWidgets(
    'Аркадный спринт: после неверного ответа показан правильный перевод, пауза длиннее',
    (WidgetTester tester) async {
      final FakeProfileStore fake = FakeProfileStore(
        placementDone: true,
        sessionsDoneLevel1: 1,
      );
      await pumpVillage(tester, fake);

      await tester.tap(find.text('Сессия 1'));
      await tester.pump(const Duration(milliseconds: 700));
      await tester.pump(const Duration(milliseconds: 2300));
      await tester.pump();

      final SprintWord word = shownTrainingWord()!;
      // Чипы спринта - приватный _AnswerChip: неверный вариант ищем по
      // тексту из пула уровня (варианты берутся из того же пула).
      String wrongRu = '';
      for (final SprintWord w in villageLevels[0].allWords) {
        if (w.ru != word.ru && find.text(w.ru).evaluate().isNotEmpty) {
          wrongRu = w.ru;
          break;
        }
      }
      expect(wrongRu, isNotEmpty);
      // Неверный выбор: чип помечен ошибкой, карточка показывает,
      // какой вариант был правильным.
      await tester.tap(find.text(wrongRu));
      await tester.pump();
      expect(find.text('Правильный ответ: ${word.ru}'), findsOneWidget);

      // Пауза после ошибки: через 1200 мс раунд ещё не сменился —
      // у игрока есть время прочитать транскрипцию и перевод.
      await tester.pump(const Duration(milliseconds: 1200));
      expect(find.text('Правильный ответ: ${word.ru}'), findsOneWidget);

      // После 2200 мс раунд сменяется, карточка результата уходит.
      await tester.pump(const Duration(milliseconds: 1400));
      await tester.pump();
      expect(find.text('Правильный ответ: ${word.ru}'), findsNothing);
      expect(shownTrainingWord(), isNotNull);
    },
  );

  testWidgets(
    'Вспомни слово: открытие показывает первое слово и поле ввода',
    (WidgetTester tester) async {
      final FakeProfileStore fake = FakeProfileStore(placementDone: true);
      await pumpVillage(tester, fake);

      await tester.tap(find.text('Вспомни слово'));
      await tester.pump(const Duration(milliseconds: 400));
      await tester.pump();

      expect(find.text('Слово 1 из 5'), findsOneWidget);
      expect(find.byType(TextField), findsOneWidget);
      expect(find.text('Ответить'), findsOneWidget);
    },
  );

  testWidgets(
    'Вспомни слово: верный ответ засчитывается, дальше — новое слово',
    (WidgetTester tester) async {
      final FakeProfileStore fake = FakeProfileStore(placementDone: true);
      await pumpVillage(tester, fake);

      await tester.tap(find.text('Вспомни слово'));
      await tester.pump(const Duration(milliseconds: 400));
      await tester.pump();

      final SprintWord word = shownTrainingWord()!;
      await tester.enterText(find.byType(TextField), word.ru);
      await tester.tap(find.text('Ответить'));
      await tester.pump();

      expect(find.text('Верно!'), findsOneWidget);
      await tester.tap(find.text('Дальше'));
      await tester.pump();

      expect(find.text('Слово 2 из 5'), findsOneWidget);
    },
  );

  testWidgets(
    'Вспомни слово: неверный ответ показывает правильный перевод',
    (WidgetTester tester) async {
      final FakeProfileStore fake = FakeProfileStore(placementDone: true);
      await pumpVillage(tester, fake);

      await tester.tap(find.text('Вспомни слово'));
      await tester.pump(const Duration(milliseconds: 400));
      await tester.pump();

      final SprintWord word = shownTrainingWord()!;
      await tester.enterText(find.byType(TextField), 'абракадабра');
      await tester.tap(find.text('Ответить'));
      await tester.pump();

      expect(find.text('Правильный ответ: ${word.ru}'), findsOneWidget);
    },
  );

  testWidgets(
    'Вспомни слово: полный проход приводит на результат и начисляет награду',
    (WidgetTester tester) async {
      final FakeProfileStore fake = FakeProfileStore(placementDone: true);
      await pumpVillage(tester, fake);

      await tester.tap(find.text('Вспомни слово'));
      await tester.pump(const Duration(milliseconds: 400));
      await tester.pump();

      for (int round = 0; round < 5; round++) {
        final SprintWord? word = shownTrainingWord();
        expect(word, isNotNull, reason: 'раунд ${round + 1}: нет слова');
        await tester.enterText(find.byType(TextField), word!.ru);
        await tester.tap(find.text('Ответить'));
        await tester.pump();
        if (round < 4) {
          await tester.tap(find.text('Дальше'));
          await tester.pump();
        }
      }
      await tester.tap(find.text('Дальше'));
      await tester.pump(const Duration(milliseconds: 400));
      await tester.pump();
      // Мягкий переход SoftRoute длится 320 мс: старый «Вспомни слово»
      // ещё может висеть в дереве — ждём его удаления, иначе текст
      // найдётся дважды (шапка recall и шапка результата).
      await tester.pump(const Duration(milliseconds: 600));
      await tester.pump();

      expect(find.text('Вспомни слово'), findsOneWidget);
      expect(fake.coins, greaterThan(0));
      expect(fake.trainingBestFor('recall', 1), greaterThan(0));
    },
  );

  testWidgets(
    'Экран результата: рассинхрон correctCount > totalCount не ломает запись статистики',
    (WidgetTester tester) async {
      final FakeProfileStore fake = FakeProfileStore(placementDone: true);
      final InMemoryLearningActivityHistory history =
          InMemoryLearningActivityHistory();
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            profileStoreProvider.overrideWithValue(fake),
            activityHistoryProvider.overrideWithValue(history),
          ],
          child: MaterialApp(
            home: SessionResultScreen(
              world: worlds.first,
              outcome: const SessionOutcome(
                level: 1,
                session: 0,
                isCheck: false,
                score: 120,
                previousBest: 0,
                correctCount: 12,
                totalCount: 8,
                bestCombo: 3,
                coins: 60,
                xp: 40,
                stars: null,
                rounds: <RoundLog>[],
              ),
            ),
          ),
        ),
      );
      await tester.pump();

      expect(find.text('Сессия завершена'), findsOneWidget);
      final List<LearningActivityRecord> records = await history.getAll();
      expect(records, hasLength(1));
      expect(records.first.correctAnswers, 8);
      expect(records.first.totalExercises, 8);
    },
  );

  testWidgets(
    'Тень страха: механику можно выключить, карточка запирается',
    (WidgetTester tester) async {
      final FakeProfileStore fake = FakeProfileStore(placementDone: true);
      fake.shadowOn = false;
      await pumpVillage(tester, fake);

      expect(find.text('Выключено · включи на экране игры'), findsOneWidget);

      // Тап по запертой карточке не открывает игру.
      await tester.tap(find.text('Тень страха'));
      await tester.pump(const Duration(milliseconds: 400));
      await tester.pump();
      expect(find.text('Тень совсем рядом!'), findsNothing);
      expect(find.text('Сессия 1'), findsOneWidget);
    },
  );

  testWidgets(
    'Словоед: верный ответ кормит, неверный отнимает жизнь',
    (WidgetTester tester) async {
      final FakeProfileStore fake = FakeProfileStore(placementDone: true);
      await pumpVillage(tester, fake);

      await tester.tap(find.text('Словоед'));
      await tester.pump(const Duration(milliseconds: 400));
      await tester.pump();

      expect(find.byIcon(Icons.favorite), findsNWidgets(3));

      // Верный ответ: +100 очков, Словоед сыт.
      final SprintWord? word = shownTrainingWord();
      expect(word, isNotNull);
      await tester.tap(find.text(word!.ru));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 1200));
      await tester.pump();
      expect(find.text('100'), findsOneWidget);

      // Неверный ответ: минус жизнь (2 из 3).
      final SprintWord? word2 = shownTrainingWord();
      expect(word2, isNotNull);
      await tester.tap(find.text(wrongOption(tester, word2!.ru)));
      await tester.pump();
      expect(find.byIcon(Icons.favorite), findsNWidgets(2));
      expect(find.byIcon(Icons.favorite_border), findsOneWidget);

      await tester.pump(const Duration(milliseconds: 1200));
      await tester.pump();
    },
  );

  testWidgets(
    'Подземелье: враг повержен, лут попадает в инвентарь',
    (WidgetTester tester) async {
      final FakeProfileStore fake = FakeProfileStore(placementDone: true);
      await pumpVillage(tester, fake);

      await tester.tap(find.text('Подземелье'));
      await tester.pump(const Duration(milliseconds: 400));
      await tester.pump();

      expect(find.byIcon(Icons.local_fire_department), findsNWidgets(3));
      expect(find.text('Враг 1 из 8'), findsOneWidget);

      // Верный ответ: враг повержен, выпал предмет.
      final SprintWord? word = shownTrainingWord();
      expect(word, isNotNull);
      await tester.tap(find.text(word!.ru));
      await tester.pump();
      await tester.pump();
      expect(find.text('1'), findsOneWidget);
      expect(
          find.textContaining(RegExp('повержен')),
          findsOneWidget);
      expect(
          find.textContaining(RegExp('обычный|редкий|легендарный')),
          findsOneWidget);
      expect(fake.inventory, isNotEmpty);

      // Факелы не тронуты.
      expect(find.byIcon(Icons.local_fire_department_outlined), findsNothing);

      await tester.pump(const Duration(milliseconds: 1500));
      await tester.pump();
    },
  );

  testWidgets(
    'Подземелье: враг контратакует, факел гаснет',
    (WidgetTester tester) async {
      final FakeProfileStore fake = FakeProfileStore(placementDone: true);
      await pumpVillage(tester, fake);

      await tester.tap(find.text('Подземелье'));
      await tester.pump(const Duration(milliseconds: 400));
      await tester.pump();

      final SprintWord? word = shownTrainingWord();
      expect(word, isNotNull);
      await tester.tap(find.text(wrongOption(tester, word!.ru)));
      await tester.pump();
      expect(find.byIcon(Icons.local_fire_department), findsNWidgets(2));
      expect(find.byIcon(Icons.local_fire_department_outlined), findsOneWidget);
      expect(fake.inventory, isEmpty);

      await tester.pump(const Duration(milliseconds: 1500));
      await tester.pump();
    },
  );

  testWidgets(
    'Подземелье: полное прохождение повергает босса с редкими словами',
    (WidgetTester tester) async {
      final FakeProfileStore fake = FakeProfileStore(placementDone: true);
      await pumpVillage(tester, fake);

      await tester.tap(find.text('Подземелье'));
      await tester.pump(const Duration(milliseconds: 400));
      await tester.pump();

      // Восемь врагов + раунды босса: отвечаем верно, пока не придёт
      // экран результата.
      for (int step = 0;
          step < 12 &&
              find.text('Трофеи подземелья').evaluate().isEmpty;
          step++) {
        final SprintWord? word = shownTrainingWord();
        expect(word, isNotNull, reason: 'шаг ${step + 1}: нет слова');
        await tester.tap(find.text(word!.ru));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 1500));
        await tester.pump();
      }

      await tester.pump(const Duration(milliseconds: 400));
      await tester.pump();

      expect(find.text('Трофеи подземелья'), findsOneWidget);
      // За 8 врагов по 100 + 300 за босса.
      expect(fake.trainingBestFor('raid', 1), 1100);
      // Легендарный предмет от босса попал в награду.
      expect(
          find.textContaining(RegExp('легендарный')),
          findsWidgets);
      expect(fake.coins, greaterThan(150));
    },
  );

  testWidgets(
    'Подземелье: если босс устоял — победы и бонуса нет',
    (WidgetTester tester) async {
      final FakeProfileStore fake = FakeProfileStore(placementDone: true);
      await pumpVillage(tester, fake);

      await tester.tap(find.text('Подземелье'));
      await tester.pump(const Duration(milliseconds: 400));
      await tester.pump();

      for (int room = 0; room < 8; room++) {
        final SprintWord? word = shownTrainingWord();
        expect(word, isNotNull, reason: 'комната ${room + 1}: нет слова');
        await tester.tap(find.text(word!.ru));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 1500));
        await tester.pump();
      }

      await tester.pump(const Duration(milliseconds: 400));
      await tester.pump();

      // Все три щита босса — неверными ответами: факелы кончатся,
      // подземелье прервано без легендарного бонуса.
      for (int shield = 0; shield < 3; shield++) {
        final SprintWord? word = shownTrainingWord();
        expect(word, isNotNull, reason: 'щит ${shield + 1}: нет слова');
        await tester.tap(find.text(wrongOption(tester, word!.ru)));
        await tester.pump();
        expect(find.byIcon(Icons.local_fire_department),
            findsNWidgets(2 - shield));
        await tester.pump(const Duration(milliseconds: 1500));
        await tester.pump();
      }

      await tester.pump(const Duration(milliseconds: 400));
      await tester.pump();

      expect(find.text('Трофеи подземелья'), findsOneWidget);
      // Только за восемь врагов, без 300 за босса.
      expect(fake.trainingBestFor('raid', 1), 800);
    },
  );

  Future<void> pumpHome(WidgetTester tester, FakeProfileStore fake) async {
    tester.view.physicalSize = const Size(1200, 2600);
    tester.view.devicePixelRatio = 3.0;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          profileStoreProvider.overrideWithValue(fake),
          villageContentProvider.overrideWith((ref) => Future.value(villageContent)),
        ],
        child: const MaterialApp(home: HomeShell()),
      ),
    );
    await tester.pump();
    await tester.pump();
  }

  testWidgets(
    'Навигация: пять вкладок, профиль — центральная',
    (WidgetTester tester) async {
      final FakeProfileStore fake = FakeProfileStore(placementDone: true);
      await pumpHome(tester, fake);

      // Все пять пунктов панели на месте.
      expect(find.text('Миры'), findsOneWidget);
      expect(find.text('Социальная'), findsOneWidget);
      expect(find.text('Словарь'), findsOneWidget);
      expect(find.text('Настройки'), findsOneWidget);
      expect(find.byTooltip('Профиль'), findsOneWidget);

      // Социальная: таблица лидеров.
      await tester.tap(find.byIcon(Icons.people_alt_outlined));
      await tester.pump();
      await tester.pump();
      expect(find.text('Таблица лидеров'), findsOneWidget);

      // Профиль — центральная вкладка.
      await tester.tap(find.byTooltip('Профиль'));
      await tester.pump();
      await tester.pump();
      expect(find.text('Профиль'), findsWidgets);
      expect(find.textContaining('звание'), findsOneWidget);

      // Инвентарь ниже по странице — прокручиваем до него.
      await tester.dragUntilVisible(
        find.text('Инвентарь'),
        find.byType(ListView),
        const Offset(0, -300),
      );
      await tester.pump();
      await tester.pump();
      expect(find.text('Инвентарь'), findsOneWidget);
      expect(find.textContaining('Сумка пуста'), findsOneWidget);

      // Настройки: переключатель звука живой.
      await tester.tap(find.byIcon(Icons.settings_outlined));
      await tester.pump();
      await tester.pump();
      expect(find.text('Звуки игры'), findsOneWidget);
      final bool before = fake.soundOn;
      await tester.tap(find.text('Звуки игры'));
      await tester.pump();
      await tester.pump();
      expect(fake.soundOn, !before);
    },
  );

  testWidgets(
    'Словарь: вкладка, темы, избранное и повторение',
    (WidgetTester tester) async {
      final FakeProfileStore fake = FakeProfileStore(placementDone: true);
      await pumpHome(tester, fake);

      // Нижняя навигация: пять вкладок.
      expect(find.text('Миры'), findsOneWidget);
      await tester.tap(find.byIcon(Icons.menu_book_outlined));
      await tester.pump();
      await tester.pump();

      // Слова сгруппированы по темам.
      expect(find.text('Животные'), findsOneWidget);
      expect(find.text('cat — кот'), findsOneWidget);
      expect(find.text('Природа'), findsOneWidget);

      // Звёздочка: первое слово (cat) попадает в избранное.
      await tester.tap(find.byIcon(Icons.star_border).first);
      await tester.pump();
      await tester.pump();
      // A3-06 этап 3: пометки хранятся wordId ('1:cat' уровня 1).
      expect(fake.favorites, contains(wordIdFor(1, 'cat')));

      // Закладка: то же слово уходит в повторение.
      await tester.tap(find.byIcon(Icons.bookmark_add).first);
      await tester.pump();
      await tester.pump();
      expect(fake.repeats, contains(wordIdFor(1, 'cat')));

      // Вкладка «Повторение»: слово на месте, кнопка мини-игры видна.
      await tester.tap(find.text('Повторение'));
      await tester.pump();
      await tester.pump();
      expect(find.text('Мини-игра на повторение'), findsOneWidget);
      expect(find.text('cat — кот'), findsOneWidget);
    },
  );

  testWidgets(
    'Повторение: после урока слова добавляются кнопкой',
    (WidgetTester tester) async {
      final FakeProfileStore fake = FakeProfileStore(placementDone: true);
      tester.view.physicalSize = const Size(1200, 5200);
      tester.view.devicePixelRatio = 3.0;
      addTearDown(tester.view.reset);

      await tester.pumpWidget(
        ProviderScope(
          overrides: [profileStoreProvider.overrideWithValue(fake)],
          child: MaterialApp(
            home: SessionResultScreen(
              world: worlds.first,
              title: 'Урок 1',
              outcome: const SessionOutcome(
                level: 1,
                session: 1,
                isCheck: true,
                score: 60,
                previousBest: 40,
                correctCount: 4,
                totalCount: 5,
                bestCombo: 3,
                coins: 30,
                xp: 20,
                stars: 3,
                rounds: [
                  RoundLog(en: 'cat', ru: 'кот', isNew: true, correct: true),
                  RoundLog(
                      en: 'dog', ru: 'собака', isNew: false, correct: false),
                ],
              ),
            ),
          ),
        ),
      );
      await tester.pump();
      await tester.pump();

      await tester.tap(find.text('Добавить слова в повторение'));
      await tester.pump();
      await tester.pump();
      expect(fake.repeats, contains(wordIdFor(1, 'cat')));
      expect(fake.repeats, contains(wordIdFor(1, 'dog')));
      expect(find.text('Слова добавлены в повторение'), findsOneWidget);
    },
  );

  testWidgets(
    'Мини-игра: раунды из отложенных слов, счёт SM-2 растёт',
    (WidgetTester tester) async {
      final FakeProfileStore fake = FakeProfileStore(placementDone: true);
      fake.seedRepeats(['cat', 'dog']);

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            profileStoreProvider.overrideWithValue(fake),
            villageContentProvider.overrideWith((ref) => Future.value(villageContent)),
          ],
          child: MaterialApp(
            home: RepeatGameScreen(world: worlds.first, random: Random(7)),
          ),
        ),
      );
      await tester.pump();
      await tester.pump();

      expect(find.text('Слово 1 из 2'), findsOneWidget);
      final SprintWord? word = shownTrainingWord();
      expect(word, isNotNull);
      await tester.tap(find.text(word!.ru));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 1500));
      await tester.pump();
      expect(fake.scoutStats[wordIdFor(1, word.en)]!['n'], 1);
    },
  );

  Future<void> pumpScout(WidgetTester tester, FakeProfileStore fake) async {
    tester.view.physicalSize = const Size(1200, 2600);
    tester.view.devicePixelRatio = 3.0;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          profileStoreProvider.overrideWithValue(fake),
          villageContentProvider.overrideWith((ref) => Future.value(villageContent)),
        ],
        child: MaterialApp(home: ScoutScreen(world: worlds.first)),
      ),
    );
    await tester.pump();
    await tester.pump();
  }

  test(
    'Разведка: SM-2 растит интервал и сбрасывает после ошибки',
    () async {
      final store = HiveProfileStore(Hive.box('profile'));
      final DateTime day = DateTime.utc(2026, 12, 24);
      final int today =
          day.millisecondsSinceEpoch ~/ Duration.millisecondsPerDay;

      expect(await store.scoutAnswer('cat', correct: true, now: day), 1);
      expect(await store.scoutAnswer('cat', correct: true, now: day), 3);
      expect(await store.scoutAnswer('cat', correct: true, now: day), 6);
      expect(await store.scoutAnswer('cat', correct: true, now: day), 16);
      expect(store.scoutStats['cat']!['n'], 4);
      expect(store.scoutStats['cat']!['due'], today + 16);

      // Ошибка возвращает слово на завтра.
      expect(await store.scoutAnswer('cat', correct: false, now: day), 1);
      expect(store.scoutStats['cat']!['n'], 0);
      expect(store.scoutStats['cat']!['due'], today + 1);
    },
  );

  test(
    'Разведка: старые долги первыми, новые слова — после них',
    () async {
      final store = HiveProfileStore(Hive.box('profile'));
      final DateTime now = DateTime.utc(2026, 12, 24, 12);

      // Вода: отвечали 10 дней назад (интервал 1 — давний долг).
      await store.scoutAnswer(
          'water', correct: true, now: now.subtract(const Duration(days: 10)));
      // Ключ: отвечали 4 дня назад — долг посвежее.
      await store.scoutAnswer(
          'key', correct: true, now: now.subtract(const Duration(days: 4)));

      final List<String> due = store.scoutDueWords(
        pool: const <String>['key', 'water', 'bread'],
        now: now,
      );
      // Вода — самый старый долг, ключ — посвежее, хлеб — новое слово.
      expect(due, <String>['water', 'key', 'bread']);
    },
  );

  test('Единое правило дней: сутки считаются по UTC, не по местному времени', () {
    // За минуту до полуночи UTC и сразу после — соседние дни.
    expect(
      dayIndexUtc(DateTime.utc(2026, 12, 24, 23, 59)) + 1,
      dayIndexUtc(DateTime.utc(2026, 12, 25, 0, 1)),
    );
    // Местная полночь в Самаре (+04:00) — это 20:00 UTC, сутки ещё
    // не сменились: граница дня не совпадает с местной полуночью.
    expect(
      dayIndexUtc(DateTime.parse('2026-12-25T00:30:00+04:00')),
      dayIndexUtc(DateTime.parse('2026-12-24T23:30:00+04:00')),
    );
  });

  test('Миграция: старый профиль сохраняется, версия схемы проставляется', () async {
    final Box legacy = await Hive.openBox('migration');
    if (legacy.isOpen) await legacy.clear();
    // Имитируем профиль из старой сборки: ключи без метки версии.
    await legacy.put('level', 'A2');
    await legacy.put('coins', 700);
    await legacy.put('xp', 1234);
    await legacy.put('lvl2_done', 2);
    await legacy.put('best_lvl2_s1', 840);
    await legacy.put('legendary', <String>['raven']);
    await legacy.put('dialogDone', <int>[2]);

    await migrateProfileBox(legacy);

    expect(legacy.get('level'), 'A2');
    expect(legacy.get('coins'), 700);
    expect(legacy.get('xp'), 1234);
    expect(legacy.get('lvl2_done'), 2);
    expect(legacy.get('best_lvl2_s1'), 840);
    expect((legacy.get('legendary') as List).cast<String>(), <String>['raven']);
    expect(legacy.get('schemaVersion'), kProfileSchemaVersion);
    await legacy.clear();
    await legacy.close();
  });

  test('Миграция v2→v3: день стрика переводится из UTC в локальный', () async {
    final Box legacy = await Hive.openBox('migration');
    if (legacy.isOpen) await legacy.clear();
    await legacy.put('schemaVersion', 2);
    await legacy.put('streakCurrent', 3);
    await legacy.put('streakBest', 5);
    await legacy.put('streakLastDay', 20455);

    await migrateProfileBox(legacy);

    expect(legacy.get('schemaVersion'), kProfileSchemaVersion);
    // Старое значение сохраняется как архив — данные не удаляем.
    expect(legacy.get('streakLastDayUtcBackup'), 20455);
    // Конвертация по фактическому смещению зоны устройства.
    expect(
      legacy.get('streakLastDay'),
      CalendarPolicy.localDayFromUtcDay(20455),
    );
    await legacy.clear();
    await legacy.close();
  });

  testWidgets(
    'Разведка: карточка на карте миров ведёт к повторению',
    (WidgetTester tester) async {
      final FakeProfileStore fake = FakeProfileStore(placementDone: true);
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            profileStoreProvider.overrideWithValue(fake),
villageContentProvider.overrideWith((ref) => Future.value(villageContent)),
          ],
          child: const MaterialApp(home: WorldMapScreen()),
        ),
      );
      await tester.pump();
      await tester.pump();

      expect(find.text('Разведка'), findsOneWidget);
      expect(find.textContaining('Слов к повтору'), findsOneWidget);

      await tester.tap(find.text('Разведка'));
      await tester.pump(const Duration(milliseconds: 400));
      await tester.pump();

      expect(find.textContaining('Слово 1 из'), findsOneWidget);
    },
  );

  testWidgets(
    'Разведка: верный ответ откладывает слово, неверный возвращает завтра',
    (WidgetTester tester) async {
      final FakeProfileStore fake = FakeProfileStore(placementDone: true);
      await pumpScout(tester, fake);

      final SprintWord? word = shownTrainingWord();
      expect(word, isNotNull);
      await tester.tap(find.text(word!.ru));
      await tester.pump();
      await tester.pump();
      expect(fake.scoutStats[wordIdFor(1, word.en)]!['n'], 1);

      await tester.pump(const Duration(milliseconds: 1500));
      await tester.pump();

      final SprintWord? second = shownTrainingWord();
      expect(second, isNotNull);
      await tester.tap(find.text(wrongOption(tester, second!.ru)));
      await tester.pump();
      await tester.pump();
      expect(fake.scoutStats[wordIdFor(1, second.en)]!['n'], 0);
      expect(fake.scoutStats[wordIdFor(1, second.en)]!['iv'], 1);

      await tester.pump(const Duration(milliseconds: 1500));
      await tester.pump();
    },
  );

  testWidgets(
    'Разведка: когда повторять нечего — экран отдыха',
    (WidgetTester tester) async {
      final FakeProfileStore fake = FakeProfileStore(placementDone: true);
      fake.scoutAllFresh = true;
      await pumpScout(tester, fake);

      expect(find.text('Повторять нечего!'), findsOneWidget);
    },
  );

  // Первое слово на экране босса может прийти с любого из трёх
  // уровней Деревни, поэтому ищем его во всём словаре деревни.
  SprintWord? shownBossWord() {
    for (final VillageLevelWords data in villageLevels) {
      for (final SprintWord w in data.allWords) {
        if (find.text(w.en).evaluate().isNotEmpty) {
          return w;
        }
      }
    }
    return null;
  }

  Future<void> pumpBoss(WidgetTester tester, FakeProfileStore fake) async {
    tester.view.physicalSize = const Size(1200, 2600);
    tester.view.devicePixelRatio = 3.0;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          profileStoreProvider.overrideWithValue(fake),
          villageContentProvider.overrideWith((ref) => Future.value(villageContent)),
        ],
        child: MaterialApp(home: BossScreen(world: worlds.first)),
      ),
    );
    await tester.pump();
    await tester.pump();
  }

  testWidgets(
    'Босс: верный ответ сбивает щит, жизни целы',
    (WidgetTester tester) async {
      final FakeProfileStore fake = FakeProfileStore(placementDone: true);
      await pumpBoss(tester, fake);

      expect(find.text('Щиты 12/12'), findsOneWidget);
      final SprintWord? word = shownBossWord();
      expect(word, isNotNull);
      await tester.tap(find.text(word!.ru));
      await tester.pump();
      await tester.pump();

      expect(find.text('Щиты 11/12'), findsOneWidget);
      expect(find.byIcon(Icons.favorite_border), findsNothing);

      await tester.pump(const Duration(milliseconds: 1500));
      await tester.pump();
    },
  );

  testWidgets(
    'Босс: неверный ответ стоит жизни',
    (WidgetTester tester) async {
      final FakeProfileStore fake = FakeProfileStore(placementDone: true);
      await pumpBoss(tester, fake);

      final SprintWord? word = shownBossWord();
      expect(word, isNotNull);
      await tester.tap(find.text(wrongOption(tester, word!.ru)));
      await tester.pump();
      await tester.pump();

      expect(find.text('Щиты 12/12'), findsOneWidget);
      expect(find.byIcon(Icons.favorite), findsNWidgets(2));
      expect(find.byIcon(Icons.favorite_border), findsOneWidget);

      await tester.pump(const Duration(milliseconds: 1500));
      await tester.pump();
    },
  );

  testWidgets(
    'Босс: победа даёт награду, легендарный лут и отметку недели',
    (WidgetTester tester) async {
      final FakeProfileStore fake = FakeProfileStore(placementDone: true);
      await pumpBoss(tester, fake);

      // Выбиваем щиты: серии дают бонус, но максимум 12 раундов.
      for (int round = 0; round < 12; round++) {
        if (find.textContaining('Щиты').evaluate().isEmpty) {
          break;
        }
        final SprintWord? word = shownBossWord();
        expect(word, isNotNull, reason: 'раунд ${round + 1}: нет слова');
        await tester.tap(find.text(word!.ru));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 1500));
        await tester.pump();
      }

      expect(find.text('Босс повержен!'), findsOneWidget);
      expect(find.text('Награда босса'), findsOneWidget);
      expect(fake.coins, greaterThanOrEqualTo(200));
      expect(fake.xp, greaterThanOrEqualTo(150));
      final Set<String> legendary =
          fake.inventory.toSet().intersection(<String>{'crown', 'orb', 'sword'});
      expect(legendary, isNotEmpty);
      expect(fake.trainingBestFor('boss', 0), greaterThan(0));
    },
  );

  testWidgets(
    'Босс: сбой начисления награды — SnackBar, отметка недели не пишется (D-01)',
    (WidgetTester tester) async {
      final FakeProfileStore fake = FakeProfileStore(placementDone: true);
      fake.failRewardWrite = true;
      await pumpBoss(tester, fake);

      for (int round = 0; round < 12; round++) {
        if (find.textContaining('Щиты').evaluate().isEmpty) {
          break;
        }
        final SprintWord? word = shownBossWord();
        expect(word, isNotNull, reason: 'раунд ${round + 1}: нет слова');
        await tester.tap(find.text(word!.ru));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 1500));
        await tester.pump();
      }

      expect(
        find.textContaining('Не удалось начислить награду'),
        findsOneWidget,
      );
      // Лут добавлен до сбоя (текущее поведение: addLootItem до grant).
      // Награда и отметка недели не записаны: повтор недели вернёт награду
      // по eventId (идемпотентность D-01).
      expect(fake.inventory, isNotEmpty);
      expect(fake.coins, 0);
      expect(fake.xp, 0);
      expect(fake.trainingBestFor('boss', 0), 0);
      expect(fake.isBossReady(now: DateTime.now()), isTrue);
    },
  );

  testWidgets(
    'Босс: карточка на карте миров открывает бой',
    (WidgetTester tester) async {
      final FakeProfileStore fake = FakeProfileStore(placementDone: true);
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            profileStoreProvider.overrideWithValue(fake),
            villageContentProvider.overrideWith((ref) => Future.value(villageContent)),
          ],
          child: const MaterialApp(home: WorldMapScreen()),
        ),
      );
      await tester.pump();
      await tester.pump();

      expect(find.text('Босс-файт: Титан Молчания'), findsOneWidget);
      await tester.tap(find.text('Босс-файт: Титан Молчания'));
      await tester.pump(const Duration(milliseconds: 400));
      await tester.pump();
      expect(find.text('Щиты 12/12'), findsOneWidget);
    },
  );

  test('Стрик: серия растёт день за днём и обнуляется после пропуска', () {
    const int today = 20800;
    StreakState s = streakAfter(StreakState.empty, today);
    expect(s.current, 1);
    expect(s.best, 1);

    // На следующий день серия 2.
    s = streakAfter(s, today + 1);
    expect(s.current, 2);
    expect(s.best, 2);

    // Повторная тренировка в тот же день серию не меняет.
    expect(streakAfter(s, today + 1).current, 2);

    // Пропуск дня: серия с нуля, рекорд сохраняется.
    s = streakAfter(s, today + 3);
    expect(s.current, 1);
    expect(s.best, 2);
  });

  test('Календарная политика: стрик — локальный день, повторения и босс — UTC', () {
    final DateTime at = DateTime.utc(2026, 12, 25, 23, 30);
    // В зоне UTC локальный день совпадает с UTC-индексом того же момента.
    expect(dayIndexLocal(at), dayIndexUtc(at));

    // Политика: стрик — локальный день, повторения и неделя босса — UTC.
    expect(CalendarPolicy.streakDay(at), dayIndexLocal(at));
    expect(CalendarPolicy.reviewDay(at), dayIndexUtc(at));

    // Перевод сохранённого UTC-дня: нулевое смещение — день без изменений,
    // западные зоны — на день назад.
    expect(
      CalendarPolicy.localDayFromUtcDay(20455, offset: Duration.zero),
      20455,
    );
    expect(
      CalendarPolicy.localDayFromUtcDay(20455, offset: const Duration(hours: -5)),
      20454,
    );
  });

  test('Этап 3: InMemoryProfileStore ведёт себя как HiveProfileStore', () async {
    final Box hive = await Hive.openBox('parity');
    if (hive.isOpen) await hive.clear();
    final ProfileStore real = HiveProfileStore(hive);
    final ProfileStore mem = InMemoryProfileStore();

    for (final ProfileStore store in <ProfileStore>[real, mem]) {
      final RewardService rewards = RewardService(store);
      await store.savePlacement('A2');
      await rewards.grantRepeatable(xp: 5, coins: 10);
      await store.saveLevelResult(
        level: 1,
        session: 1,
        score: 100,
        earnedCoins: 0,
        earnedXp: 0,
        isCheck: false,
        stars: 0,
        legendaryWord: null,
      );
      await rewards.grantRepeatable(xp: 2, coins: 3);
      await store.saveTrainingResult(
        mode: 'sniper',
        level: 1,
        score: 50,
        earnedCoins: 0,
        earnedXp: 0,
      );
      await store.markDialogDone(1);
      // D-01: награда первого диалога — идемпотентное событие.
      await rewards.grant(
        eventId: 'dialog:first:2',
        reward: const Reward(xp: 10, coins: 20),
      );
      await store.markDialogDone(2);
      expect(await store.addLootItem('wooden_sword'), isTrue);
      expect(await store.addLootItem('wooden_sword'), isFalse);
      await store.toggleFavorite('cat');
      await store.addRepeatWord('dog');
      await store.scoutAnswer('cat', correct: true, now: DateTime.utc(2026, 12, 1));
      await rewards.grant(
        eventId: 'boss:victory:20000',
        reward: const Reward(xp: 3, coins: 5),
      );
      await store.saveBossVictory(coins: 0, xp: 0, epochDay: 20000);
    }

    // Одинаковые значения у обеих реализаций.
    expect(real.placementDone, mem.placementDone);
    expect(real.level, mem.level);
    expect(real.coins, mem.coins);
    expect(real.xp, mem.xp);
    expect(real.sessionsDoneFor(1), mem.sessionsDoneFor(1));
    expect(real.bestScoreFor(1, 1), mem.bestScoreFor(1, 1));
    expect(real.trainingBestFor('sniper', 1), mem.trainingBestFor('sniper', 1));
    expect(real.isDialogDone(1), mem.isDialogDone(1));
    expect(real.isDialogDone(2), mem.isDialogDone(2));
    expect(real.legendaryWords, mem.legendaryWords);
    expect(real.inventory, mem.inventory);
    expect(real.favorites, mem.favorites);
    expect(real.repeats, mem.repeats);
    expect(real.scoutStats, mem.scoutStats);
    expect(real.bossDoneDay, mem.bossDoneDay);
    expect(real.streak.current, mem.streak.current);
    expect(real.streak.best, mem.streak.best);
    expect(
      real.isBossReady(
        now: DateTime.utc(1970, 1, 1).add(Duration(days: real.bossDoneDay + 1)),
      ),
      isFalse,
    );
    expect(
      real.isBossReady(
        now: DateTime.utc(1970, 1, 1).add(Duration(days: real.bossDoneDay + 7)),
      ),
      isTrue,
    );
    // Монеты: 10 (сессия) + 3 (тренировка) + 20 (диалог) + 5 (босс) = 38.
    expect(mem.coins, 38);
    expect(real.coins, 38);
    // Повторение: у «cat» срок через день, «dog» ждёт разведки сразу.
    expect(
      real.scoutDueWords(pool: <String>['cat', 'dog'], now: DateTime.utc(2026, 12, 1)),
      <String>['dog'],
    );
    expect(
      real.scoutDueWords(pool: <String>['cat', 'dog'], now: DateTime.utc(2026, 12, 1)),
      mem.scoutDueWords(pool: <String>['cat', 'dog'], now: DateTime.utc(2026, 12, 1)),
    );
    await hive.clear();
    await hive.close();
  });

  testWidgets(
    'Профиль: карточка серии показывает счёт и рекорд',
    (WidgetTester tester) async {
      final FakeProfileStore fake = FakeProfileStore();
      // Серия уже сыграна: тренировка отмечена, карточка показывает 1.
      // (Профиль не перерисовывается сам — значение читается при открытии.)
      await fake.saveTrainingResult(
        mode: 'sniper',
        level: 1,
        score: 10,
        earnedCoins: 0,
        earnedXp: 0,
      );
      expect(fake.streak.current, 1);

      await tester.pumpWidget(
        ProviderScope(
          overrides: [profileStoreProvider.overrideWithValue(fake)],
          child: const MaterialApp(home: ProfileScreen()),
        ),
      );
      await tester.pump();
      await tester.pump();

      expect(find.textContaining('Серия дней: 1'), findsOneWidget);
      expect(find.textContaining('Рекорд: 1'), findsOneWidget);
    },
  );

  testWidgets(
    'Настройки: напоминание включается и запоминается',
    (WidgetTester tester) async {
      final FakeProfileStore fake = FakeProfileStore();
      await tester.pumpWidget(
        ProviderScope(
          overrides: [profileStoreProvider.overrideWithValue(fake)],
          child: const MaterialApp(home: SettingsScreen()),
        ),
      );
      await tester.pump();
      await tester.pump();

      expect(fake.reminderOn, isFalse);
      expect(find.textContaining('в 20:00'), findsOneWidget);

      // В тестовой среде разрешение недоступно (ReminderService вернёт
      // null) — по логике включение продолжается и запоминается.
      await tester.tap(find.text('Ежедневное напоминание'));
      await tester.pump();
      await tester.pump();
      expect(fake.reminderOn, isTrue);
      expect(find.text('Время напоминания'), findsOneWidget);

      // Выключение.
      await tester.tap(find.text('Ежедневное напоминание'));
      await tester.pump();
      await tester.pump();
      expect(fake.reminderOn, isFalse);
      expect(find.text('Время напоминания'), findsNothing);
    },
  );
}
