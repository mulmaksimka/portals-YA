import 'dart:async';
import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/sound/sound_service.dart';
import '../../../core/game/reward_service.dart';
import '../../../core/speech/speech_service.dart';
import '../../../core/storage/profile_store.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/ui/soft_route.dart';
import '../../../data/content/village_content_provider.dart';
import '../../../data/loot_items.dart';
import '../../statistics/learning_attempt_history.dart';
import '../world_info.dart';
import 'session_outcome.dart';
import 'session_result_screen.dart';
import 'training_data.dart';
import 'training_widgets.dart';

/// Враг подземелья: название и иконка.
class DungeonEnemy {
  const DungeonEnemy({required this.name, required this.icon});

  final String name;
  final IconData icon;
}

/// Восемь противников — по одному на комнату подземелья.
const List<DungeonEnemy> dungeonEnemies = <DungeonEnemy>[
  DungeonEnemy(name: 'Слизень', icon: Icons.bubble_chart),
  DungeonEnemy(name: 'Летучая мышь', icon: Icons.dark_mode),
  DungeonEnemy(name: 'Паук', icon: Icons.bug_report),
  DungeonEnemy(name: 'Волк', icon: Icons.pets),
  DungeonEnemy(name: 'Гоблин', icon: Icons.smart_toy),
  DungeonEnemy(name: 'Скелет', icon: Icons.accessibility_new),
  DungeonEnemy(name: 'Зомби', icon: Icons.coronavirus),
  DungeonEnemy(name: 'Призрак', icon: Icons.filter_drama),
];

/// Финальный босс подземелья: говорит редкими словами уровня.
const DungeonEnemy dungeonBoss =
    DungeonEnemy(name: 'Хранитель Безмолвия', icon: Icons.dangerous);

/// «Подземелье» — спуск в пещеру с боем.
///
/// Восемь комнат, в каждой — противник. Верный перевод повергает
/// врага: за каждого выпадает лут. Ошибка — контратака: гаснет
/// факел. В конце ждёт босс из редких (сложных) слов: три щита,
/// все верные — победа и легендарная награда. Три погасших факела —
/// подземелье прервано, но всё собранное остаётся в сумке.
class RaidScreen extends ConsumerStatefulWidget {
  const RaidScreen({
    super.key,
    required this.world,
    required this.level,
    this.random,
  });

  final WorldInfo world;

  /// Номер уровня Деревни: 1..3.
  final int level;

  /// Источник случайности для тестов.
  final Random? random;

  @override
  ConsumerState<RaidScreen> createState() => _RaidScreenState();
}

class _RaidScreenState extends ConsumerState<RaidScreen> {
  static const int _totalRooms = 8;
  static const int _maxTorches = 3;
  static const int _minBossRounds = 3;

  late final Random _rnd;
  List<TrainingRound>? _rounds;

  /// Раунды финального босса — редкие (сложные) слова уровней.
  List<TrainingRound>? _bossRounds;

  int _roomIndex = 0;
  int _chests = 0;
  int _torches = _maxTorches;
  int _earnedCoins = 0;
  int _earnedXp = 0;
  int _bossHits = 0;
  bool _bossFailed = false;

  /// Предметы, которые попали в сумку (без повторов).
  final List<LootItem> _loot = <LootItem>[];

  /// Предмет текущей комнаты (после победы над врагом).
  LootItem? _revealed;
  bool _duplicate = false;
  bool _wrong = false;
  bool _out = false;
  bool _answered = false;
  int _chosenIndex = -1;

  final List<RoundLog> _logs = <RoundLog>[];
  Timer? _advanceTimer;

  @override
  void initState() {
    super.initState();
    _rnd = widget.random ?? Random();
  }

  /// Инициализация раундов при первом доступном контенте Деревни.
  /// Этап 2 A3-07: слова приходят из villageContentProvider, а не из
  /// Dart-литералов; до загрузки экран показывает индикатор.
  void _initRounds(VillageContent content) {
    _rounds = buildTrainingRounds(
      pool: content.levels[widget.level - 1].allWords,
      count: _totalRooms,
      optionCount: 4,
      random: _rnd,
    );
    _bossRounds = _buildBossRounds(content);
  }

