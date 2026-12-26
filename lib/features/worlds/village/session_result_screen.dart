import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/dictionary/dictionary_service.dart';
import '../../../core/statistics/learning_activity_record.dart';
import '../../statistics/learning_activity_history.dart';
import '../../../core/storage/profile_store.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/speech/speech_service.dart';
import '../../../core/ui/soft_route.dart';
import '../../../data/content/word_id.dart';
import '../world_info.dart';
import 'arcade_sprint_screen.dart';
import 'session_outcome.dart';

/// Экран результата сессии: очки, рекорд, точность, награда
/// и слова, которые встретились за раунд (с транскрипцией).
class SessionResultScreen extends ConsumerStatefulWidget {
  const SessionResultScreen({
    super.key,
    required this.world,
    required this.outcome,
    this.title,
    this.onRetry,
    this.lootItems = const <String>[],
    this.lootTitle = 'Найдено в рейде',
  });

  final WorldInfo world;
  final SessionOutcome outcome;

  /// Заголовок шапки. По умолчанию — «Сессия завершена» (или «Чек уровня»),
  /// тренировочные механики передают своё название.
  final String? title;

  /// Повторить запуск. null — повторяется сессия спринта (по умолчанию).
  final VoidCallback? onRetry;

  /// Найденные в рейде предметы (готовые строки для показа).
  /// Пусто — секция не показывается.
  final List<String> lootItems;

  /// Заголовок секции лута: рейд — «Найдено в рейде», босс — своя.
  final String lootTitle;

  @override
  ConsumerState<SessionResultScreen> createState() =>
      _SessionResultScreenState();
}

class _SessionResultScreenState extends ConsumerState<SessionResultScreen> {
  /// Транскрипции запрашиваются один раз при открытии экрана.
  late final Map<String, Future<DictionaryEntry?>> _lookups;

  @override
  void initState() {
    super.initState();
    _lookups = <String, Future<DictionaryEntry?>>{
      for (final RoundLog log in _uniqueWords())
        log.en.toLowerCase():
            ref.read(dictionaryServiceProvider).lookup(log.en),
    };
    _recordLearningActivity();
  }

  /// Побочный эффект статистики (AUD-INTG-002): на каждое открытие
  /// экрана результата записывается одна завершённая сессия. Запись
  /// опциональна — без подмены в composition root это no-op, поэтому
  /// поток награды и виджет-тесты не зависят от статистики. Ошибки
  /// записи логируются, а не показываются пользователю: статистика
  /// не должна блокировать экран результата.
  void _recordLearningActivity() {
    final LearningActivityHistory? history =
        ref.read(activityHistoryProvider);
    if (history == null) {
      return;
    }

    final DateTime completedAt = DateTime.now();
    final String id =
        '${widget.outcome.isCheck ? 'check' : 'session'}:'
        '${widget.outcome.level}:${widget.outcome.session}:'
        '${completedAt.millisecondsSinceEpoch}';
    // Защита от рассинхрона счётчиков (прод-инцидент 26.12.2026):
    // если правильных ответов оказалось больше общего числа упражнений,
    // запись статистики не должна падать — статистика не блокирует
    // экран результата.
    final int total = widget.outcome.totalCount;
    final int correct = widget.outcome.correctCount > total
        ? total
        : widget.outcome.correctCount;
    final LearningActivityRecord record = LearningActivityRecord(
      id: id,
      startedAt: completedAt,
      completedAt: completedAt,
      totalExercises: total,
      correctAnswers: correct,
    );

    unawaited(
      history.append(record).then<void>(
        (void _) {},
        onError: (Object error, StackTrace stackTrace) {
          debugPrint('[LEARNING_HISTORY] запись активности не удалась: $error');
        },
      ),
    );
  }

  List<RoundLog> _uniqueWords() {
    final List<RoundLog> unique = <RoundLog>[];
    for (final RoundLog log in widget.outcome.rounds) {
      if (!unique.any((RoundLog u) => u.en == log.en)) {
        unique.add(log);
      }
    }
    return unique;
  }

  bool get _isRecord =>
      widget.outcome.score > widget.outcome.previousBest;

  bool _addedToRepeats = false;

