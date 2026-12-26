import 'dart:async';
import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/dictionary/dictionary_service.dart';
import '../../../core/game/reward_service.dart';
import '../../../core/game/sprint_session.dart';
import '../../../core/sound/sound_service.dart';
import '../../../core/speech/speech_service.dart';
import '../../../core/storage/profile_store.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/ui/soft_route.dart';
import '../../../data/content/village_content_provider.dart';
import '../../statistics/learning_attempt_history.dart';
import '../world_info.dart';
import 'training_data.dart';
import 'session_outcome.dart';
import 'session_result_screen.dart';

/// «Аркадный спринт» — первая механика игры.
///
/// Слово-карточка летит по экрану справа налево: пока оно в пути,
/// нужно успеть выбрать правильный перевод. Чем быстрее ответ — тем
/// больше бонус. Серия верных ответов включает множитель очков,
/// а верный ответ на редкое слово открывает сундук.
class ArcadeSprintScreen extends ConsumerStatefulWidget {
  const ArcadeSprintScreen({
    super.key,
    required this.world,
    required this.level,
    required this.session,
    required this.isCheck,
  });

  final WorldInfo world;

  /// Номер уровня Деревни: 1..3.
  final int level;

  /// Номер сессии: 1..3. Для чека игнорируется.
  final int session;

  /// True — это финальный чек (мини-босс) уровня.
  final bool isCheck;

  @override
  ConsumerState<ArcadeSprintScreen> createState() =>
      _ArcadeSprintScreenState();
}

/// Один раунд: слово + четыре варианта перевода.
class _Round {
  const _Round({
    required this.word,
    required this.isNew,
    required this.options,
    required this.correctIndex,
  });

  final SprintWord word;
  final bool isNew;
  final List<String> options;
  final int correctIndex;
}

class _ArcadeSprintScreenState extends ConsumerState<ArcadeSprintScreen> {
  static const int _reviewRounds = 3;

  /// Время полёта слова: обычная сессия — 6 с, чек — 5 с.
  static const int _flightMsSession = 6000;
  static const int _flightMsCheck = 5000;

  List<_Round>? _rounds;
  int? _flightMs;

  int _roundIndex = 0;

  /// Вся счётная механика спринта — в чистом классе SprintSession.
  SprintSession? _session;

  bool _answered = false;
  int _chosenIndex = -1;

  /// Доля пройденного времени полёта карточки: 0 — только вылетела,
  /// 1 — почти дошла до края. Обновляется из анимации без setState.
  double _timeFraction = 0.0;

  Timer? _advanceTimer;
  final List<RoundLog> _logs = <RoundLog>[];

