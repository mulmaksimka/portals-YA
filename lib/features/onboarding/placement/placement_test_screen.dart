import 'dart:async';
import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/storage/profile_store.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/ui/soft_route.dart';
import '../../worlds/world_map_screen.dart';
import 'placement_questions.dart';
import 'placement_result_screen.dart';

/// Портал-квест: входной тест уровня в игровой форме.
///
/// Алгоритм адаптивный: два верных ответа подряд поднимают сложность,
/// ошибка опускает на уровень ниже (но не ниже A1). Всего 12 вопросов.
class PlacementTestScreen extends ConsumerStatefulWidget {
  const PlacementTestScreen({super.key});

  @override
  ConsumerState<PlacementTestScreen> createState() =>
      _PlacementTestScreenState();
}

class _PlacementTestScreenState extends ConsumerState<PlacementTestScreen> {
  static const int totalQuestions = 12;

  final Random _random = Random();

  int _band = 0;
  int _streak = 0;
  int _asked = 0;

  /// Курсор вопросов внутри каждого уровня.
  final List<int> _cursors = [0, 0, 0, 0, 0];

  /// Перемешанный порядок вопросов внутри каждого уровня.
  late final List<List<int>> _order;

  late PlacementQuestion _currentQuestion;

  int? _chosen;
  bool _revealed = false;
  Timer? _nextTimer;

  @override
  void initState() {
    super.initState();
    _order = [
      for (final List<PlacementQuestion> band in questionsByBand)
        [for (int i = 0; i < band.length; i++) i]..shuffle(_random),
    ];
    _pickNextQuestion();
  }

  @override
  void dispose() {
    _nextTimer?.cancel();
    super.dispose();
  }

  /// Пропуск теста: сохраняем стартовый уровень A1 и открываем карту.
  ///
  /// Так тест не появляется заново при каждом запуске, а перепройти
  /// его можно в любой момент кнопкой на карте миров.
  void _skipTest() {
    unawaited(
      ref.read(profileStoreProvider).savePlacement(cefrLevels.first),
    );
    Navigator.of(context).pushReplacement(
      SoftRoute<void>(
        builder: (BuildContext context) => const WorldMapScreen(),
      ),
    );
  }

  void _pickNextQuestion() {
    final int length = questionsByBand[_band].length;
    final int cursor = _cursors[_band] % length;
    _currentQuestion = questionsByBand[_band][_order[_band][cursor]];
  }

  void _handleAnswer(int optionIndex) {
    if (_revealed) return;

    final PlacementQuestion question = _currentQuestion;
    final bool correct = optionIndex == question.correctIndex;

    if (correct) {
      _streak++;
      if (_streak >= 2 && _band < cefrLevels.length - 1) {
        _band++;
        _streak = 0;
      }
    } else {
      _streak = 0;
      if (_band > 0) {
        _band--;
      }
    }

    setState(() {
      _revealed = true;
      _chosen = optionIndex;
      _asked++;
    });

    _nextTimer = Timer(const Duration(milliseconds: 1500), _advance);
  }

  void _advance() {
    if (!mounted) return;

    if (_asked >= totalQuestions) {
      Navigator.of(context).pushReplacement(
        SoftRoute<void>(
          builder: (BuildContext context) =>
              PlacementResultScreen(level: cefrLevels[_band]),
        ),
      );
      return;
    }

    setState(() {
      _revealed = false;
      _chosen = null;
      _cursors[_band]++;
      _pickNextQuestion();
    });
  }

