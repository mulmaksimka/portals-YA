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
import '../../../data/content/word_id.dart';
import '../../statistics/learning_attempt_history.dart';
import 'session_outcome.dart';
import 'session_result_screen.dart';
import 'training_data.dart';
import 'training_widgets.dart';
import '../world_info.dart';

/// Тренировка по ошибкам: короткий набор вопросов из слов, на которых
/// последняя попытка была неверной (INC-051, история попыток).
///
/// По шаблону [RepeatGameScreen]: выбор варианта, запись попытки
/// [AttemptRecording.recordAttempt] — верный ответ снимает ошибку из
/// списка, а [ProfileStore.scoutAnswer] возвращает слово в единый
/// контур SM-2 (DEC-020). Награда — только через RewardService (D-01).
class ErrorReviewTrainingScreen extends ConsumerStatefulWidget {
  const ErrorReviewTrainingScreen({
    super.key,
    required this.world,
    required this.words,
    this.random,
  });

  final WorldInfo world;

  /// Слова тренировки: английские варианты (exerciseId из истории
  /// попыток). Слова вне словаря Деревни пропускаются — раунды
  /// собираются только из словарных слов.
  final List<String> words;

  /// Источник случайности для тестов (иначе — системный).
  final Random? random;

  @override
  ConsumerState<ErrorReviewTrainingScreen> createState() =>
      _ErrorReviewTrainingScreenState();
}

class _ErrorReviewTrainingScreenState
    extends ConsumerState<ErrorReviewTrainingScreen> {
  static const int _maxRounds = 8;

  late final Random _rnd;
  List<TrainingRound>? _rounds;

  /// A3-06 этап 2б: exerciseId попытки = wordId слова. Исторические
  /// записи из widget.words могут быть wordId («1:cat») или legacy en —
  /// нормализуем к en для поиска в контенте, а оригинальный exerciseId
  /// сохраняем, чтобы попытка списалась с той же группой ошибок.
  final Map<String, String> _originalIdByEn = <String, String>{};
  final Map<String, int> _levelByEn = <String, int>{};

  /// A3-06 этап 3: единый wordId тренировки — тот же, по которому
  /// записывается попытка (exerciseId) и статистика SM-2 (scoutAnswer).
  String _resolveWordId(String en) =>
      _originalIdByEn[en] ?? wordIdFor(_levelByEn[en] ?? 1, en);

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
    _levelByEn
      ..clear()
      ..addEntries(<MapEntry<String, int>>[
        for (int i = 0; i < content.levels.length; i++)
          for (final SprintWord w in content.levels[i].allWords)
            MapEntry<String, int>(w.en, i + 1),
      ]);
    final List<String> chosen = <String>[
      for (final String raw in widget.words) enFromWordId(raw) ?? raw,
    ];
    _originalIdByEn
      ..clear()
      ..addEntries(<MapEntry<String, String>>[
        for (final String raw in widget.words)
          MapEntry<String, String>(enFromWordId(raw) ?? raw, raw),
      ]);
    if (chosen.length > _maxRounds) {
      chosen.removeRange(_maxRounds, chosen.length);
    }
    _rounds = buildScoutRounds(
      dueWords: chosen,
      optionPool: <SprintWord>[
        for (final VillageLevelWords level in content.levels) ...level.allWords,
      ],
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
      exerciseId: _resolveWordId(round.word.en),
      prompt: round.word.en,
      answer: round.options[index],
      expectedAnswers: <String>[round.options[round.correctIndex]],
      isCorrect: isCorrect,
    );

    _logs.add(RoundLog(
      en: round.word.en,
      ru: round.word.ru,
      wordId: _resolveWordId(round.word.en),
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
        .scoutAnswer(_resolveWordId(round.word.en), correct: isCorrect);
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
      mode: 'error_review',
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
          title: 'Повторение ошибок',
          outcome: SessionOutcome(
            level: 0,
            session: 0,
            isCheck: false,
            score: score,
            previousBest: store.trainingBestFor('error_review', 0),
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
                    ErrorReviewTrainingScreen(
                  world: widget.world,
                  words: widget.words,
                  random: _rnd,
                ),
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
    // Пустой список раундов (слова вне словаря или уже исправлены)
    // проверяется раньше _isFinished: иначе пустой список показал бы
    // индикатор загрузки вместо заглушки.
    if (_rounds == null) {
      // Контент ещё грузится: индикатор без слов.
      return const Scaffold(
        body: Center(child: CircularProgressIndicator()),
      );
    }
    if (_rounds!.isEmpty) {
      final TextTheme textTheme = Theme.of(context).textTheme;
      return Scaffold(
        appBar: AppBar(
          title: const Text('Повторение ошибок'),
          centerTitle: true,
        ),
        body: SafeArea(
          child: Center(
            child: Padding(
              padding: const EdgeInsets.all(24),
              child: Text(
                'Здесь нечего тренировать: слова ошибок уже исправлены '
                'или не входят в словарь Деревни.',
                textAlign: TextAlign.center,
                style: textTheme.bodySmall?.copyWith(color: Colors.white70),
              ),
            ),
          ),
        ),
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
        title: const Text('Повторение ошибок'),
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
                    const Icon(Icons.error_outline,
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
                'Верный ответ снимает слово из списка ошибок',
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
