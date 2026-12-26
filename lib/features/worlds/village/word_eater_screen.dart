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
import '../../statistics/learning_attempt_history.dart';
import '../world_info.dart';
import 'session_outcome.dart';
import 'session_result_screen.dart';
import 'training_data.dart';
import 'training_widgets.dart';

/// «Словоед» — тренировка с голодным существом.
///
/// Словоед голоден: покажи ему верный перевод слова из шести —
/// и он «хрумкнет» и подрастёт. Ошибка или опоздание — икра и минус
/// жизнь. Три икры — Словоед наелся и убежал, сессия обрывается.
class WordEaterScreen extends ConsumerStatefulWidget {
  const WordEaterScreen({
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
  ConsumerState<WordEaterScreen> createState() => _WordEaterScreenState();
}

class _WordEaterScreenState extends ConsumerState<WordEaterScreen> {
  static const int _totalRounds = 10;
  static const int _maxLives = 3;

  /// На выбор перевода — 8 секунд.
  static const int _roundMs = 8000;

  List<TrainingRound>? _rounds;

  int _roundIndex = 0;
  int _score = 0;
  int _correctCount = 0;
  int _combo = 0;
  int _bestCombo = 0;
  int _lives = _maxLives;
  bool _full = false;
  bool _answered = false;
  int _chosenIndex = -1;
  bool _timeUp = false;

  final List<RoundLog> _logs = <RoundLog>[];
  Timer? _advanceTimer;

  @override
  void initState() {
    super.initState();
  }

  @override
  void dispose() {
    _advanceTimer?.cancel();
    super.dispose();
  }

  /// Инициализация раундов при первом доступном контенте Деревни.
  /// Этап 2 A3-07: слова приходят из villageContentProvider, а не из
  /// Dart-литералов; до загрузки экран показывает индикатор.
  void _initRounds(VillageContent content) {
    _rounds = buildTrainingRounds(
      pool: content.levels[widget.level - 1].allWords,
      count: _totalRounds,
      optionCount: 6,
      random: widget.random,
    );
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

    if (isCorrect) {
      _score += 100;
      _correctCount += 1;
      _combo += 1;
      _bestCombo = max(_bestCombo, _combo);
      setState(() {
        _answered = true;
        _chosenIndex = index;
      });
      ref.read(soundServiceProvider).play(SoundEffect.correct);
    } else {
      _combo = 0;
      _lives -= 1;
      if (_lives <= 0) {
        _full = true;
      }
      setState(() {
        _answered = true;
        _chosenIndex = index;
      });
      ref.read(soundServiceProvider).play(SoundEffect.wrong);
    }
    ref.read(speechServiceProvider).speak(round.word.en);
    _scheduleAdvance();
  }

  void _onTimeUp() {
    if (_answered || _isFinished) return;
    final TrainingRound round = _rounds![_roundIndex];
    _combo = 0;
    _lives -= 1;
    if (_lives <= 0) {
      _full = true;
    }
    _logs.add(RoundLog(
      en: round.word.en,
      ru: round.word.ru,
      wordId: round.word.idFor(widget.level),
      isNew: false,
      correct: false,
    ));
    setState(() {
      _answered = true;
      _timeUp = true;
    });
    ref.read(soundServiceProvider).play(SoundEffect.wrong);
    ref.read(speechServiceProvider).speak(round.word.en);
    _scheduleAdvance();
  }

  void _scheduleAdvance() {
    _advanceTimer?.cancel();
    _advanceTimer = Timer(const Duration(milliseconds: 1100), () {
      if (!mounted) return;
      setState(() {
        _roundIndex += 1;
        _answered = false;
        _chosenIndex = -1;
        _timeUp = false;
      });
      if (_full || _isFinished) {
        _finish();
      }
    });
  }

  Future<void> _finish() async {
    ref.read(soundServiceProvider).play(SoundEffect.win);
    final ProfileStore store = ref.read(profileStoreProvider);
    final int previousBest =
        store.trainingBestFor('wordEater', widget.level);
    final int earnedCoins = _score ~/ 2;
    final int earnedXp = _score ~/ 3;

    // D-01: награда проходит через RewardService (повторяемое
    // начисление за каждую сессию); прогресс записывается отдельно и
    // баланс не меняет — RewardService единственный писатель баланса.
    try {
      await ref.read(rewardServiceProvider).grantRepeatable(
        xp: earnedXp,
        coins: earnedCoins,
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
      mode: 'wordEater',
      level: widget.level,
      score: _score,
      earnedCoins: 0,
      earnedXp: 0,
    );

    if (!mounted) return;
    Navigator.of(context).pushReplacement(
      SoftRoute<void>(
        builder: (BuildContext context) => SessionResultScreen(
          world: widget.world,
          title: 'Словоед',
          outcome: SessionOutcome(
            level: widget.level,
            session: 0,
            isCheck: false,
            score: _score,
            previousBest: previousBest,
            correctCount: _correctCount,
            totalCount: _logs.length,
            bestCombo: _bestCombo,
            coins: earnedCoins,
            xp: earnedXp,
            stars: null,
            rounds: List.of(_logs),
          ),
          onRetry: () {
            Navigator.of(context).pushReplacement(
              SoftRoute<void>(
                builder: (BuildContext context) => WordEaterScreen(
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
    // Словоед растёт с каждым «хрумом».
    final double growth = 1 + 0.07 * _correctCount;

    return Scaffold(
      appBar: AppBar(
        title: const Text('Словоед'),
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
                    const Icon(Icons.monetization_on,
                        color: Colors.amberAccent, size: 20),
                    const SizedBox(width: 6),
                    Text(
                      '$_score',
                      style: textTheme.titleLarge
                          ?.copyWith(fontWeight: FontWeight.bold),
                    ),
                    const Spacer(),
                    for (int i = 0; i < _maxLives; i++)
                      Icon(
                        i < _lives ? Icons.favorite : Icons.favorite_border,
                        color: _lives <= 1
                            ? Colors.redAccent
                            : Colors.pinkAccent,
                        size: 22,
                      ),
                  ],
                ),
              ),
              AnimatedScale(
                scale: growth,
                duration: const Duration(milliseconds: 400),
                curve: Curves.easeOutBack,
                child: Container(
                  margin: const EdgeInsets.symmetric(vertical: 10),
                  width: 72,
                  height: 72,
                  decoration: BoxDecoration(
                    gradient: const LinearGradient(
                      colors: [AppTheme.portalPurple, AppTheme.portalTeal],
                    ),
                    shape: BoxShape.circle,
                    border: Border.all(color: Colors.white54, width: 2),
                  ),
                  child: const Icon(Icons.pets, color: Colors.white, size: 32),
                ),
              ),
              Text(
                _full
                    ? 'Словоед наелся и убежал…'
                    : (_timeUp
                        ? 'Словоед не дождался: -1 жизнь'
                        : (_answered ? 'Хрум! Вкусно!' : 'Накорми Словоеда')),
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
                        width: (MediaQuery.of(context).size.width - 32 - 20) / 2,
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