  /// Босс говорит редкими словами уровней 1..level. Если редких
  /// меньше трёх — добираем обычными словами уровня, чтобы бой
  /// был боём, а не одним вопросом.
  List<TrainingRound> _buildBossRounds(VillageContent content) {
    final List<SprintWord> pool = <SprintWord>[
      for (int l = 1; l <= widget.level; l++)
        ...content.levels[l - 1].allWords,
    ];
    final List<String> rare = <String>[];
    for (final SprintWord w in pool) {
      if (w.rare && !rare.contains(w.en)) {
        rare.add(w.en);
      }
    }
    if (rare.length < _minBossRounds) {
      final List<SprintWord> level = List<SprintWord>.of(
          content.levels[widget.level - 1].allWords)
        ..shuffle(_rnd);
      for (final SprintWord w in level) {
        if (rare.length >= _minBossRounds) break;
        if (!rare.contains(w.en)) rare.add(w.en);
      }
    }
    return buildScoutRounds(
      dueWords: rare,
      optionPool: pool,
      optionCount: 4,
      random: _rnd,
    );
  }

  @override
  void dispose() {
    _advanceTimer?.cancel();
    super.dispose();
  }

  bool get _isBossPhase => _roomIndex >= (_rounds?.length ?? 0);

  int get _bossRoundIndex => _roomIndex - (_rounds?.length ?? 0);

  bool get _isFinished =>
      _roomIndex >= (_rounds?.length ?? 0) + (_bossRounds?.length ?? 0);

  DungeonEnemy get _currentEnemy =>
      _isBossPhase ? dungeonBoss : dungeonEnemies[_roomIndex];

  TrainingRound get _currentRound => _isBossPhase
      ? _bossRounds![_bossRoundIndex]
      : _rounds![_roomIndex];

  // ---------- Игровая логика ----------

  Future<void> _onSelect(int index) async {
    if (_answered || _isFinished) return;
    final TrainingRound round = _currentRound;
    final bool isCorrect = isTrainingChoiceCorrect(
      options: round.options,
      correctIndex: round.correctIndex,
      selectedIndex: index,
    );
    ref.recordAttempt(
      exerciseId: round.word.idFor(widget.level),
      prompt: round.word.en,
      answer: round.options[index],
      expectedAnswers: <String>[round.options[round.correctIndex]],
      isCorrect: isCorrect,
    );

    _logs.add(RoundLog(
      en: round.word.en,
      ru: round.word.ru,
      wordId: round.word.idFor(widget.level),
      isNew: false,
      correct: isCorrect,
    ));

    setState(() {
      _answered = true;
      _chosenIndex = index;
    });

    if (isCorrect) {
      _earnedCoins += 15;
      _earnedXp += 10;
      if (_isBossPhase) {
        _bossHits += 1;
        ref.read(soundServiceProvider).play(SoundEffect.correct);
      } else {
        _chests += 1;
        final LootItem item = rollLoot(_rnd);
        final bool added =
            await ref.read(profileStoreProvider).addLootItem(item.id);
        _duplicate = !added;
        if (added) {
          _loot.add(item);
        } else {
          // Повторный предмет обмениваем на монеты.
          _earnedCoins += 20;
        }
        _revealed = item;
        ref.read(soundServiceProvider).play(SoundEffect.chest);
      }
    } else {
      _wrong = true;
      _torches -= 1;
      if (_isBossPhase) {
        // Босс получает ошибку в копилку: победы не будет.
        _bossFailed = true;
      }
      if (_torches <= 0) {
        _out = true;
      }
      ref.read(soundServiceProvider).play(SoundEffect.wrong);
    }
    ref.read(speechServiceProvider).speak(round.word.en);
    if (!mounted) return;
    setState(() {});
    _scheduleAdvance();
  }