  Future<void> _addWordsToRepeats() async {
    final ProfileStore store = ref.read(profileStoreProvider);
    for (final RoundLog log in _uniqueWords()) {
      // A3-06 этап 3: в повторение — wordId из раунда; если его нет,
      // восстанавливаем по уровню сессии. У тренировок без уровня
      // (0) слово в повторение не добавляем — они уже в контуре SM-2.
      final String? wordId = log.wordId ??
          (widget.outcome.level > 0
              ? wordIdFor(widget.outcome.level, log.en)
              : null);
      if (wordId == null) continue;
      await store.addRepeatWord(wordId);
    }
    if (!mounted) return;
    setState(() => _addedToRepeats = true);
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        content: Text('Слова добавлены в повторение — вкладка «Словарь»'),
      ),
    );
  }

  double get _accuracy => widget.outcome.totalCount == 0
      ? 0
      : widget.outcome.correctCount / widget.outcome.totalCount;

  @override
  Widget build(BuildContext context) {
    final TextTheme textTheme = Theme.of(context).textTheme;
    final SessionOutcome outcome = widget.outcome;
    final WorldInfo world = widget.world;

    return Scaffold(
      appBar: AppBar(
        title: Text(
          widget.title ??
              (outcome.isCheck ? 'Чек уровня' : 'Сессия завершена'),
          style: textTheme.titleMedium,
        ),
        centerTitle: true,
      ),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
          children: [
            // Очки и рекорд
            Center(
              child: Column(
                children: [
                  Text(
                    '${outcome.score}',
                    style: textTheme.displaySmall
                        ?.copyWith(fontWeight: FontWeight.bold),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    _isRecord ? 'Новый личный рекорд!' : 'Личный рекорд: ${outcome.previousBest}',
                    style: textTheme.bodyMedium?.copyWith(
                      color: _isRecord ? AppTheme.portalTeal : Colors.white70,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 16),
            // Звёзды чека / точность
            Card(
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('Точность', style: textTheme.titleSmall),
                    const SizedBox(height: 6),
                    Text(
                      '${( _accuracy * 100).round()}% '
                      '(${outcome.correctCount} из ${outcome.totalCount})',
                    ),
                    if (outcome.isCheck) ...[
                      const SizedBox(height: 12),
                      Row(
                        children: [
                          for (int i = 1; i <= 3; i++)
                            Icon(
                              i <= (outcome.stars ?? 0)
                                  ? Icons.star
                                  : Icons.star_border,
                              color: Colors.amberAccent,
                              size: 30,
                            ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              outcome.stars == null || outcome.stars == 0
                                  ? 'Чек не пройден: нужно 60% и больше'
                                  : 'Уровень пройден!',
                              style: textTheme.bodyMedium,
                            ),
                          ),
                        ],
                      ),
                    ],
                    if (!outcome.isCheck) ...[
                      const SizedBox(height: 12),
                      Text(
                        'Серия верных ответов: ${outcome.bestCombo}',
                        style: textTheme.bodyMedium,
                      ),
                    ],
                  ],
                ),
              ),
            ),
            const SizedBox(height: 12),
            // Награда с анимацией
            Card(
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Row(
                  children: [
                    const Icon(Icons.monetization_on,
                        color: Colors.amberAccent, size: 28),
                    const SizedBox(width: 10),
                    Expanded(
                      child: _AnimatedNumber(target: outcome.coins, suffix: 'монет'),
                    ),
                    const Icon(Icons.bolt, color: AppTheme.portalTeal, size: 28),
                    const SizedBox(width: 10),
                    Expanded(
                      child: _AnimatedNumber(target: outcome.xp, suffix: 'опыта'),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 12),
            if (widget.lootItems.isNotEmpty) ...[
              // Лут из рейда: что попало в сумку.
              Text(widget.lootTitle, style: textTheme.titleSmall),
              const SizedBox(height: 6),
              for (final String item in widget.lootItems)
                Padding(
                  padding: const EdgeInsets.only(bottom: 6),
                  child: Row(
                    children: [
                      const Icon(Icons.inventory_2,
                          color: Colors.amberAccent, size: 20),
                      const SizedBox(width: 10),
                      Expanded(child: Text(item)),
                    ],
                  ),
                ),
              const SizedBox(height: 12),
            ],
            // Слова сессии
            Text('Слова сессии', style: textTheme.titleSmall),
            const SizedBox(height: 6),
            ..._buildWordRows(),
            const SizedBox(height: 12),
            // Кнопка отложить слова «на повторение» — попадают в
            // словарь, вкладку «Повторение», и участвуют в мини-игре.
            if (_addedToRepeats)
              Padding(
                padding: const EdgeInsets.only(bottom: 12),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    const Icon(Icons.bookmark,
                        color: AppTheme.portalTeal, size: 20),
                    const SizedBox(width: 8),
                    Flexible(
                      child: Text('Слова добавлены в повторение',
                          style: textTheme.bodySmall
                              ?.copyWith(color: AppTheme.portalTeal)),
                    ),
                  ],
                ),
              )
            else if (_uniqueWords().isNotEmpty)
              Padding(
                padding: const EdgeInsets.only(bottom: 12),
                child: SizedBox(
                  width: double.infinity,
                  child: OutlinedButton.icon(
                    icon: const Icon(Icons.bookmark_add),
                    label: const Text('Добавить слова в повторение'),
                    onPressed: _addWordsToRepeats,
                  ),
                ),
              ),
            const SizedBox(height: 8),
            Row(
              children: [
                Expanded(
                  child: FilledButton.tonal(
                    onPressed: () {
                      if (widget.onRetry != null) {
                        widget.onRetry!();
                        return;
                      }
                      Navigator.of(context).pushReplacement(
                        SoftRoute<void>(
                          builder: (BuildContext context) =>
                              ArcadeSprintScreen(
                            world: world,
                            level: outcome.level,
                            session: outcome.session,
                            isCheck: outcome.isCheck,
                          ),
                        ),
                      );
                    },
                    child: const Text('Ещё раз'),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: FilledButton(
                    onPressed: () => Navigator.of(context).pop(),
                    child: const Text('На карту'),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  List<Widget> _buildWordRows() {
    final List<RoundLog> unique = _uniqueWords();
    return [
      for (final RoundLog log in unique)
        Padding(
          padding: const EdgeInsets.only(bottom: 8),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              Icon(
                log.correct ? Icons.check_circle : Icons.cancel,
                color: log.correct ? AppTheme.portalTeal : Colors.redAccent,
                size: 20,
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      '${log.en} — ${log.ru}',
                      style: const TextStyle(fontWeight: FontWeight.w600),
                    ),
                    // Транскрипция из словаря (если есть интернет —
                    // иначе строка остаётся пустой).
                    SizedBox(
                      height: 16,
                      child: Align(
                        alignment: Alignment.centerLeft,
                        child: FutureBuilder<DictionaryEntry?>(
                          future: _lookups[log.en.toLowerCase()],
                          builder: (
                            BuildContext context,
                            AsyncSnapshot<DictionaryEntry?> snapshot,
                          ) {
                            final String? phonetic = snapshot.data?.phonetic;
                            return Text(
                              phonetic ?? '',
                              style: const TextStyle(
                                  fontSize: 12, color: Colors.white54),
                            );
                          },
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              _SpeakButton(text: log.en),
              Container(
                padding: const EdgeInsets.symmetric(
                    horizontal: 8, vertical: 2),
                decoration: BoxDecoration(
                  color: log.isNew
                      ? AppTheme.portalPurple.withValues(alpha: 0.35)
                      : Colors.white12,
                  borderRadius: BorderRadius.circular(999),
                ),
                child: Text(
                  log.isNew ? 'новое' : 'повтор',
                  style: const TextStyle(fontSize: 11),
                ),
              ),
            ],
          ),
        ),
    ];
  }
}

/// Кнопка прослушивания слова: сначала живое аудио из словаря,
/// если его нет — системный TTS.
class _SpeakButton extends ConsumerWidget {
  const _SpeakButton({required this.text});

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

/// Число, которое «набегает» от нуля до целевого значения.
class _AnimatedNumber extends StatelessWidget {
  const _AnimatedNumber({required this.target, required this.suffix});

  final int target;
  final String suffix;

  @override
  Widget build(BuildContext context) {
    return TweenAnimationBuilder<double>(
      tween: Tween<double>(begin: 0, end: target.toDouble()),
      duration: const Duration(milliseconds: 900),
      curve: Curves.easeOut,
      builder: (BuildContext context, double value, Widget? child) {
        return Text(
          '${value.round()} $suffix',
          style: Theme.of(context)
              .textTheme
              .titleMedium
              ?.copyWith(fontWeight: FontWeight.bold),
        );
      },
    );
  }
}
