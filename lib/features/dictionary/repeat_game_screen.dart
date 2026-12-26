import 'dart:async';
import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/sound/sound_service.dart';
import '../../core/game/reward_service.dart';
import '../../core/speech/speech_service.dart';
import '../../core/storage/profile_store.dart';
import '../../core/theme/app_theme.dart';
import '../../core/ui/soft_route.dart';
import '../../data/content/village_content_provider.dart';
import '../../data/content/word_id.dart';
import '../statistics/learning_attempt_history.dart';
import '../worlds/village/session_outcome.dart';
import '../worlds/village/session_result_screen.dart';
import '../worlds/village/training_data.dart';
import '../worlds/village/training_widgets.dart';
import '../worlds/world_info.dart';

/// Мини-игра на повторение: короткий набор вопросов из слов,
/// которые игрок отложил «на повторение» после уроков
/// (и из избранных). Верные ответы записываются в график SM-2,
/// так что повторённые слова неспешно отдаляются.
class RepeatGameScreen extends ConsumerStatefulWidget {
  const RepeatGameScreen({super.key, required this.world, this.random});

  final WorldInfo world;

  /// Источник случайности для тестов.
  final Random? random;

  @override
  ConsumerState<RepeatGameScreen> createState() => _RepeatGameScreenState();
}

class _RepeatGameScreenState extends ConsumerState<RepeatGameScreen> {
  static const int _maxRounds = 8;

  late final Random _rnd;

  /// A3-06 этап 2б: уровень слова из контента — для exerciseId = wordId.
  final Map<String, int> _levelByEn = <String, int>{};
  List<TrainingRound>? _rounds;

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

  void _initRounds(VillageContent content) {
    final ProfileStore store = ref.read(profileStoreProvider);
    final Set<String> poolIds = <String>{...store.repeats, ...store.favorites};
    _levelByEn
      ..clear()
      ..addEntries(<MapEntry<String, int>>[
        for (int i = 0; i < content.levels.length; i++)
          for (final SprintWord w in content.levels[i].allWords)
            MapEntry<String, int>(w.en, i + 1),
      ]);
    // A3-06 этап 3: repeats/favorites хранят wordId. Совпадение — по
    // wordId, а для legacy-написаний — умным разбором (enFromWordId).
    final Set<String> poolEn = <String>{
      for (final String id in poolIds) enFromWordId(id) ?? id,
    };
    final List<SprintWord> dict = <SprintWord>[
      for (final VillageLevelWords level in content.levels) ...level.allWords,
    ];
    final List<String> chosen = <String>[
      for (final SprintWord w in dict)
        if (poolIds.contains(w.id) || poolEn.contains(w.en))
          w.id ?? wordIdFor(_levelByEn[w.en] ?? 1, w.en),
    ];
    if (chosen.length > _maxRounds) {
      chosen.removeRange(_maxRounds, chosen.length);
    }
    _rounds = buildScoutRounds(
      dueWords: chosen,
      optionPool: dict,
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
    final bool allPassed = _correct == _rounds!.length && _rounds!.isNotEmpty;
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
      mode: 'repeat',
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
          title: 'Мини-игра на повторение',
          outcome: SessionOutcome(
            level: 0,
            session: 0,
            isCheck: false,
            score: score,
            previousBest: store.trainingBestFor('repeat', 0),
            correctCount: _correct,
            totalCount: _rounds!.length,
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
                    RepeatGameScreen(world: widget.world),
              ),
            );
          },
        ),
      ),
    );
  }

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

    if (_rounds!.isEmpty) {
      final TextTheme textTheme = Theme.of(context).textTheme;
      return Scaffold(
        appBar: AppBar(
          title: const Text('Мини-игра на повторение'),
          centerTitle: true,
        ),
        body: SafeArea(
          child: Center(
            child: Padding(
              padding: const EdgeInsets.all(24),
              child: Text(
                'Здесь пока нет слов. Отложи слова «на повторение» '
                'в словаре или после урока — и играй!',
                textAlign: TextAlign.center,
                style: textTheme.bodySmall?.copyWith(color: Colors.white70),
              ),
            ),
          ),
        ),
      );
    }

    final TrainingRound round = _rounds![_roundIndex];
    final TextTheme textTheme = Theme.of(context).textTheme;

    return Scaffold(
      appBar: AppBar(
        title: const Text('Мини-игра на повторение'),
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
                    const Icon(Icons.sports_esports,
                        color: AppTheme.portalTeal, size: 20),
                    const SizedBox(width: 6),
                    Text(
                      'Слово ${_roundIndex + 1} из ${_rounds!.length}',
                      style: textTheme.titleMedium
                          ?.copyWith(fontWeight: FontWeight.bold),
                    ),
                  ],
                ),
              ),
              Text(
                'Верные ответы отдаляют следующую встречу со словом',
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