  void _scheduleAdvance() {
    _advanceTimer?.cancel();
    _advanceTimer = Timer(const Duration(milliseconds: 1500), () {
      if (!mounted) return;
      setState(() {
        _roomIndex += 1;
        _answered = false;
        _chosenIndex = -1;
        _revealed = null;
        _duplicate = false;
        _wrong = false;
      });
      if (_out || _isFinished) {
        _finish();
      }
    });
  }

  Future<void> _finish() async {
    ref.read(soundServiceProvider).play(SoundEffect.win);
    final ProfileStore store = ref.read(profileStoreProvider);
    final bool bossVictory = _isFinished && !_bossFailed && !_out;
    if (bossVictory) {
      // Награда за поверженного босса + легендарный предмет.
      _earnedCoins += 50;
      _earnedXp += 25;
      final LootItem legendary = rollLegendaryLoot(_rnd);
      final bool added =
          await ref.read(profileStoreProvider).addLootItem(legendary.id);
      if (added) {
        _loot.add(legendary);
      } else {
        _earnedCoins += 40;
      }
    }
    final int score = _chests * 100 + (bossVictory ? 300 : 0);
    final int previousBest = store.trainingBestFor('raid', widget.level);

    // D-01: награда проходит через RewardService (повторяемое
    // начисление за каждую сессию); прогресс записывается отдельно и
    // баланс не меняет — RewardService единственный писатель баланса.
    try {
      await ref.read(rewardServiceProvider).grantRepeatable(
        xp: _earnedXp,
        coins: _earnedCoins,
      );
    } on GameFailure catch (error) {
      // Сбой записи награды (R42-09): успех не возвращается, прогресс
      // не сохраняем — повтор сессии начислит награду заново.
      ref.read(soundServiceProvider).play(SoundEffect.wrong);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Не удалось начислить награду: ${error.message}'),
        ),
      );
      return;
    }

    await store.saveTrainingResult(
      mode: 'raid',
      level: widget.level,
      score: score,
      earnedCoins: 0,
      earnedXp: 0,
    );

    if (!mounted) return;
    Navigator.of(context).pushReplacement(
      SoftRoute<void>(
        builder: (BuildContext context) => SessionResultScreen(
          world: widget.world,
          title: 'Подземелье',
          lootItems: [
            for (final LootItem item in _loot)
              '${item.name} · ${lootRarityLabel(item.rarity)}',
          ],
          lootTitle: 'Трофеи подземелья',
          outcome: SessionOutcome(
            level: widget.level,
            session: 0,
            isCheck: false,
            score: score,
            previousBest: previousBest,
            correctCount: _chests,
            totalCount: _logs.length,
            bestCombo: 0,
            coins: _earnedCoins,
            xp: _earnedXp,
            stars: null,
            rounds: List.of(_logs),
          ),
          onRetry: () {
            Navigator.of(context).pushReplacement(
              SoftRoute<void>(
                builder: (BuildContext context) => RaidScreen(
                  world: widget.world,
                  level: widget.level,
                ),
              ),
            );
          },
        ),
      ),
    );
  }

  // ---------- Отрисовка ----------

  @override
  Widget build(BuildContext context) {
    final VillageContent? content =
        ref.watch(villageContentProvider).valueOrNull;
    if (content != null && _rounds == null) {
      _initRounds(content);
    }
    if (_rounds == null) {
      // Контент ещё грузится: индикатор без слов.
      return Scaffold(
        appBar: AppBar(title: const Text('Подземелье'), centerTitle: true),
        body: const Center(child: CircularProgressIndicator()),
      );
    }
    if (_isFinished) {
      return const Scaffold(
        body: Center(child: CircularProgressIndicator()),
      );
    }

    final TrainingRound round = _currentRound;
    final TextTheme textTheme = Theme.of(context).textTheme;
    final DungeonEnemy enemy = _currentEnemy;

    return Scaffold(
      appBar: AppBar(
        title: const Text('Подземелье'),
        centerTitle: true,
        actions: const [VoiceToggle()],
      ),
      body: SafeArea(
        child: SingleChildScrollView(
          child: Column(
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
                child: Row(
                  children: [
                    const Icon(Icons.inventory_2,
                        color: Colors.amberAccent, size: 20),
                    const SizedBox(width: 6),
                    Text(
                      '$_chests',
                      style: textTheme.titleLarge
                          ?.copyWith(fontWeight: FontWeight.bold),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        _isBossPhase
                            ? 'Босс! Щит ${_bossRoundIndex + 1} из ${_bossRounds!.length}'
                            : 'Враг ${_roomIndex + 1} из $_totalRooms',
                        style: textTheme.bodySmall
                            ?.copyWith(color: Colors.white70),
                      ),
                    ),
                    for (int i = 0; i < _maxTorches; i++)
                      Icon(
                        i < _torches
                            ? Icons.local_fire_department
                            : Icons.local_fire_department_outlined,
                        color:
                            _torches <= 1 ? Colors.redAccent : Colors.orange,
                        size: 22,
                      ),
                  ],
                ),
              ),
              // Враг: до ответа — стоит, после верного — повержен.
              AnimatedScale(
                scale: _revealed != null ? 1.15 : 1.0,
                duration: const Duration(milliseconds: 400),
                curve: Curves.easeOutBack,
                child: Container(
                  margin: const EdgeInsets.symmetric(vertical: 10),
                  width: _isBossPhase ? 86 : 72,
                  height: _isBossPhase ? 86 : 72,
                  decoration: BoxDecoration(
                    color: _revealed != null
                        ? AppTheme.portalTeal.withValues(alpha: 0.35)
                        : (_isBossPhase
                            ? Colors.deepOrange.withValues(alpha: 0.30)
                            : Colors.white12),
                    shape: BoxShape.circle,
                    border: Border.all(
                      color: _isBossPhase ? Colors.redAccent : Colors.white54,
                      width: 2,
                    ),
                  ),
                  child: Icon(
                    enemy.icon,
                    color: _revealed != null
                        ? Colors.amberAccent
                        : Colors.white70,
                    size: _isBossPhase ? 42 : 34,
                  ),
                ),
              ),
              Text(
                _isBossPhase ? dungeonBoss.name : enemy.name,
                style: textTheme.titleSmall?.copyWith(
                  fontWeight: FontWeight.bold,
                  color: _isBossPhase ? Colors.redAccent : Colors.white,
                ),
              ),
              Text(
                _out
                    ? 'Факелы погасли — подземелье прервано…'
                    : _isBossPhase
                        ? (_wrong
                            ? 'Босс отбился! -1 факел'
                            : 'Босс ранен! ($_bossHits/${_bossRounds!.length})'
                                '${_bossHits == _bossRounds!.length ? ' Победа!' : ''}')
                        : (_revealed != null
                            ? '${enemy.name} повержен! '
                                'Лут: ${_revealed!.name} · '
                                '${lootRarityLabel(_revealed!.rarity)}'
                                '${_duplicate ? ' (повтор: +20 монет)' : ''}'
                            : 'Выбери верный перевод и одолей '
                                '${enemy.name.toLowerCase()}'),
                textAlign: TextAlign.center,
                style: textTheme.bodySmall?.copyWith(
                  color: _out
                      ? Colors.redAccent
                      : ((_revealed != null || (_isBossPhase && !_wrong))
                          ? Colors.amberAccent
                          : Colors.white70),
                ),
              ),
              WordPromptCard(en: round.word.en),
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 12, 16, 16),
                child: Wrap(
                  spacing: 10,
                  runSpacing: 10,
                  children: [
                    for (int i = 0; i < round.options.length; i++)
                      SizedBox(
                        width: (MediaQuery.of(context).size.width - 32 - 10) / 2,
                        height: 48,
                        child: AnswerChip(
                          label: round.options[i],
                          state: !_answered
                              ? ChipState.idle
                              : (i == round.correctIndex
                                  ? ChipState.correct
                                  : (i == _chosenIndex
                                      ? ChipState.wrong
                                      : ChipState.faded)),
                          onTap: () => _onSelect(i),
                        ),
                      ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}