  @override
  void initState() {
    super.initState();
    // Диагностика голоса: если чего-то не хватает на телефоне,
    // объясняем это понятно, а не молчим.
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      if (!ref.read(profileStoreProvider).voiceOn) return;
      final String? problem =
          await ref.read(speechServiceProvider).diagnose();
      if (problem == null || !mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(problem)),
      );
    });
  }

  /// Инициализация раундов при первом доступном контенте Деревни.
  /// Этап 2 A3-07: слова приходят из villageContentProvider, а не из
  /// Dart-литералов; до загрузки экран показывает индикатор.
  void _initRounds(VillageContent content) {
    final VillageLevelWords data = content.levels[widget.level - 1];
    if (widget.isCheck) {
      _rounds = <_Round>[
        for (final SprintWord word in data.checkWords)
          _buildRound(word, isNew: false, pool: data.allWords),
      ];
      _flightMs = _flightMsCheck;
    } else {
      final List<SprintWord> newWords = data.sessions[widget.session - 1];

      // Пул повторений: все сессии предыдущих уровней мира
      // и уже пройденные сессии текущего уровня.
      final List<SprintWord> repeatPool = <SprintWord>[];
      for (int l = 1; l < widget.level; l++) {
        for (final List<SprintWord> s in content.levels[l - 1].sessions) {
          repeatPool.addAll(s);
        }
      }
      for (int s = 1; s < widget.session; s++) {
        repeatPool.addAll(data.sessions[s - 1]);
      }

      final Random rnd = Random();
      final List<SprintWord> repeats;
      if (repeatPool.length < _reviewRounds) {
        // Повторов пока нет — закрепляем новые слова.
        repeats = newWords;
      } else {
        repeats = List.of(repeatPool)..shuffle(rnd);
      }

      final List<SprintWord> roundWords = <SprintWord>[
        ...newWords,
        for (int i = 0; i < _reviewRounds; i++) repeats[i % repeats.length],
      ];

      _rounds = <_Round>[
        for (int i = 0; i < roundWords.length; i++)
          _buildRound(
            roundWords[i],
            isNew: i < newWords.length,
            pool: data.allWords,
          ),
      ];
      _flightMs = _flightMsSession;
    }

    _session =
        SprintSession(totalRounds: _rounds!.length, isCheck: widget.isCheck);
  }

  _Round _buildRound(
    SprintWord word, {
    required bool isNew,
    required List<SprintWord> pool,
  }) {
    final Random rnd = Random();
    final List<String> options = <String>[word.ru];
    while (options.length < 4) {
      final SprintWord other = pool[rnd.nextInt(pool.length)];
      if (!options.contains(other.ru)) {
        options.add(other.ru);
      }
    }
    options.shuffle(rnd);
    return _Round(
      word: word,
      isNew: isNew,
      options: options,
      correctIndex: options.indexOf(word.ru),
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

    final _Round round = _rounds![_roundIndex];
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

    if (isCorrect) {
      // Бонус за скорость: чем раньше ответ, тем он больше (до 10 очков).
      _session!.answer(correct: true, timeFraction: _timeFraction);
      _logs.add(RoundLog(
        en: round.word.en,
        ru: round.word.ru,
        wordId: round.word.idFor(widget.level),
        isNew: round.isNew,
        correct: true,
      ));
      setState(() {
        _answered = true;
        _chosenIndex = index;
      });

      // Голос: слово звучит при верном и неверном ответе — так
      // запоминается произношение.
      ref.read(speechServiceProvider).speak(round.word.en);

      if (round.word.rare &&
          !_session!.legendaryFound.contains(round.word.en)) {
        ref.read(soundServiceProvider).play(SoundEffect.chest);
        _openChest(round.word);
      } else {
        ref.read(soundServiceProvider).play(SoundEffect.correct);
        _scheduleAdvance();
      }
    } else {
      _session!.answer(correct: false);
      _logs.add(RoundLog(
        en: round.word.en,
        ru: round.word.ru,
        wordId: round.word.idFor(widget.level),
        isNew: round.isNew,
        correct: false,
      ));
      setState(() {
        _answered = true;
        _chosenIndex = index;
      });
      ref.read(soundServiceProvider).play(SoundEffect.wrong);
      ref.read(speechServiceProvider).speak(round.word.en);
      _scheduleAdvance(correct: false);
    }
  }

  void _onTimeUp() {
    if (_answered || _isFinished) return;
    final _Round round = _rounds![_roundIndex];

    _session!.answer(correct: false);
    _logs.add(RoundLog(
      en: round.word.en,
      ru: round.word.ru,
      wordId: round.word.idFor(widget.level),
      isNew: round.isNew,
      correct: false,
    ));
    setState(() {
      _answered = true;
      _chosenIndex = -1;
    });
    ref.read(soundServiceProvider).play(SoundEffect.wrong);
    ref.read(speechServiceProvider).speak(round.word.en);
    _scheduleAdvance(correct: false);
  }

  void _openChest(SprintWord word) {
    _advanceTimer?.cancel();
    setState(() {
      _session!.openChest(word.en);
    });

    showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (BuildContext dialogContext) {
        return AlertDialog(
          backgroundColor: AppTheme.surface,
          title: const Row(
            children: [
              Icon(Icons.inventory_2, color: AppTheme.portalTeal),
              SizedBox(width: 10),
              Text('Сундук открыт!'),
            ],
          ),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text('+50 монет'),
              const SizedBox(height: 8),
              Text(
                'Легендарное слово: ${word.en} — ${word.ru}',
                style: const TextStyle(
                  color: AppTheme.portalTeal,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(dialogContext).pop(),
              child: const Text('Отлично!'),
            ),
          ],
        );
      },
    ).then((_) {
      if (!mounted) return;
      _scheduleAdvance();
    });
  }

  /// Пауза перед следующим раундом: после верного ответа — 1100 мс,
  /// после ошибки (и timeUp) — вдвое дольше, чтобы игрок успел
  /// прочитать транскрипцию и правильный перевод (этап 4: обратная
  /// связь после ошибки).
  void _scheduleAdvance({bool correct = true}) {
    _advanceTimer?.cancel();
    _advanceTimer = Timer(Duration(milliseconds: correct ? 1100 : 2200), () {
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
    ref.read(soundServiceProvider).play(SoundEffect.win);
    final ProfileStore store = ref.read(profileStoreProvider);
    final int sessionKey = widget.isCheck ? 4 : widget.session;
    final int previousBest = store.bestScoreFor(widget.level, sessionKey);

    final int earnedCoins = _session!.earnedCoins;
    final int earnedXp = _session!.earnedXp;
    final int? stars = _session!.stars;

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

    await store.saveLevelResult(
      level: widget.level,
      session: sessionKey,
      score: _session!.score,
      earnedCoins: 0,
      earnedXp: 0,
      isCheck: widget.isCheck,
      stars: stars ?? 0,
      legendaryWord:
          _session!.legendaryFound.isEmpty
              ? null
              : _session!.legendaryFound.first,
    );

    if (!mounted) return;
    Navigator.of(context).pushReplacement(
      SoftRoute<void>(
        builder: (BuildContext context) => SessionResultScreen(
          world: widget.world,
          outcome: SessionOutcome(
            level: widget.level,
            session: sessionKey,
            isCheck: widget.isCheck,
            score: _session!.score,
            previousBest: previousBest,
            correctCount: _session!.correctCount,
            totalCount: _rounds!.length,
            bestCombo: _session!.bestCombo,
            coins: earnedCoins,
            xp: earnedXp,
            stars: stars,
            rounds: List.of(_logs),
          ),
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
        appBar:
            AppBar(title: const Text('Аркадный спринт'), centerTitle: true),
        body: const Center(child: CircularProgressIndicator()),
      );
    }
    if (_isFinished) {
      return const Scaffold(
        body: Center(child: CircularProgressIndicator()),
      );
    }

    final _Round round = _rounds![_roundIndex];
    final TextTheme textTheme = Theme.of(context).textTheme;

    return Scaffold(
      appBar: AppBar(
        title: Text(
          widget.isCheck ? 'Финальный чек' : 'Аркадный спринт',
          style: textTheme.titleMedium,
        ),
        centerTitle: true,
        actions: [
          const _VoiceToggle(),
          Padding(
            padding: const EdgeInsets.only(right: 16),
            child: Center(
              child: Text(
                'Раунд ${_roundIndex + 1} из ${_rounds!.length}',
                style: textTheme.bodySmall,
              ),
            ),
          ),
        ],
      ),
      body: SafeArea(
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
              child: Row(
                children: [
                  const Icon(
                    Icons.monetization_on,
                    color: Colors.amberAccent,
                    size: 20,
                  ),
                  const SizedBox(width: 6),
                  Text(
                    '${_session!.score}',
                    style: textTheme.titleLarge
                        ?.copyWith(fontWeight: FontWeight.bold),
                  ),
                  const Spacer(),
                  if (_session!.multiplier > 1)
                    Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 10, vertical: 4),
                      decoration: BoxDecoration(
                        color: AppTheme.portalPurple.withValues(alpha: 0.3),
                        borderRadius: BorderRadius.circular(999),
                      ),
                      child: Text(
                        'Серия ×${_session!.multiplier}',
                        style: textTheme.labelMedium
                            ?.copyWith(color: AppTheme.portalTeal),
                      ),
                    ),
                ],
              ),
            ),
            Expanded(
              child: Center(
                child: !_answered
                    ? TweenAnimationBuilder<double>(
                        key: ValueKey<int>(_roundIndex),
                        tween: Tween<double>(begin: 1, end: -1),
                        duration: Duration(milliseconds: _flightMs!),
                        curve: Curves.linear,
                        onEnd: _onTimeUp,
                        builder: (BuildContext context, double value, _) {
                          // Обновляем прогресс без setState: анимация
                          // сама перерисовывает только этот фрагмент.
                          _timeFraction = (1 - value) / 2;
                          return Align(
                            alignment: Alignment(value, 0),
                            child: _WordCard(word: round.word),
                          );
                        },
                      )
                    : _WordCard(
                        word: round.word,
                        answeredCorrectly: isTrainingChoiceCorrect(
                          options: round.options,
                          correctIndex: round.correctIndex,
                          selectedIndex: _chosenIndex,
                        ),
                      ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 4, 16, 16),
              child: GridView.count(
                crossAxisCount: 2,
                shrinkWrap: true,
                physics: const NeverScrollableScrollPhysics(),
                mainAxisSpacing: 10,
                crossAxisSpacing: 10,
                childAspectRatio: 3.2,
                children: [
                  for (int i = 0; i < round.options.length; i++)
                    _AnswerChip(
                      label: round.options[i],
                      state: !_answered
                          ? _ChipState.idle
                          : (i == round.correctIndex
                              ? _ChipState.correct
                              : (i == _chosenIndex
                                  ? _ChipState.wrong
                                  : _ChipState.faded)),
                      onTap: () => _onSelect(i),
                    ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

enum _ChipState { idle, correct, wrong, faded }

/// Карточка слова в спринте.
class _WordCard extends ConsumerWidget {
  const _WordCard({required this.word, this.answeredCorrectly});

  final SprintWord word;

  /// null — карточка ещё летит; иначе показываем итог раунда.
  final bool? answeredCorrectly;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final Color glowColor;
    if (answeredCorrectly == null) {
      glowColor = AppTheme.portalPurple;
    } else if (answeredCorrectly == true) {
      glowColor = Colors.greenAccent;
    } else {
      glowColor = Colors.redAccent;
    }

    return Container(
      width: 280,
      padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 28),
      decoration: BoxDecoration(
        color: AppTheme.surface,
        borderRadius: BorderRadius.circular(24),
        border: Border.all(color: glowColor, width: 2),
        boxShadow: [
          BoxShadow(
            color: glowColor.withValues(alpha: 0.35),
            blurRadius: 24,
          ),
        ],
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (word.rare)
            const Padding(
              padding: EdgeInsets.only(bottom: 6),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(Icons.auto_awesome,
                      color: Colors.amberAccent, size: 18),
                  SizedBox(width: 6),
                  Text('Редкое слово!'),
                ],
              ),
            ),
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                word.en,
                style: Theme.of(context).textTheme.headlineMedium?.copyWith(
                      fontWeight: FontWeight.bold,
                      letterSpacing: 1,
                    ),
              ),
              _SpeakButton(
                key: const ValueKey<String>('speakWord'),
                text: word.en,
              ),
            ],
          ),
          const SizedBox(height: 4),
          Text(
            answeredCorrectly == null
                ? 'Успей выбрать перевод!'
                : (answeredCorrectly == false
                    ? 'Правильный ответ: ${word.ru}'
                    : ''),
            style: Theme.of(context).textTheme.bodySmall?.copyWith(
                  color: answeredCorrectly == false
                      ? Colors.redAccent
                      : Colors.white70,
                ),
          ),
          // Транскрипция из словаря — появляется после ответа, когда
          // карточка на паузе и её можно спокойно прочитать.
          if (answeredCorrectly != null) _PhoneticLine(en: word.en),
        ],
      ),
    );
  }
}

