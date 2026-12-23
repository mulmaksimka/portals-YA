import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/theme/app_theme.dart';
import '../../../core/speech/speech_service.dart';
import '../world_info.dart';
import 'arcade_sprint_screen.dart';
import 'session_outcome.dart';

/// Экран результата сессии: очки, рекорд, точность, награда
/// и слова, которые встретились за раунд.
class SessionResultScreen extends StatelessWidget {
  const SessionResultScreen({
    super.key,
    required this.world,
    required this.outcome,
  });

  final WorldInfo world;
  final SessionOutcome outcome;

  bool get _isRecord => outcome.score > outcome.previousBest;

  double get _accuracy =>
      outcome.totalCount == 0 ? 0 : outcome.correctCount / outcome.totalCount;

  @override
  Widget build(BuildContext context) {
    final TextTheme textTheme = Theme.of(context).textTheme;

    return Scaffold(
      appBar: AppBar(
        title: Text(
          outcome.isCheck ? 'Чек уровня' : 'Сессия завершена',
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
                    _AnimatedNumber(target: outcome.coins, suffix: 'монет'),
                    const Spacer(),
                    const Icon(Icons.bolt, color: AppTheme.portalTeal, size: 28),
                    const SizedBox(width: 10),
                    _AnimatedNumber(target: outcome.xp, suffix: 'опыта'),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 12),
            // Слова сессии
            Text('Слова сессии', style: textTheme.titleSmall),
            const SizedBox(height: 6),
            ..._buildWordRows(),
            const SizedBox(height: 20),
            Row(
              children: [
                Expanded(
                  child: FilledButton.tonal(
                    onPressed: () {
                      Navigator.of(context).pushReplacement(
                        MaterialPageRoute<void>(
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
    // Группируем по слову: уникальные, в порядке первого появления.
    final List<RoundLog> unique = <RoundLog>[];
    for (final RoundLog log in outcome.rounds) {
      if (!unique.any((RoundLog u) => u.en == log.en)) {
        unique.add(log);
      }
    }
    return [
      for (final RoundLog log in unique)
        Padding(
          padding: const EdgeInsets.only(bottom: 8),
          child: Row(
            children: [
              Icon(
                log.correct ? Icons.check_circle : Icons.cancel,
                color: log.correct ? AppTheme.portalTeal : Colors.redAccent,
                size: 20,
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  '${log.en} — ${log.ru}',
                  style: const TextStyle(fontWeight: FontWeight.w600),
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

/// Кнопка прослушивания слова (TTS).
class _SpeakButton extends ConsumerWidget {
  const _SpeakButton({required this.text});

  final String text;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return IconButton(
      icon: const Icon(Icons.record_voice_over,
          size: 22, color: AppTheme.portalTeal),
      tooltip: 'Послушать слово',
      onPressed: () => ref.read(speechServiceProvider).speak(text),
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
