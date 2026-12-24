import 'dart:async';
import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/storage/profile_store.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/ui/soft_route.dart';
import '../../home/home_shell.dart';
import 'placement_questions.dart';
import 'placement_result_screen.dart';

/// Адаптивный входной тест из 12 вопросов.
///
/// Два верных ответа подряд повышают сложность, ошибка снижает
/// сложность на один уровень (но не ниже A1).
class PlacementTestScreen extends ConsumerStatefulWidget {
  const PlacementTestScreen({super.key});

  @override
  ConsumerState<PlacementTestScreen> createState() =>
      _PlacementTestScreenState();
}

class _PlacementTestScreenState extends ConsumerState<PlacementTestScreen> {
  static const int _totalQuestions = 12;

  static const Duration _feedbackDuration = Duration(milliseconds: 1500);

  final Random _random = Random();

  /// Перемешанный порядок вопросов внутри каждого уровня.
  late final List<List<int>> _questionOrders;

  /// Курсор вопросов внутри каждого уровня.
  late final List<int> _cursors;

  late PlacementQuestion _question;

  List<int> _optionOrder = <int>[];

  int _band = 0;
  int _streak = 0;
  int _answered = 0;

  int? _chosen;
  bool _revealed = false;
  bool _leaving = false;
  bool _savingSkip = false;

  Timer? _advanceTimer;

  @override
  void initState() {
    super.initState();
    _questionOrders = <List<int>>[
      for (final List<PlacementQuestion> questions in questionsByBand)
        List<int>.generate(questions.length, (int index) => index)
          ..shuffle(_random),
    ];
    _cursors = List<int>.filled(questionsByBand.length, 0);
    _pickQuestion();
  }

  @override
  void dispose() {
    _advanceTimer?.cancel();
    super.dispose();
  }

  /// Курсор относится к сложности выбранного вопроса.
  ///
  /// Он продвигается при выборе вопроса, до изменения сложности:
  /// в старой версии после ответа менялся уровень, а курсор
  /// увеличивался уже в новой группе — первый вопрос новой сложности
  /// пропускался. Теперь курсор растёт в той группе, откуда взят
  /// вопрос.
  void _pickQuestion() {
    final List<int> order = _questionOrders[_band];
    if (_cursors[_band] >= order.length) {
      final int previousIndex = order.last;
      order.shuffle(_random);
      // При новом круге избегаем немедленного повтора вопроса.
      if (order.length > 1 && order.first == previousIndex) {
        final int first = order[0];
        order[0] = order[1];
        order[1] = first;
      }
      _cursors[_band] = 0;
    }

    final int questionIndex = order[_cursors[_band]];
    _cursors[_band] += 1;
    _question = questionsByBand[_band][questionIndex];
    _optionOrder = List<int>.generate(
      _question.options.length,
      (int index) => index,
    )..shuffle(_random);
  }

  bool get _chosenCorrect {
    final int? chosen = _chosen;
    return chosen != null && _optionOrder[chosen] == _question.correctIndex;
  }

  void _answer(int displayedIndex) {
    if (_revealed || _leaving || _savingSkip) return;

    final bool correct =
        _optionOrder[displayedIndex] == _question.correctIndex;

    setState(() {
      _chosen = displayedIndex;
      _revealed = true;
      _answered += 1;
      if (correct) {
        _streak += 1;
        if (_streak >= 2) {
          if (_band < cefrLevels.length - 1) {
            _band += 1;
          }
          _streak = 0;
        }
      } else {
        _streak = 0;
        if (_band > 0) {
          _band -= 1;
        }
      }
    });

    _advanceTimer?.cancel();
    _advanceTimer = Timer(_feedbackDuration, _advance);
  }

  void _advance() {
    if (!mounted || _leaving || _savingSkip) return;

    _advanceTimer?.cancel();

    if (_answered >= _totalQuestions) {
      _leaving = true;
      Navigator.of(context).pushReplacement(
        SoftRoute<void>(
          builder: (BuildContext context) =>
              PlacementResultScreen(level: cefrLevels[_band]),
        ),
      );
      return;
    }

    setState(() {
      _chosen = null;
      _revealed = false;
      _pickQuestion();
    });
  }

