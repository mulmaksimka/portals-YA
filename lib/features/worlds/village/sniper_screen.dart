import 'dart:async';
import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/sound/sound_service.dart';
import '../../../core/game/reward_service.dart';
import '../../../core/speech/speech_service.dart';
import '../../../core/storage/profile_store.dart';
import '../../../core/ui/soft_route.dart';
import '../../../data/content/village_content_provider.dart';
import '../../statistics/learning_attempt_history.dart';
import '../world_info.dart';
import 'session_outcome.dart';
import 'session_result_screen.dart';
import 'training_data.dart';
import 'training_widgets.dart';

/// «Снайпер» — тренировка на точность и реакцию.
///
/// Английское слово появляется в прицеле, а три перевода-мишени
/// быстро проносятся по трём дорожкам: каждая уходит за край экрана
/// и возвращается с другой стороны. Попади в верный перевод,
/// пока мишень не ушла: чем быстрее выстрел — тем больше бонус.
class SniperScreen extends ConsumerStatefulWidget {
  const SniperScreen({
    super.key,
    required this.world,
    required this.level,
    this.random,
  });

  final WorldInfo world;

  /// Номер уровня Деревни: 1..3.
  final int level;

  /// Источник случайности для тестов (иначе — системный).
  final Random? random;

  @override
  ConsumerState<SniperScreen> createState() => _SniperScreenState();
}

class _SniperScreenState extends ConsumerState<SniperScreen>
    with SingleTickerProviderStateMixin {
  /// Мишень висит на дорожке 6 секунд, потом «уходит» — промах.
  static const int _roundMs = 6000;

  List<TrainingRound>? _rounds;

  /// Качание мишеней: одна бесконечная анимация на весь экран.
  late final AnimationController _sway;

  int _roundIndex = 0;
  int _score = 0;
  int _combo = 0;
  int _bestCombo = 0;
  int _correctCount = 0;
  bool _answered = false;
  int _chosenIndex = -1;

  final List<RoundLog> _logs = <RoundLog>[];
  final Stopwatch _clock = Stopwatch();
  Timer? _roundTimer;
  Timer? _advanceTimer;

  @override
  void initState() {
    super.initState();
    _sway = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1500),
    )..repeat();
  }

  @override
  void dispose() {
    _roundTimer?.cancel();
    _advanceTimer?.cancel();
    _sway.dispose();
    super.dispose();
  }

  /// Инициализация раундов при первом доступном контенте Деревни.
  /// Этап 2 A3-07: слова приходят из villageContentProvider, а не из
  /// Dart-литералов; до загрузки экран показывает индикатор.
  void _initRounds(VillageContent content) {
    _rounds = buildTrainingRounds(
      pool: content.levels[widget.level - 1].allWords,
      count: 10,
      optionCount: 3,
      random: widget.random,
    );
    _startRound();
  }

  bool get _isFinished => _roundIndex >= _rounds!.length;

  void _startRound() {
    if (_isFinished) return;
    _roundTimer?.cancel();
    _clock
      ..reset()
      ..start();
    _roundTimer = Timer(const Duration(milliseconds: _roundMs), _onTimeUp);
    _sway.repeat();
  }

  // ---------- Игровая логика ----------

  void _onTap(int index) {
    if (_answered || _isFinished) return;
    final TrainingRound round = _rounds![_roundIndex];

    _roundTimer?.cancel();
    _clock.stop();
    final int speedBonus =
        (40 * (1 - min(1.0, _clock.elapsedMilliseconds / _roundMs))).round();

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
      _combo += 1;
      _bestCombo = max(_bestCombo, _combo);
      _correctCount += 1;
      _score += 100 + speedBonus;
      setState(() {
        _answered = true;
        _chosenIndex = index;
      });
      ref.read(soundServiceProvider).play(SoundEffect.correct);
      ref.read(speechServiceProvider).speak(round.word.en);
      _sway.stop();
    } else {
      _combo = 0;
      setState(() {
        _answered = true;
        _chosenIndex = index;
      });
      ref.read(soundServiceProvider).play(SoundEffect.wrong);
      ref.read(speechServiceProvider).speak(round.word.en);
    }
    _scheduleAdvance();
  }

  void _onTimeUp() {
    if (_answered || _isFinished) return;
    final TrainingRound round = _rounds![_roundIndex];
    _roundTimer?.cancel();
    _clock.stop();
    _combo = 0;
    _logs.add(RoundLog(
      en: round.word.en,
      ru: round.word.ru,
      wordId: round.word.idFor(widget.level),
      isNew: false,
      correct: false,
    ));
    setState(() {
      _answered = true;
      _chosenIndex = -1;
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
      });
      if (_isFinished) {
        _finish();
      } else {
        _startRound();
      }
    });
  }

  Future<void> _finish() async {
    ref.read(soundServiceProvider).play(SoundEffect.win);
    final ProfileStore store = ref.read(profileStoreProvider);
    final int previousBest = store.trainingBestFor('sniper', widget.level);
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
      mode: 'sniper',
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
          title: 'Снайпер',
          outcome: SessionOutcome(
            level: widget.level,
            session: 0,
            isCheck: false,
            score: _score,
            previousBest: previousBest,
            correctCount: _correctCount,
            totalCount: _rounds!.length,
            bestCombo: _bestCombo,
            coins: earnedCoins,
            xp: earnedXp,
            stars: null,
            rounds: List.of(_logs),
          ),
          onRetry: () {
            Navigator.of(context).pushReplacement(
              SoftRoute<void>(
                builder: (BuildContext context) => SniperScreen(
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

    // Мишени несутся по дорожкам в противофазе: каждая уходит
    // за край экрана и возвращается с другой стороны (обёртка).
    const List<double> directions = <double>[1.0, -1.0, 1.0];
    const List<double> phases = <double>[0.0, 0.4, 0.8];
    const List<double> lanes = <double>[-0.75, 0.0, 0.75];

    return Scaffold(
      appBar: AppBar(
        title: const Text('Снайпер'),
        centerTitle: true,
        actions: const [VoiceToggle()],
      ),
      body: SafeArea(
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
                  Text(
                    'Раунд ${_roundIndex + 1} из ${_rounds!.length}',
                    style: textTheme.bodySmall,
                  ),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 12),
              child: WordPromptCard(
                en: round.word.en,
                hint: 'Прицелься и попади в верный перевод!',
              ),
            ),
            Expanded(
              child: Center(
                child: SizedBox(
                  height: 260,
                  child: AnimatedBuilder(
                    animation: _sway,
                    builder: (BuildContext context, Widget? child) {
                      return Stack(
                        children: [
                          for (int i = 0; i < round.options.length; i++)
                            Align(
                              // Фаза мишени: (значение качания + сдвиг) по модулю 1.
                              // При обратном направлении фаза зеркалится, чтобы
                              // мишень шла справа налево через весь диапазон.
                              alignment: Alignment(
                                -1.8 +
                                    3.6 *
                                        (directions[i] < 0
                                            ? 1.0 - ((_sway.value + phases[i]) % 1.0)
                                            : ((_sway.value + phases[i]) % 1.0)),
                                lanes[i],
                              ),
                              child: SizedBox(
                                width: 170,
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
                                  onTap: () => _onTap(i),
                                ),
                              ),
                            ),
                        ],
                      );
                    },
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
