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
import '../village/session_outcome.dart';
import '../village/session_result_screen.dart';
import '../village/training_data.dart';
import '../village/training_widgets.dart';
import '../world_info.dart';

/// «Разведка» — интервальное повторение слов по упрощённому SM-2.
///
/// Слова, которые пора повторять, приходят раундами без таймера.
/// Верные ответы отдаляют следующую встречу (1 → 3 → 6 дней, дальше
/// интервал растёт умножением), ошибки возвращают слово на завтра.
/// Если повторять нечего — разведка честно отдыхает.
class ScoutScreen extends ConsumerStatefulWidget {
  const ScoutScreen({super.key, required this.world, this.random});

  final WorldInfo world;

  /// Источник случайности для тестов.
  final Random? random;

  @override
  ConsumerState<ScoutScreen> createState() => _ScoutScreenState();
}

class _ScoutScreenState extends ConsumerState<ScoutScreen> {
  static const int _maxRounds = 8;

  late final Random _rnd;
  List<TrainingRound>? _rounds;

  /// A3-06 этап 2б: уровень слова из контента — для exerciseId = wordId.
  final Map<String, int> _levelByEn = <String, int>{};

  int _roundIndex = 0;
  int _correct = 0;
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
    final ProfileStore store = ref.read(profileStoreProvider);
    final List<SprintWord> pool = _scoutPool(store, content);
    final List<String> due = store.scoutDueWords(
      pool: <String>[
        for (final SprintWord w in pool) w.idFor(_levelByEn[w.en] ?? 1),
      ],
      limit: _maxRounds,
    );
    _rounds = buildScoutRounds(
      dueWords: due,
      optionPool: pool,
      optionCount: 4,
      random: _rnd,
    );
  }

  /// Пул разведки: слова уровней, до которых игрок уже дошёл —
  /// первый уровень всегда, дальше по мере пройденных сессий.
  List<SprintWord> _scoutPool(ProfileStore store, VillageContent content) {
    final List<SprintWord> pool = <SprintWord>[];
    void addLevel(int index) {
      for (final SprintWord w in content.levels[index].allWords) {
        _levelByEn[w.en] = index + 1;
        pool.add(w);
      }
    }
    _levelByEn.clear();
    addLevel(0);
    if (content.levels.length > 1 && store.sessionsDoneFor(1) >= 1) {
      addLevel(1);
    }
    if (content.levels.length > 2 && store.sessionsDoneFor(2) >= 1) {
      addLevel(2);
    }
    return pool;
  }

  @override
  void dispose() {
    _advanceTimer?.cancel();
    super.dispose();
  }

  bool get _isFinished => _roundIndex >= (_rounds?.length ?? 0);

  // ---------- Игровая логика ----------

  Future<void> _onSelect(int index) async {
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
      wordId: round.word.idFor(_levelByEn[round.word.en] ?? 1),
      isNew: false,
      correct: isCorrect,
    ));

    setState(() {
      _answered = true;
      _chosenIndex = index;
    });
    ref.read(soundServiceProvider)
        .play(isCorrect ? SoundEffect.correct : SoundEffect.wrong);
    ref.read(speechServiceProvider).speak(round.word.en);

    // Слово сразу уходит в график повторения — до экрана результата.
    await ref
        .read(profileStoreProvider)
        .scoutAnswer(round.word.idFor(_levelByEn[round.word.en] ?? 1),
            correct: isCorrect);
    if (isCorrect) {
      _correct += 1;
    }
    if (!mounted) return;
    setState(() {});
    _scheduleAdvance();
  }

  void _scheduleAdvance() {
    _advanceTimer?.cancel();
    _advanceTimer = Timer(const Duration(milliseconds: 1500), () {
      if (!mounted) return;
      setState(() {
        _roundIndex += 1;
        _answered = false;
        _chosenIndex = -1;
      });
      if (_isFinished) {
        _finish();
      }
    });
  }

  Future<void> _finish() async {
    final ProfileStore store = ref.read(profileStoreProvider);
    final bool allPassed =
        _correct == (_rounds?.length ?? 0) && (_rounds?.isNotEmpty ?? false);
    final int earnedCoins = _correct * 10 + (allPassed ? 20 : 0);
    final int earnedXp = _correct * 5;
    final int score = _correct * 100;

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
      mode: 'scout',
      level: 0,
      score: score,
      earnedCoins: 0,
      earnedXp: 0,
    );

    ref.read(soundServiceProvider).play(SoundEffect.win);
    if (!mounted) return;
    Navigator.of(context).pushReplacement(
      SoftRoute<void>(
        builder: (BuildContext context) => SessionResultScreen(
          world: widget.world,
          title: 'Разведка',
          outcome: SessionOutcome(
            level: 0,
            session: 0,
            isCheck: false,
            score: score,
            previousBest: store.trainingBestFor('scout', 0),
            correctCount: _correct,
            totalCount: _rounds?.length ?? 0,
            bestCombo: 0,
            coins: earnedCoins,
            xp: earnedXp,
            stars: null,
            rounds: List.of(_logs),
          ),
          onRetry: () {
            Navigator.of(context).pushReplacement(
              SoftRoute<void>(
                builder: (BuildContext context) =>
                    ScoutScreen(world: widget.world),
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
    final List<TrainingRound>? prepared = _rounds;
    // Контент ещё грузится: индикатор без слов.
    if (prepared == null) {
      return Scaffold(
        appBar: AppBar(title: const Text('Разведка'), centerTitle: true),
        body: const Center(child: CircularProgressIndicator()),
      );
    }
    // Пустой список раундов — нечего повторять: экран отдыха.
    if (prepared.isEmpty) {
      final TextTheme textTheme = Theme.of(context).textTheme;
      return Scaffold(
        appBar: AppBar(
          title: const Text('Разведка'),
          centerTitle: true,
          actions: const [VoiceToggle()],
        ),
        body: SafeArea(
          child: Center(
            child: Padding(
              padding: const EdgeInsets.all(24),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Container(
                    width: 72,
                    height: 72,
                    decoration: BoxDecoration(
                      gradient: const LinearGradient(
                        colors: [AppTheme.portalPurple, AppTheme.portalTeal],
                      ),
                      shape: BoxShape.circle,
                      border: Border.all(color: Colors.white54, width: 2),
                    ),
                    child:
                        const Icon(Icons.travel_explore,
                            color: Colors.white, size: 36),
                  ),
                  const SizedBox(height: 14),
                  Text('Повторять нечего!', style: textTheme.titleMedium),
                  const SizedBox(height: 6),
                  Text(
                    'Все слова в графике повторения. '
                    'Разведка не ждёт — возвращайся завтра, когда подойдёт срок.',
                    textAlign: TextAlign.center,
                    style: textTheme.bodySmall
                        ?.copyWith(color: Colors.white70),
                  ),
                ],
              ),
            ),
          ),
        ),
      );
    }

    final TrainingRound round = prepared[_roundIndex];
    final TextTheme textTheme = Theme.of(context).textTheme;

    if (_isFinished) {
      return const Scaffold(
        body: Center(child: CircularProgressIndicator()),
      );
    }

    return Scaffold(
      appBar: AppBar(
        title: const Text('Разведка'),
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
                    const Icon(Icons.travel_explore,
                        color: AppTheme.portalTeal, size: 20),
                    const SizedBox(width: 6),
                    Text(
                      'Слово ${_roundIndex + 1} из ${prepared.length}',
                      style: textTheme.titleMedium
                          ?.copyWith(fontWeight: FontWeight.bold),
                    ),
                  ],
                ),
              ),
              Text(
                _answered
                    ? 'Верные ответы отдаляют встречу, ошибки — приближают'
                    : 'Повторяй слова, пока они не забудутся',
                style: textTheme.bodySmall?.copyWith(color: Colors.white70),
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