/// Строка с транскрипцией (IPA) из Free Dictionary API.
class _PhoneticLine extends ConsumerWidget {
  const _PhoneticLine({required this.en});

  final String en;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return FutureBuilder<DictionaryEntry?>(
      future: ref.watch(dictionaryServiceProvider).lookup(en),
      builder: (
        BuildContext context,
        AsyncSnapshot<DictionaryEntry?> snapshot,
      ) {
        final String? phonetic = snapshot.data?.phonetic;
        return SizedBox(
          height: 20,
          child: Align(
            alignment: Alignment.center,
            child: Text(
              phonetic ?? '',
              style: const TextStyle(fontSize: 14, color: Colors.white70),
            ),
          ),
        );
      },
    );
  }
}

class _AnswerChip extends StatelessWidget {
  const _AnswerChip({
    required this.label,
    required this.state,
    required this.onTap,
  });

  final String label;
  final _ChipState state;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final Color fill;
    final Color border;
    final Color textColor;

    switch (state) {
      case _ChipState.idle:
        fill = AppTheme.surface;
        border = AppTheme.portalPurple.withValues(alpha: 0.6);
        textColor = Colors.white;
        break;
      case _ChipState.correct:
        fill = Colors.green.withValues(alpha: 0.35);
        border = Colors.greenAccent;
        textColor = Colors.white;
        break;
      case _ChipState.wrong:
        fill = Colors.red.withValues(alpha: 0.35);
        border = Colors.redAccent;
        textColor = Colors.white;
        break;
      case _ChipState.faded:
        fill = AppTheme.surface.withValues(alpha: 0.4);
        border = Colors.white24;
        textColor = Colors.white54;
        break;
    }

