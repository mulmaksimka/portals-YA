import 'dart:async';
import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/sound/sound_service.dart';
import '../../../core/game/boss_fight.dart';
import '../../../core/game/reward_service.dart';
import '../../../core/time/calendar_policy.dart';
import '../../../core/speech/speech_service.dart';
import '../../../core/storage/profile_store.dart';
import '../../../core/ui/soft_route.dart';
import '../../../data/loot_items.dart';
import '../../../data/content/village_content_provider.dart';
import '../../statistics/learning_attempt_history.dart';
import '../village/session_outcome.dart';
import '../village/session_result_screen.dart';
import '../village/training_data.dart';
import '../village/training_widgets.dart';
import '../world_info.dart';

/// «Босс-файт» — еженедельное испытание.
///
/// Титан Молчания запечатал порталы. У него 12 щитов: каждый верный
/// ответ сбивает щит (каждый третий подряд — сразу два), ошибка или
/// опоздание стоят жизни. Три жизни — и босс устоял, но награду
/// (200 монет, 150 опыта и легендарный предмет) забирают только раз
/// в неделю — таково правило испытания.
class BossScreen extends ConsumerStatefulWidget {
  const BossScreen({super.key, required this.world, this.random});

  final WorldInfo world;

  /// Источник случайности для тестов.
  final Random? random;

  @override
  ConsumerState<BossScreen> createState() => _BossScreenState();
}

class _BossScreenState extends ConsumerState<BossScreen> {
  /// На выбор перевода — 10 секунд.
  static const int _roundMs = 10000;

  /// Правила боя — щиты, жизни и серии — в чистом классе BossFight.
  final BossFight _fight = BossFight();

  late final Random _rnd;
  List<TrainingRound>? _rounds;

  /// A3-06 этап 2б: уровень слова из контента — для exerciseId = wordId.
  final Map<String, int> _levelByEn = <String, int>{};

  int _roundIndex = 0;
  bool _answered = false;
  int _chosenIndex = -1;
  bool _timeUp = false;

  final List<RoundLog> _logs = <RoundLog>[];
  Timer? _advanceTimer;

  @override
  void initState() {
    super.initState();
    _rnd = widget.random ?? Random();
  }

  void _initRounds(VillageContent content) {
    _levelByEn
      ..clear()
      ..addEntries(<MapEntry<String, int>>[
        for (int i = 0; i < content.levels.length; i++)
          for (final SprintWord w in content.levels[i].allWords)
            MapEntry<String, int>(w.en, i + 1),
      ]);
    _rounds = buildMixedRounds(
      pool: <SprintWord>[
        for (final VillageLevelWords data in content.levels) ...data.allWords,
      ],
      count: _fight.totalShields,
      optionCount: 4,
      random: _rnd,
    );
  }

  @override
  void dispose() {
    _advanceTimer?.cancel();
    super.dispose();
  }

  bool get _isFinished => _roundIndex >= _rounds!.length;

  // ---------- Игровая логика ----------

  void _onSelect(int index) {
    if (_answered || _isFinished) return;
    final TrainingRound round = _rounds![_roundIndex];
    final bool isCorrect = isTrainingChoiceCorrect(
      options: round.options,
      correctIndex: round.correctIndex,
      selectedIndex: index,
    );
    ref.recordAttempt(
      exerciseId: wordIdFor(_levelByEn[round.word.en] ?? 1, round.word.en),
      prompt: round.word.en,
      answer: round.options[index],
      expectedAnswers: <String>[round.options[round.correctIndex]],
      isCorrect: isCorrect,
    );

    _logs.add(RoundLog(
      en: round.word.en,
      ru: round.word.ru,
      wordId: wordIdFor(_levelByEn[round.word.en] ?? 1, round.word.en),
      isNew: false,
      correct: isCorrect,
    ));

    setState(() {
      _answered = true;
      _chosenIndex = index;
    });

    final BossRoundOutcome outcome = _fight.answer(isCorrect);
    ref.read(soundServiceProvider).play(
        outcome.correct ? SoundEffect.correct : SoundEffect.wrong);
    ref.read(speechServiceProvider).speak(round.word.en);

    if (_fight.finished) {
      setState(() {});
      _finish();
      return;
    }
    _scheduleAdvance();
  }

