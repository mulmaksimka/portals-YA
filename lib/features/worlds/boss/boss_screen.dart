import 'dart:async';
import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/sound/sound_service.dart';
import '../../../core/speech/speech_service.dart';
import '../../../core/storage/profile_store.dart';
import '../../../core/ui/soft_route.dart';
import '../../../data/loot_items.dart';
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
  static const int _totalShields = 12;
  static const int _maxLives = 3;

  /// На выбор перевода — 10 секунд.
  static const int _roundMs = 10000;

  late final Random _rnd;
  late final List<TrainingRound> _rounds;

  int _roundIndex = 0;
  int _shields = _totalShields;
  int _lives = _maxLives;
  int _combo = 0;
  int _lastExtraCombo = 0;
  bool _answered = false;
  int _chosenIndex = -1;
  bool _timeUp = false;

  final List<RoundLog> _logs = <RoundLog>[];
  Timer? _advanceTimer;

  @override
  void initState() {
    super.initState();
    _rnd = widget.random ?? Random();
    _rounds = buildMixedRounds(count: _totalShields, optionCount: 4, random: _rnd);
  }

  @override
  void dispose() {
    _advanceTimer?.cancel();
    super.dispose();
  }

  bool get _isFinished => _roundIndex >= _rounds.length;

  bool get _victory => _shields <= 0;

  // ---------- Игровая логика ----------

  void _onSelect(int index) {
    if (_answered || _isFinished) return;
    final TrainingRound round = _rounds[_roundIndex];
    final bool isCorrect = index == round.correctIndex;

    _logs.add(RoundLog(
      en: round.word.en,
      ru: round.word.ru,
      isNew: false,
      correct: isCorrect,
    ));

    setState(() {
      _answered = true;
      _chosenIndex = index;
    });

    if (isCorrect) {
      _combo += 1;
      _shields -= 1;
      if (_combo % 3 == 0 && _combo != _lastExtraCombo) {
        // Серия из трёх: сносим ещё один щит.
        _shields -= 1;
        _lastExtraCombo = _combo;
      }
      ref.read(soundServiceProvider).play(SoundEffect.correct);
    } else {
      _combo = 0;
      _lives -= 1;
      ref.read(soundServiceProvider).play(SoundEffect.wrong);
    }
    ref.read(speechServiceProvider).speak(round.word.en);

    if (_victory || _lives <= 0) {
      setState(() {});
      _finish();
      return;
    }
    _scheduleAdvance();
  }

  void _onTimeUp() {
    if (_answered || _isFinished) return;
    final TrainingRound round = _rounds[_roundIndex];
    _logs.add(RoundLog(
      en: round.word.en,
      ru: round.word.ru,
      isNew: false,
      correct: false,
    ));
    setState(() {
      _timeUp = true;
      _combo = 0;
      _lives -= 1;
    });
    ref.read(soundServiceProvider).play(SoundEffect.wrong);
    if (_lives <= 0) {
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
    final bool victory = _victory && _lives > 0;
    final ProfileStore store = ref.read(profileStoreProvider);
    int defeatedShields = _totalShields - _shields;
    if (defeatedShields < 0) {
      defeatedShields = 0;
    }
    if (defeatedShields > _totalShields) {
      defeatedShields = _totalShields;
    }
    final int score = defeatedShields * 50;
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
        await store.saveBossVictory(coins: rewardCoins, xp: rewardXp);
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
    if (_isFinished) {
      return const Scaffold(
        body: Center(child: CircularProgressIndicator()),
      );
    }

    final TrainingRound round = _rounds[_roundIndex];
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
                      'Щиты $_shields/$_totalShields',
                      style: textTheme.titleMedium
                          ?.copyWith(fontWeight: FontWeight.bold),
                    ),
                    const Spacer(),
                    for (int i = 0; i < _maxLives; i++)
                      Icon(
                        i < _lives
                            ? Icons.favorite
                            : Icons.favorite_border,
                        color: _lives <= 1 ? Colors.redAccent : Colors.white70,
                        size: 22,
                      ),
                  ],
                ),
              ),
              Padding(
                padding: const EdgeInsets.symmetric(
                    horizontal: 16, vertical: 8),
                child: LinearProgressIndicator(
                  value: _shields / _totalShields,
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
                _lives <= 0
                    ? 'Жизни кончились…'
                    : _timeUp
                        ? 'Время вышло: -1 жизнь'
                        : _answered
                            ? (_shields < _totalShields - 1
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
