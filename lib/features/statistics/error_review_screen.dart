// Повторение ошибок: UI-этап AUD-INTG-001 (этап 3).
//
// Экран списка ошибок, собранных [ErrorReviewBuilder] из истории
// попыток (INC-051), и точка запуска тренировки по ошибкам.
//
// Провайдер [errorReviewItemsProvider] — единственный источник списка
// для UI: без подменённой истории попыток он отдаёт пустой список
// (та же «мягкая» семантика, что у записи попыток — история ошибок не
// должна ломать геймплей и существующие виджет-тесты). После
// тренировки список перечитывается: верные ответы в тренировке пишут
// попытки с теми же exerciseId, и builder помечает слово исправленным.

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/learning/error_review.dart';
import '../../data/content/word_id.dart';
import '../../core/theme/app_theme.dart';
import '../../core/ui/soft_route.dart';
import '../worlds/village/error_review_training_screen.dart';
import '../worlds/world_info.dart';
import 'learning_attempt_history.dart';

/// Список ошибок по истории попыток: группировка builder-ом, порядок —
/// от свежих к старым. Без истории (composition root без подмены) —
/// пустой список, экран показывает пустое состояние.
final errorReviewItemsProvider = FutureProvider<List<ErrorReviewItem>>(
  (ref) async {
    final LearningAttemptHistory? history =
        ref.watch(learningAttemptHistoryProvider);
    if (history == null) {
      return const <ErrorReviewItem>[];
    }
    final List<LearningExerciseRecord> records = await history.getAll();
    return const ErrorReviewBuilder().build(records: records);
  },
);

/// Экран «Повторение ошибок»: слова, на которых последняя попытка
/// была неверной, и запуск тренировки по ним.
class ErrorReviewScreen extends ConsumerWidget {
  const ErrorReviewScreen({super.key, required this.world});

  final WorldInfo world;

  Future<void> _openTraining(
    BuildContext context,
    WidgetRef ref,
    List<ErrorReviewItem> items,
  ) async {
    await Navigator.of(context).push(
      SoftRoute<void>(
        builder: (BuildContext context) => ErrorReviewTrainingScreen(
          world: world,
          words: <String>[
            for (final ErrorReviewItem item in items)
              enFromWordId(item.exerciseId) ?? item.exerciseId,
          ],
        ),
      ),
    );
    // Тренировка могла исправить ошибки — перечитываем список.
    ref.invalidate(errorReviewItemsProvider);
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final AsyncValue<List<ErrorReviewItem>> items =
        ref.watch(errorReviewItemsProvider);
    final TextTheme textTheme = Theme.of(context).textTheme;

    return Scaffold(
      appBar: AppBar(
        title: const Text('Повторение ошибок'),
        centerTitle: true,
      ),
      body: SafeArea(
        child: items.when(
          loading: () => const Center(child: CircularProgressIndicator()),
          error: (Object error, StackTrace stackTrace) => Center(
            child: Padding(
              padding: const EdgeInsets.all(24),
              child: Text(
                'Не удалось загрузить ошибки: $error',
                textAlign: TextAlign.center,
                style: textTheme.bodySmall?.copyWith(color: Colors.white70),
              ),
            ),
          ),
          data: (List<ErrorReviewItem> list) {
            if (list.isEmpty) {
              return Center(
                child: Padding(
                  padding: const EdgeInsets.all(24),
                  child: Text(
                    'Ошибок нет — так держать! Попадай по мишеням '
                    'и корми Словоеда без промахов.',
                    textAlign: TextAlign.center,
                    style:
                        textTheme.bodySmall?.copyWith(color: Colors.white70),
                  ),
                ),
              );
            }

            return Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
                  child: Text(
                    'Ошибок: ${list.length}',
                    style: textTheme.titleMedium
                        ?.copyWith(fontWeight: FontWeight.bold),
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                  child: SizedBox(
                    width: double.infinity,
                    child: ElevatedButton.icon(
                      onPressed: () => _openTraining(context, ref, list),
                      icon: const Icon(Icons.fitness_center),
                      label: const Text('Тренировать ошибки'),
                    ),
                  ),
                ),
                Expanded(
                  child: ListView.builder(
                    padding: const EdgeInsets.all(16),
                    itemCount: list.length,
                    itemBuilder: (BuildContext context, int index) {
                      final ErrorReviewItem item = list[index];
                      return Card(
                        margin: const EdgeInsets.only(bottom: 12),
                        child: Padding(
                          padding: const EdgeInsets.all(16),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                item.prompt,
                                style: textTheme.titleMedium?.copyWith(
                                  fontWeight: FontWeight.bold,
                                  color: AppTheme.portalTeal,
                                ),
                              ),
                              const SizedBox(height: 4),
                              Text(
                                'Перевод: ${item.expectedAnswers.join(', ')}',
                                style: textTheme.bodySmall
                                    ?.copyWith(color: Colors.white70),
                              ),
                              const SizedBox(height: 2),
                              Text(
                                'Неверных попыток: ${item.wrongAttempts} · '
                                'последняя ${_formatDateTime(item.lastAttemptAt)}',
                                style: textTheme.bodySmall
                                    ?.copyWith(color: Colors.white70),
                              ),
                            ],
                          ),
                        ),
                      );
                    },
                  ),
                ),
              ],
            );
          },
        ),
      ),
    );
  }
}

/// Дата последней попытки без intl-зависимости: ДД.ММ.ГГГГ ЧЧ:ММ.
String _formatDateTime(DateTime time) {
  final String dd = time.day.toString().padLeft(2, '0');
  final String mm = time.month.toString().padLeft(2, '0');
  final String hh = time.hour.toString().padLeft(2, '0');
  final String mi = time.minute.toString().padLeft(2, '0');
  return '$dd.$mm.${time.year} $hh:$mi';
}
