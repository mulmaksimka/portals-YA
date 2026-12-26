import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/learning/answer_checker.dart';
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
import 'training_widgets.dart';

/// «Вспомни слово» — письменное воспоминание без готового списка
/// ответов (п. 223 ТЗ).
///
/// Экран показывает английское слово и поле ввода: перевод нужно
/// вспомнить и вписать по памяти, без вариантов на выбор. Проверка —
/// точная нормализованная сверка (AnswerChecker), фидбек — как в
/// «Аркадном спринте»: после верного ответа короткая похвала, после
/// неверного — правильный перевод.
class RecallTrainingScreen extends ConsumerStatefulWidget {
  const RecallTrainingScreen({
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
  ConsumerState<RecallTrainingScreen> createState() =>
      _RecallTrainingScreenState();
}

class _RecallTrainingScreenState extends ConsumerState<RecallTrainingScreen> {
  /// В письме вспоминается ровно пять слов уровня (п. 223 ТЗ).
  static const int _roundCount = 5;

  final List<SprintWord> _words = <SprintWord>[];
  final List<RoundLog> _logs = <RoundLog>[];

  int _roundIndex = 0;
  int _correctCount = 0;
  bool _answered = false;

  final TextEditingController _controller = TextEditingController();
  final FocusNode _focus = FocusNode();

  /// Инициализация слов при первом доступном контенте Деревни
  /// (этап 2 A3-07): до загрузки экран показывает индикатор.
  void _initWords(VillageContent content) {
    final VillageLevelWords data = content.levels[widget.level - 1];
    final List<SprintWord> pool = List.of(data.allWords)..shuffle(widget.random);
    _words.addAll(pool.take(_roundCount));
  }

  @override
  void dispose() {
    _controller.dispose();
    _focus.dispose();
    super.dispose();
  }

  bool get _isFinished => _words.isNotEmpty && _roundIndex >= _words.length;

  // ---------- Игровая логика ----------

  void _submit() {
    if (_answered || _isFinished || _words.isEmpty) return;
    final SprintWord word = _words[_roundIndex];
    final String answer = _controller.text.trim();
    // Пустой ввод не считается попыткой: проверке нечего сверять.
    if (answer.isEmpty) return;

    final bool isCorrect = const AnswerChecker(AnswerNormalizer())
        .check(answer: answer, acceptedAnswers: <String>[word.ru])
        .isCorrect;
    ref.recordAttempt(
      exerciseId: word.idFor(widget.level),
      prompt: word.en,
      answer: answer,
      expectedAnswers: <String>[word.ru],
      isCorrect: isCorrect,
    );

    _logs.add(RoundLog(
      en: word.en,
      ru: word.ru,
      wordId: word.idFor(widget.level),
      isNew: false,
      correct: isCorrect,
    ));

    setState(() {
      _answered = true;
    });
    ref.read(soundServiceProvider)
        .play(isCorrect ? SoundEffect.correct : SoundEffect.wrong);
    if (isCorrect) {
      _correctCount += 1;
    }
    ref.read(speechServiceProvider).speak(word.en);
  }

  void _nextRound() {
    if (!_answered) return;
    _controller.clear();
    if (_roundIndex >= _words.length - 1) {
      _finish();
      return;
    }
    setState(() {
      _roundIndex += 1;
      _answered = false;
    });
    _focus.requestFocus();
  }

  Future<void> _finish() async {
    if (_words.isEmpty) return;
    ref.read(soundServiceProvider).play(SoundEffect.win);
    final ProfileStore store = ref.read(profileStoreProvider);
    final int previousBest = store.trainingBestFor('recall', widget.level);
    final int earnedCoins = _correctCount;
    final int earnedXp = _correctCount;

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
      mode: 'recall',
      level: widget.level,
      score: _correctCount,
      earnedCoins: 0,
      earnedXp: 0,
    );

    if (!mounted) return;
    Navigator.of(context).pushReplacement(
      SoftRoute<void>(
        builder: (BuildContext context) => SessionResultScreen(
          world: widget.world,
          title: 'Вспомни слово',
          outcome: SessionOutcome(
            level: widget.level,
            session: 0,
            isCheck: false,
            score: _correctCount,
            previousBest: previousBest,
            correctCount: _correctCount,
            totalCount: _words.length,
            bestCombo: 1,
            coins: earnedCoins,
            xp: earnedXp,
            stars: null,
            rounds: List.of(_logs),
          ),
        ),
      ),
    );
  }

  // ---------- Экран ----------

  @override
  Widget build(BuildContext context) {
    final VillageContent? content =
        ref.watch(villageContentProvider).valueOrNull;
    if (content != null && _words.isEmpty) {
      _initWords(content);
    }
    if (_words.isEmpty) {
      return Scaffold(
        appBar: AppBar(title: const Text('Вспомни слово')),
        body: const Center(child: CircularProgressIndicator()),
      );
    }
    if (_isFinished) {
      return const SizedBox.shrink();
    }
    final SprintWord word = _words[_roundIndex];
    return Scaffold(
      appBar: AppBar(title: const Text('Вспомни слово')),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(24),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                'Слово ${_roundIndex + 1} из ${_words.length}',
                style: Theme.of(context).textTheme.bodyMedium,
              ),
              const SizedBox(height: 24),
              Center(
                child: WordPromptCard(
                  en: word.en,
                  hint: 'Впиши перевод по памяти',
                ),
              ),
              const SizedBox(height: 24),
              TextField(
                controller: _controller,
                focusNode: _focus,
                enabled: !_answered,
                autofocus: true,
                textInputAction: TextInputAction.done,
                onSubmitted: (_) => _submit(),
                decoration: const InputDecoration(
                  labelText: 'Перевод',
                  hintText: 'Впиши перевод',
                ),
              ),
              if (!_answered)
                Padding(
                  padding: const EdgeInsets.only(top: 24),
                  child: ElevatedButton(
                    onPressed: _submit,
                    child: const Text('Ответить'),
                  ),
                )
              else ...[
                Text(
                  _logs.last.correct
                      ? 'Верно!'
                      : 'Правильный ответ: ${word.ru}',
                  textAlign: TextAlign.center,
                  style: Theme.of(context).textTheme.titleMedium?.copyWith(
                        color: _logs.last.correct
                            ? Colors.green
                            : Colors.redAccent,
                        fontWeight: FontWeight.bold,
                      ),
                ),
                Padding(
                  padding: const EdgeInsets.only(top: 24),
                  child: ElevatedButton(
                    onPressed: _nextRound,
                    child: const Text('Дальше'),
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