    return AnimatedContainer(
      duration: const Duration(milliseconds: 250),
      decoration: BoxDecoration(
        color: fill,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: border, width: 2),
      ),
      child: InkWell(
        onTap: state == _ChipState.idle ? onTap : null,
        borderRadius: BorderRadius.circular(14),
        child: Center(
          child: Text(
            label,
            style: TextStyle(fontWeight: FontWeight.w600, color: textColor),
          ),
        ),
      ),
    );
  }
}

/// Кнопка прослушивания слова: сначала живое аудио из словаря,
/// если его нет — системный TTS.
class _SpeakButton extends ConsumerWidget {
  const _SpeakButton({required this.text, super.key});

  final String text;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return IconButton(
      icon: const Icon(Icons.record_voice_over,
          size: 22, color: AppTheme.portalTeal),
      tooltip: 'Послушать слово',
      onPressed: () async {
        final bool played = await ref
            .read(dictionaryServiceProvider)
            .playPronunciation(text);
        if (!played) {
          await ref
              .read(speechServiceProvider)
              .speak(text, respectVoiceSetting: false);
        }
      },
    );
  }
}

/// Отдельный тумблер озвучки слов в упражнениях.
class _VoiceToggle extends ConsumerStatefulWidget {
  const _VoiceToggle();

  @override
  ConsumerState<_VoiceToggle> createState() => _VoiceToggleState();
}

class _VoiceToggleState extends ConsumerState<_VoiceToggle> {
  late bool _on;

  @override
  void initState() {
    super.initState();
    _on = ref.read(profileStoreProvider).voiceOn;
  }

  Future<void> _toggle() async {
    final bool newValue = !_on;
    setState(() => _on = newValue);
    await ref.read(profileStoreProvider).setVoiceOn(newValue);
    if (newValue) {
      final String? problem =
          await ref.read(speechServiceProvider).diagnose();
      if (problem != null && mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(problem)),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return IconButton(
      key: const ValueKey<String>('voiceToggle'),
      icon: Icon(_on ? Icons.record_voice_over : Icons.volume_off),
      tooltip: _on ? 'Выключить озвучку' : 'Включить озвучку',
      onPressed: _toggle,
    );
  }
}