  /// Сначала сохраняет A1, затем открывает главный экран.
  ///
  /// Так тест не появляется заново при каждом запуске, а перепройти
  /// его можно в любой момент кнопкой на карте миров.
  Future<void> _skip() async {
    if (_savingSkip || _leaving) return;

    _advanceTimer?.cancel();
    setState(() => _savingSkip = true);

    try {
      await ref.read(profileStoreProvider).savePlacement(cefrLevels.first);
    } catch (_) {
      if (!mounted) return;
      setState(() => _savingSkip = false);
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Не удалось сохранить результат. Попробуй ещё раз.'),
        ),
      );
      // Если ответ уже показан — возвращаем таймер перехода.
      if (_revealed) {
        _advanceTimer = Timer(_feedbackDuration, _advance);
      }
      return;
    }

    if (!mounted) return;
    _leaving = true;
    Navigator.of(context).pushReplacement(
      SoftRoute<void>(
        builder: (BuildContext context) => const HomeShell(),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final TextTheme textTheme = Theme.of(context).textTheme;

    // Счётчик останавливается на «12 из 12», пока показан последний
    // ответ.
    final int questionNumber =
        min(_revealed ? _answered : _answered + 1, _totalQuestions);

    return Scaffold(
      appBar: AppBar(
        title: const Text('Портал-квест'),
        actions: <Widget>[
          TextButton(
            onPressed: _savingSkip || _leaving ? null : _skip,
            child: Text(_savingSkip ? 'Сохраняем…' : 'Пропустить'),
          ),
        ],
      ),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(20),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              Row(
                children: <Widget>[
                  Expanded(
                    child: Text(
                      'Вопрос $questionNumber из $_totalQuestions',
                      style: textTheme.titleMedium?.copyWith(
                        color: Colors.white70,
                      ),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Text(
                    cefrLevels[_question.band],
                    style: textTheme.titleMedium?.copyWith(
                      color: AppTheme.portalTeal,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              ClipRRect(
                borderRadius: BorderRadius.circular(999),
                child: LinearProgressIndicator(
                  value: _answered / _totalQuestions,
                  minHeight: 6,
                  color: AppTheme.portalTeal,
                  backgroundColor: Colors.white12,
                ),
              ),
              const SizedBox(height: 28),
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  Container(
                    width: 52,
                    height: 52,
                    decoration: const BoxDecoration(
                      shape: BoxShape.circle,
                      gradient: LinearGradient(
                        colors: <Color>[
                          AppTheme.portalPurple,
                          AppTheme.portalTeal,
                        ],
                        begin: Alignment.topLeft,
                        end: Alignment.bottomRight,
                      ),
                    ),
                    child: const Icon(
                      Icons.auto_awesome,
                      color: Colors.white,
                      size: 26,
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Container(
                      padding: const EdgeInsets.all(14),
                      decoration: BoxDecoration(
                        color: Colors.white.withValues(alpha: 0.06),
                        borderRadius: BorderRadius.circular(18),
                      ),
                      child: Text(
                        _question.prompt,
                        style: textTheme.bodyLarge?.copyWith(
                          color: Colors.white70,
                        ),
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 24),
              Text(
                _question.question,
                textAlign: TextAlign.center,
                style: textTheme.headlineSmall?.copyWith(
                  color: Colors.white,
                  fontWeight: FontWeight.bold,
                ),
              ),
              const SizedBox(height: 24),
              for (int index = 0; index < _optionOrder.length; index++)
                Padding(
                  padding: const EdgeInsets.only(bottom: 10),
                  child: _buildOption(index),
                ),
              AnimatedSize(
                duration: const Duration(milliseconds: 200),
                alignment: Alignment.topCenter,
                child: _revealed
                    ? _buildFeedback()
                    : const SizedBox.shrink(),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildOption(int displayedIndex) {
    final int originalIndex = _optionOrder[displayedIndex];
    final bool correct = originalIndex == _question.correctIndex;
    final bool selected = displayedIndex == _chosen;

    Color background = Colors.white.withValues(alpha: 0.06);
    Color border = Colors.white24;
    Color foreground = Colors.white;
    IconData? icon;

    if (_revealed) {
      if (correct) {
        background = AppTheme.portalTeal.withValues(alpha: 0.18);
        border = AppTheme.portalTeal;
        icon = Icons.check_circle_outline;
      } else if (selected) {
        background = Colors.redAccent.withValues(alpha: 0.18);
        border = Colors.redAccent;
        icon = Icons.cancel_outlined;
      } else {
        foreground = Colors.white38;
        border = Colors.white12;
      }
    }

    return Semantics(
      selected: selected,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 200),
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
          borderRadius: BorderRadius.circular(14),
          clipBehavior: Clip.antiAlias,
          child: ListTile(
            onTap: _revealed || _savingSkip || _leaving
                ? null
                : () => _answer(displayedIndex),
            contentPadding: const EdgeInsets.symmetric(
              horizontal: 16,
              vertical: 6,
            ),
            title: Text(
              _question.options[originalIndex],
              style: Theme.of(context).textTheme.titleMedium?.copyWith(
                    color: foreground,
                  ),
            ),
            trailing: icon == null ? null : Icon(icon, color: border),
          ),
        ),
      ),
    );
  }

  Widget _buildFeedback() {
    final bool correct = _chosenCorrect;
    final Color color = correct ? AppTheme.portalTeal : Colors.redAccent;
    final String? note = _question.note;

    return Semantics(
      liveRegion: true,
      child: Container(
        margin: const EdgeInsets.only(top: 8),
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: color.withValues(alpha: 0.15),
          borderRadius: BorderRadius.circular(14),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            Text(
              correct
                  ? 'Верно! Портал вспыхивает ярче.'
                  : 'Верный ответ — ${_question.options[_question.correctIndex]}.',
              style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                    color: color,
                  ),
            ),
            if (note != null && note.isNotEmpty) ...<Widget>[
              const SizedBox(height: 8),
              Text(
                note,
                style: Theme.of(context).textTheme.bodySmall?.copyWith(
                      color: Colors.white70,
                    ),
              ),
            ],
            const SizedBox(height: 8),
            Align(
              alignment: Alignment.centerRight,
              child: TextButton(
                onPressed: _savingSkip || _leaving ? null : _advance,
                child: Text(
                  _answered >= _totalQuestions ? 'Результат' : 'Дальше',
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