  void _onTimeUp() {
    if (_answered || _isFinished) return;
    final TrainingRound round = _rounds![_roundIndex];
    _logs.add(RoundLog(
      en: round.word.en,
      ru: round.word.ru,
      wordId: wordIdFor(_levelByEn[round.word.en] ?? 1, round.word.en),
      isNew: false,
      correct: false,
    ));
    setState(() {
      _timeUp = true;
      _fight.answer(false);
    });
    ref.read(soundServiceProvider).play(SoundEffect.wrong);
    if (_fight.finished) {
      setState(() {});
      _finish();
      return;
    }
    _scheduleAdvance();
  }

  void _scheduleAdvance() {
    _advanceTimer?.cancel();
    _advanceTimer = Timer(const Duration(milliseconds: 1400), () {
      if (!mounted) return;
      setState(() {
        _roundIndex += 1;
        _answered = false;
        _chosenIndex = -1;
        _timeUp = false;
      });
      // Раунды кончились, а щиты целы — босс устоял.
      if (_isFinished) {
        _finish();
      }
    });
  }

  Future<void> _finish() async {
    final bool victory = _fight.victory && _fight.lives > 0;
    final ProfileStore store = ref.read(profileStoreProvider);
    final int defeatedShields = _fight.defeatedShields;
    final int score = _fight.score;
    final int previousBest = store.trainingBestFor('boss', 0);

    int rewardCoins = 0;
    int rewardXp = 0;
    String? lootLine;
    if (victory) {
      if (store.isBossReady()) {
        rewardCoins = 200;
        rewardXp = 150;
        final LootItem item = rollLegendaryLoot(_rnd);
        final bool added = await store.addLootItem(item.id);
        if (!added) {
          // Повторный легендарный предмет — обмен на монеты.
          rewardCoins += 40;
        } else {
          lootLine = '${item.name} · легендарный';
        }
        // D-01: награда за первую победу недели — идемпотентное
        // событие с eventId по дню недели: повтор того же дня не
        // удвоит награду даже при ретрае после сбоя записи отметки.
        try {
          await ref.read(rewardServiceProvider).grant(
            eventId: 'boss:victory:'
                '${CalendarPolicy.reviewDay(DateTime.now())}',
            reward: Reward(xp: rewardXp, coins: rewardCoins),
          );
        } on GameFailure catch (error) {
          ref.read(soundServiceProvider).play(SoundEffect.wrong);
          if (!mounted) return;
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text('Не удалось начислить награду: ${error.message}'),
            ),
          );
          return;
        }
        await store.saveBossVictory(coins: 0, xp: 0);
      } else {
        lootLine = 'Тренировка: награда за эту неделю уже получена';
      }
    }

    await store.saveTrainingResult(
      mode: 'boss',
      level: 0,
      score: score,
      earnedCoins: 0,
      earnedXp: 0,
    );

    ref.read(soundServiceProvider).play(victory ? SoundEffect.win : SoundEffect.wrong);
    if (!mounted) return;
    Navigator.of(context).pushReplacement(
      SoftRoute<void>(
        builder: (BuildContext context) => SessionResultScreen(
          world: widget.world,
          title: victory ? 'Босс повержен!' : 'Босс устоял',
          lootItems: lootLine != null ? <String>[lootLine] : const <String>[],
          lootTitle: victory ? 'Награда босса' : 'Найдено в рейде',
          outcome: SessionOutcome(
            level: 0,
            session: 0,
            isCheck: false,
            score: score,
            previousBest: previousBest,
            correctCount: defeatedShields,
            totalCount: _logs.length,
            bestCombo: 0,
            coins: rewardCoins,
            xp: rewardXp,
            stars: null,
            rounds: List.of(_logs),
          ),
          onRetry: () {
            Navigator.of(context).pushReplacement(
              SoftRoute<void>(
                builder: (BuildContext context) =>
                    BossScreen(world: widget.world),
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
      return const Scaffold(
        body: Center(child: CircularProgressIndicator()),
      );
    }
    if (_isFinished) {
      return const Scaffold(
        body: Center(child: CircularProgressIndicator()),
      );
    }

    final TrainingRound round = _rounds![_roundIndex];
    final TextTheme textTheme = Theme.of(context).textTheme;

    return Scaffold(
      appBar: AppBar(
        title: const Text('Босс-файт'),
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
                    const Icon(Icons.shield,
                        color: Colors.redAccent, size: 20),
                    const SizedBox(width: 6),
                    Text(
                      'Щиты ${_fight.shields}/${_fight.totalShields}',
                      style: textTheme.titleMedium
                          ?.copyWith(fontWeight: FontWeight.bold),
                    ),
                    const Spacer(),
                    for (int i = 0; i < _fight.maxLives; i++)
                      Icon(
                        i < _fight.lives
                            ? Icons.favorite
                            : Icons.favorite_border,
                        color: _fight.lives <= 1 ? Colors.redAccent : Colors.white70,
                        size: 22,
                      ),
                  ],
                ),
              ),
              Padding(
                padding: const EdgeInsets.symmetric(
                    horizontal: 16, vertical: 8),
                child: LinearProgressIndicator(
                  value: _fight.shields / _fight.totalShields,
                  minHeight: 8,
                  borderRadius: BorderRadius.circular(4),
                  color: Colors.redAccent,
                ),
              ),
              // Титан: трясётся под ударами и дышит в покое.
              TweenAnimationBuilder<double>(
                duration: const Duration(milliseconds: 1200),
                tween: Tween<double>(begin: 0, end: 1),
                curve: Curves.easeOut,
                builder: (BuildContext context, double value, Widget? child) {
                  return Transform.scale(
                    scale: 1 + 0.08 * value * (_answered && !_timeUp ? 1 : 0),
                    child: child,
                  );
                },
                child: Container(
                  margin: const EdgeInsets.symmetric(vertical: 10),
                  width: 80,
                  height: 80,
                  decoration: BoxDecoration(
                    gradient: const LinearGradient(
                      colors: [Colors.redAccent, Colors.deepOrange],
                    ),
                    shape: BoxShape.circle,
                    border: Border.all(color: Colors.white24, width: 2),
                  ),
                  child: const Icon(Icons.whatshot,
                      color: Colors.white, size: 40),
                ),
              ),
              Text(
                _fight.lives <= 0
                    ? 'Жизни кончились…'
                    : _timeUp
                        ? 'Время вышло: -1 жизнь'
                        : _answered
                            ? (_fight.shields < _fight.totalShields - 1
                                ? 'Щит пробит — и ещё один!'
                                : 'Щит пробит!')
                            : 'Пробей щиты Титана Молчания',
                style: textTheme.bodySmall
                    ?.copyWith(color: Colors.white70),
              ),
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 10),
                child: TweenAnimationBuilder<double>(
                  key: ValueKey<int>(_roundIndex),
                  tween: Tween<double>(begin: 1, end: 0),
                  duration: const Duration(milliseconds: _roundMs),
                  curve: Curves.linear,
                  onEnd: _onTimeUp,
                  builder: (BuildContext context, double value, _) {
                    return SizedBox(
                      width: 240,
                      height: 8,
                      child: LinearProgressIndicator(
                        value: value,
                        minHeight: 8,
                        borderRadius: BorderRadius.circular(4),
                      ),
                    );
                  },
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
