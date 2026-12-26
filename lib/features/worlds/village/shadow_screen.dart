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

/// «Тень страха» — хоррор-тренировка.
///
/// Тень преследует: верные ответы отгоняют её, ошибки приближают.
/// Если тень догоняет (расстояние доходит до нуля) — сессия обрывается,
/// и награда уходит в темноту. По ТЗ механику можно отключить — кнопка
/// в шапке выключает её, карточка на карте уровня при этом запирается.
class ShadowScreen extends ConsumerStatefulWidget {
  const ShadowScreen({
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
  ConsumerState<ShadowScreen> createState() => _ShadowScreenState();
}

class _ShadowScreenState extends ConsumerState<ShadowScreen>
    with SingleTickerProviderStateMixin {
  static const int _totalQuestions = 12;
  static const int _maxDistance = 10;

  List<TrainingRound>? _rounds;

  /// «Дыхание» тени: медленное повторяющееся покачивание.
  late final AnimationController _breathe;

  int _roundIndex = 0;
  int _score = 0;
  int _correctCount = 0;
  int _combo = 0;
  int _bestCombo = 0;
  int _distance = 4;
  bool _caught = false;
  bool _answered = false;
  int _chosenIndex = -1;

  final List<RoundLog> _logs = <RoundLog>[];
  Timer? _advanceTimer;

  @override
  void initState() {
    super.initState();
    _breathe = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1800),
    )..repeat(reverse: true);
  }

  @override
  void dispose() {
    _advanceTimer?.cancel();
    _breathe.dispose();
    super.dispose();
  }

  /// Инициализация раундов при первом доступном контенте Деревни.
  /// Этап 2 A3-07: слова приходят из villageContentProvider, а не из
  /// Dart-литералов; до загрузки экран показывает индикатор.
  void _initRounds(VillageContent content) {
    _rounds = buildTrainingRounds(
      pool: content.levels[widget.level - 1].allWords,
      count: _totalQuestions,
      optionCount: 4,
      random: widget.random,
    );
  }

  bool get _isFinished => _roundIndex >= _rounds!.length;

  /// Выключает хоррор-механику: настройка сохраняется и мы возвращаемся
  /// на карту уровня — там карточка станет запертой.
  Future<void> _disableShadow() async {
    await ref.read(profileStoreProvider).setShadowOn(false);
    if (!mounted) return;
    Navigator.of(context).pop();
  }

  String get _status {
    if (_caught) return 'Тень догнала…';
    if (_distance >= 8) return 'Тень отступила в туман…';
    if (_distance >= 5) return 'Тень дышит за спиной';
    if (_distance >= 3) return 'Шаги всё ближе…';
    return 'Тень совсем рядом!';
  }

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

    setState(() {
      _answered = true;
      _chosenIndex = index;
    });

    if (isCorrect) {
      _score += 100;
      _correctCount += 1;
      _combo += 1;
      _bestCombo = max(_bestCombo, _combo);
      // Каждый верный ответ отгоняет тень на шаг; каждые три подряд —
      // на ещё один шаг: серия действительно важна.
      final int extra = _combo % 3 == 0 ? 1 : 0;
      _distance = min(_maxDistance, _distance + 1 + extra);
      ref.read(soundServiceProvider).play(SoundEffect.correct);
    } else {
      _combo = 0;
      _distance = max(0, _distance - 1);
      if (_distance == 0) {
        _caught = true;
      }
      ref.read(soundServiceProvider).play(SoundEffect.wrong);
    }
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
      if (_caught || _isFinished) {
        _finish();
      }
    });
  }

  Future<void> _finish() async {
    ref.read(soundServiceProvider).play(SoundEffect.win);
    final ProfileStore store = ref.read(profileStoreProvider);
    final int previousBest = store.trainingBestFor('shadow', widget.level);

    // Если тень догнала — награда уходит в темноту.
    final int earnedCoins = _caught ? 0 : _score ~/ 2;
    final int earnedXp = _caught ? 0 : _score ~/ 3;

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
      mode: 'shadow',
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
          title: 'Тень страха',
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
                builder: (BuildContext context) => ShadowScreen(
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

    return Scaffold(
      appBar: AppBar(
        title: const Text('Тень страха'),
        centerTitle: true,
        actions: [
          IconButton(
            icon: const Icon(Icons.visibility_off),
            tooltip: 'Выключить Тень страха',
            onPressed: _disableShadow,
          ),
        ],
      ),
      body: Stack(
        children: [
          SafeArea(
            child: Column(
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
                  child: Column(
                    children: [
                      Row(
                        children: [
                          const Icon(Icons.shield,
                              color: AppTheme.portalTeal, size: 20),
                          const SizedBox(width: 6),
                          Text(
                            '$_score',
                            style: textTheme.titleLarge
                                ?.copyWith(fontWeight: FontWeight.bold),
                          ),
                          const Spacer(),
                          Text(
                            '$_distance/$_maxDistance',
                            style: textTheme.titleMedium,
                          ),
                        ],
                      ),
                      const SizedBox(height: 6),
                      LinearProgressIndicator(
                        value: _distance / _maxDistance,
                        minHeight: 6,
                        borderRadius: BorderRadius.circular(3),
                      ),
                      const SizedBox(height: 6),
                      Text(
                        _status,
                        style: textTheme.bodySmall
                            ?.copyWith(color: Colors.white70),
                      ),
                      Text(
                        'Вопрос ${_roundIndex + 1} из ${_rounds!.length}',
                        style: textTheme.bodySmall,
                      ),
                    ],
                  ),
                ),
                AnimatedBuilder(
                  animation: _breathe,
                  builder: (BuildContext context, Widget? child) {
                    // Чем ближе тень — тем сильнее она «дышит».
                    final double intensity = 1 - _distance / _maxDistance;
                    return Transform.scale(
                      scale: 1 + 0.12 * intensity * _breathe.value,
                      child: child,
                    );
                  },
                  child: const Icon(
                    Icons.dark_mode,
                    size: 72,
                    color: Colors.white24,
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 8),
                  child: WordPromptCard(en: round.word.en),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
                  child: GridView.count(
                    crossAxisCount: 2,
                    shrinkWrap: true,
                    physics: const NeverScrollableScrollPhysics(),
                    mainAxisSpacing: 10,
                    crossAxisSpacing: 10,
                    childAspectRatio: 3.2,
                    children: [
                      for (int i = 0; i < round.options.length; i++)
                        AnswerChip(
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
                    ],
                  ),
                ),
              ],
            ),
          ),
          // Сгущающаяся темнота: чем ближе тень, тем темнее экран.
          IgnorePointer(
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 400),
              color: Colors.black
                  .withValues(alpha: (1 - _distance / _maxDistance) * 0.55),
            ),
          ),
        ],
      ),
    );
  }
}