  @override
  Widget build(BuildContext context) {
    final TextTheme textTheme = Theme.of(context).textTheme;

    return Scaffold(
      appBar: AppBar(
        title: const Text('Портал-квест'),
        actions: <Widget>[
          TextButton(
            onPressed: _skipTest,
            child: const Text('Пропустить'),
          ),
        ],
      ),
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(20),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Text(
                    'Вопрос ${_asked + 1} из $totalQuestions',
                    style: textTheme.titleMedium?.copyWith(color: Colors.white70),
                  ),
                  const Spacer(),
                  Text(
                    cefrLevels[_band],
                    style: textTheme.titleMedium?.copyWith(
                      color: AppTheme.portalTeal,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              ClipRRect(
                borderRadius: BorderRadius.circular(999),
                child: LinearProgressIndicator(
                  value: _asked / totalQuestions,
                  minHeight: 6,
                  color: AppTheme.portalTeal,
                  backgroundColor: Colors.white12,
                ),
              ),
              const SizedBox(height: 24),
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const _GuardianAvatar(),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Container(
                      padding: const EdgeInsets.all(14),
                      decoration: BoxDecoration(
                        color: Colors.white.withValues(alpha: 0.06),
                        borderRadius: const BorderRadius.only(
                          topRight: Radius.circular(18),
                          bottomLeft: Radius.circular(18),
                          bottomRight: Radius.circular(18),
                        ),
                      ),
                      child: Text(
                        _currentQuestion.prompt,
                        style: textTheme.bodyLarge?.copyWith(color: Colors.white70),
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 20),
              Text(
                _currentQuestion.question,
                textAlign: TextAlign.center,
                style: textTheme.headlineSmall?.copyWith(
                  color: Colors.white,
                  fontWeight: FontWeight.bold,
                ),
              ),
              const SizedBox(height: 24),
              Expanded(
                child: ListView.separated(
                  itemCount: _currentQuestion.options.length,
                  separatorBuilder: (BuildContext context, int index) =>
                      const SizedBox(height: 10),
                  itemBuilder: (BuildContext context, int index) {
                    return _OptionButton(
                      label: _currentQuestion.options[index],
                      state: _optionState(index),
                      onTap: () => _handleAnswer(index),
                    );
                  },
                ),
              ),
              AnimatedSize(
                duration: const Duration(milliseconds: 200),
                child: _revealed ? _buildFeedback() : const SizedBox.shrink(),
              ),
            ],
          ),
        ),
      ),
    );
  }

  _OptionState _optionState(int index) {
    if (!_revealed) return _OptionState.idle;
    if (index == _currentQuestion.correctIndex) return _OptionState.correct;
    if (index == _chosen) return _OptionState.wrong;
    return _OptionState.faded;
  }

  Widget _buildFeedback() {
    final bool correct = _chosen == _currentQuestion.correctIndex;
    final String text = correct
        ? 'Верно! Портал вспыхивает ярче.'
        : 'Не совсем. Верный ответ: ${_currentQuestion.options[_currentQuestion.correctIndex]}.';
    final String? note = _currentQuestion.note;

    return Container(
      margin: const EdgeInsets.only(top: 12),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: correct
            ? AppTheme.portalTeal.withValues(alpha: 0.15)
            : Colors.redAccent.withValues(alpha: 0.15),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            text,
            style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                  color: correct ? AppTheme.portalTeal : Colors.redAccent,
                ),
          ),
          if (note != null)
            Padding(
              padding: const EdgeInsets.only(top: 4),
              child: Text(
                note,
                style: Theme.of(context)
                    .textTheme
                    .bodySmall
                    ?.copyWith(color: Colors.white54),
              ),
            ),
        ],
      ),
    );
  }
}

enum _OptionState { idle, correct, wrong, faded }

class _GuardianAvatar extends StatelessWidget {
  const _GuardianAvatar();

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 52,
      height: 52,
      decoration: const BoxDecoration(
        gradient: LinearGradient(
          colors: [AppTheme.portalPurple, AppTheme.portalTeal],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        shape: BoxShape.circle,
      ),
      child: const Icon(Icons.auto_awesome, color: Colors.white, size: 26),
    );
  }
}

class _OptionButton extends StatelessWidget {
  const _OptionButton({
    required this.label,
    required this.state,
    required this.onTap,
  });

  final String label;
  final _OptionState state;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    Color background = Colors.white.withValues(alpha: 0.06);
    Color border = Colors.white24;
    Color textColor = Colors.white;
    IconData? icon;

    switch (state) {
      case _OptionState.idle:
        break;
      case _OptionState.correct:
        background = AppTheme.portalTeal.withValues(alpha: 0.18);
        border = AppTheme.portalTeal;
        icon = Icons.check_circle_outline;
      case _OptionState.wrong:
        background = Colors.redAccent.withValues(alpha: 0.18);
        border = Colors.redAccent;
        icon = Icons.cancel_outlined;
      case _OptionState.faded:
        textColor = Colors.white38;
        border = Colors.white12;
    }

    return AnimatedContainer(
      duration: const Duration(milliseconds: 250),
      decoration: BoxDecoration(
        color: background,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: border),
      ),
      child: Material(
        // ListTile рисует фон и брызги на ближайшем Material — без
        // своего Material под DecoratedBox всплывают отладочные
        // предупреждения в тестах.
        type: MaterialType.transparency,
        child: ListTile(
          onTap: onTap,
          title: Text(
            label,
            style: Theme.of(context)
                .textTheme
                .titleMedium
                ?.copyWith(color: textColor),
          ),
          trailing: icon != null ? Icon(icon, color: border) : null,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
        ),
      ),
    );
  }
}
