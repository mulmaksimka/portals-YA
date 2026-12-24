import 'dart:async';
import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/sound/sound_service.dart';
import '../../../core/speech/speech_service.dart';
import '../../../core/storage/profile_store.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/ui/soft_route.dart';
import '../../../data/loot_items.dart';
import '../world_info.dart';
import 'session_outcome.dart';
import 'session_result_screen.dart';
import 'training_data.dart';
import 'training_widgets.dart';

/// «Рейд за лутом» — спуск в пещеру за сокровищами.
///
/// Восемь комнат, в каждой — сундук. Верный перевод открывает сундук:
/// выпадает предмет (обычный, редкий или легендарный). Ошибка или
/// незнание — гаснет факел. Три факела — и рейд прерван, но всё,
/// что уже успел собрать, остаётся в сумке.
class RaidScreen extends ConsumerStatefulWidget {
  const RaidScreen({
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
  ConsumerState<RaidScreen> createState() => _RaidScreenState();
}

class _RaidScreenState extends ConsumerState<RaidScreen> {
  static const int _totalRooms = 8;
  static const int _maxTorches = 3;

  late final Random _rnd;
  late final List<TrainingRound> _rounds;

  int _roomIndex = 0;
  int _chests = 0;
  int _torches = _maxTorches;
  int _earnedCoins = 0;
  int _earnedXp = 0;

  /// Предметы, которые попали в сумку (без повторов).
  final List<LootItem> _loot = <LootItem>[];

  /// Предмет текущей комнаты (после открытия сундука).
  LootItem? _revealed;
  bool _duplicate = false;
  bool _wrong = false;
  bool _out = false;
  bool _answered = false;
  int _chosenIndex = -1;

  final List<RoundLog> _logs = <RoundLog>[];
  Timer? _advanceTimer;

  @override
  void initState() {
    super.initState();
    _rnd = widget.random ?? Random();
    _rounds = buildTrainingRounds(
      level: widget.level,
      count: _totalRooms,
      optionCount: 4,
      random: _rnd,
    );
  }

  @override
  void dispose() {
    _advanceTimer?.cancel();
    super.dispose();
  }

  bool get _isFinished => _roomIndex >= _rounds.length;

  // ---------- Игровая логика ----------

  Future<void> _onSelect(int index) async {
    if (_answered || _isFinished) return;
    final TrainingRound round = _rounds[_roomIndex];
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
      _chests += 1;
      _earnedCoins += 15;
      _earnedXp += 10;
      final LootItem item = rollLoot(_rnd);
      final bool added =
          await ref.read(profileStoreProvider).addLootItem(item.id);
      _duplicate = !added;
      if (added) {
        _loot.add(item);
      } else {
        // Повторный предмет обмениваем на монеты.
        _earnedCoins += 20;
      }
      _revealed = item;
      ref.read(soundServiceProvider).play(SoundEffect.chest);
    } else {
      _wrong = true;
      _torches -= 1;
      if (_torches <= 0) {
        _out = true;
      }
      ref.read(soundServiceProvider).play(SoundEffect.wrong);
    }
    ref.read(speechServiceProvider).speak(round.word.en);
    if (!mounted) return;
    setState(() {});
    _scheduleAdvance();
  }

  void _scheduleAdvance() {
    _advanceTimer?.cancel();
    _advanceTimer = Timer(const Duration(milliseconds: 1500), () {
      if (!mounted) return;
      setState(() {
        _roomIndex += 1;
        _answered = false;
        _chosenIndex = -1;
        _revealed = null;
        _duplicate = false;
        _wrong = false;
      });
      if (_out || _isFinished) {
        _finish();
      }
    });
  }

  Future<void> _finish() async {
    ref.read(soundServiceProvider).play(SoundEffect.win);
    final ProfileStore store = ref.read(profileStoreProvider);
    final bool allPassed = _chests == _totalRooms;
    if (allPassed) {
      // Бонус за полный спуск: все восемь сундуков.
      _earnedCoins += 50;
      _earnedXp += 20;
    }
    final int score = _chests * 100;
    final int previousBest = store.trainingBestFor('raid', widget.level);

    await store.saveTrainingResult(
      mode: 'raid',
      level: widget.level,
      score: score,
      earnedCoins: _earnedCoins,
      earnedXp: _earnedXp,
    );

    if (!mounted) return;
    Navigator.of(context).pushReplacement(
      SoftRoute<void>(
        builder: (BuildContext context) => SessionResultScreen(
          world: widget.world,
          title: 'Рейд за лутом',
          lootItems: [
            for (final LootItem item in _loot)
              '${item.name} · ${lootRarityLabel(item.rarity)}',
          ],
          outcome: SessionOutcome(
            level: widget.level,
            session: 0,
            isCheck: false,
            score: score,
            previousBest: previousBest,
            correctCount: _chests,
            totalCount: _logs.length,
            bestCombo: 0,
            coins: _earnedCoins,
            xp: _earnedXp,
            stars: null,
            rounds: List.of(_logs),
          ),
          onRetry: () {
            Navigator.of(context).pushReplacement(
              SoftRoute<void>(
                builder: (BuildContext context) => RaidScreen(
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
    if (_isFinished) {
      return const Scaffold(
        body: Center(child: CircularProgressIndicator()),
      );
    }

    final TrainingRound round = _rounds[_roomIndex];
    final TextTheme textTheme = Theme.of(context).textTheme;

    return Scaffold(
      appBar: AppBar(
        title: const Text('Рейд за лутом'),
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
                    const Icon(Icons.inventory_2,
                        color: Colors.amberAccent, size: 20),
                    const SizedBox(width: 6),
                    Text(
                      '$_chests',
                      style: textTheme.titleLarge
                          ?.copyWith(fontWeight: FontWeight.bold),
                    ),
                    const SizedBox(width: 8),
                    Text('Комната ${_roomIndex + 1} из $_totalRooms',
                        style: textTheme.bodySmall
                            ?.copyWith(color: Colors.white70)),
                    const Spacer(),
                    for (int i = 0; i < _maxTorches; i++)
                      Icon(
                        i < _torches
                            ? Icons.local_fire_department
                            : Icons.local_fire_department_outlined,
                        color:
                            _torches <= 1 ? Colors.redAccent : Colors.orange,
                        size: 22,
                      ),
                  ],
                ),
              ),
              // Сундук: закрытый до ответа, раскрытый после верного.
              AnimatedScale(
                scale: _revealed != null ? 1.15 : 1.0,
                duration: const Duration(milliseconds: 400),
                curve: Curves.easeOutBack,
                child: Container(
                  margin: const EdgeInsets.symmetric(vertical: 10),
                  width: 72,
                  height: 72,
                  decoration: BoxDecoration(
                    color: _revealed != null
                        ? AppTheme.portalTeal.withValues(alpha: 0.35)
                        : Colors.white12,
                    shape: BoxShape.circle,
                    border: Border.all(color: Colors.white54, width: 2),
                  ),
                  child: Icon(
                    Icons.inventory_2,
                    color: _revealed != null
                        ? Colors.amberAccent
                        : Colors.white70,
                    size: 34,
                  ),
                ),
              ),
              Text(
                _out
                    ? 'Факелы погасли — рейд прерван…'
                    : _wrong
                        ? 'Ловушка! -1 факел'
                        : _revealed != null
                            ? '${_revealed!.name} · ${lootRarityLabel(_revealed!.rarity)}'
                                '${_duplicate ? ' (повтор: +20 монет)' : ''}'
                            : 'Выбери верный перевод и открой сундук',
                style: textTheme.bodySmall?.copyWith(
                  color: _out
                      ? Colors.redAccent
                      : (_revealed != null ? Colors.amberAccent : Colors.white70),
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
