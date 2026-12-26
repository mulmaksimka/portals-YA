import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/game/reward_service.dart';
import '../../../core/speech/speech_service.dart';
import '../../../core/storage/profile_store.dart';
import '../../../core/theme/app_theme.dart';
import '../../../data/content/village_models.dart';

/// Диалоговый квест: сценка с NPC.
///
/// NPC говорит по-английски, игрок выбирает реплики. Ошибка не
/// наказывается: реплику можно выбрать снова. За первый полный
/// разговор — награда монетами и опытом. Реплики озвучиваются
/// системным синтезатором речи.
class DialogQuestScreen extends ConsumerStatefulWidget {
  const DialogQuestScreen({super.key, required this.quest});

  final VillageDialogQuest quest;

  @override
  ConsumerState<DialogQuestScreen> createState() =>
      _DialogQuestScreenState();
}

class _DialogQuestScreenState extends ConsumerState<DialogQuestScreen> {
  int _stepIndex = 0;
  final Set<int> _wrongTried = <int>{};

  /// Выбранная (верная) реплика каждого пройденного шага — для истории.
  final List<int> _chosenReplies = <int>[];

  bool _finished = false;

  /// Награда выдаётся только за первый полный разговор.
  bool _firstCompletion = false;

  @override
  void initState() {
    super.initState();
    _speakNpcLine();
  }

  void _speakNpcLine() {
    ref
        .read(speechServiceProvider)
        .speak(widget.quest.steps[_stepIndex].npcEn);
  }

  void _onReply(int index) {
    if (_finished) return;
    final DialogStep step = widget.quest.steps[_stepIndex];
    final DialogReply reply = step.replies[index];

    if (!reply.isCorrect) {
      setState(() => _wrongTried.add(index));
      return;
    }

    ref.read(speechServiceProvider).speak(reply.en);

    if (_stepIndex + 1 < widget.quest.steps.length) {
      setState(() {
        _chosenReplies.add(index);
        _wrongTried.clear();
        _stepIndex += 1;
      });
      _speakNpcLine();
    } else {
      _finishQuest();
    }
  }

  Future<void> _finishQuest() async {
    final ProfileStore store = ref.read(profileStoreProvider);
    _firstCompletion = !store.isDialogDone(widget.quest.level);
    if (_firstCompletion) {
      // D-01: награда за первый полный диалог — идемпотентное событие
      // (dialog:first:<level>): повторный диалог после сбоя записи
      // отметки не удвоит награду — реестр уже содержит событие.
      try {
        await ref.read(rewardServiceProvider).grant(
          eventId: 'dialog:first:${widget.quest.level}',
          reward: Reward(xp: widget.quest.xp, coins: widget.quest.coins),
        );
      } on GameFailure catch (error) {
        if (!mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Не удалось начислить награду: ${error.message}'),
          ),
        );
        return;
      }
      await store.markDialogDone(widget.quest.level);
    }
    setState(() => _finished = true);
  }

  void _restart() {
    setState(() {
      _stepIndex = 0;
      _wrongTried.clear();
      _chosenReplies.clear();
      _finished = false;
    });
    _speakNpcLine();
  }

  @override
  Widget build(BuildContext context) {
    final TextTheme textTheme = Theme.of(context).textTheme;
    final VillageDialogQuest quest = widget.quest;

    return Scaffold(
      appBar: AppBar(
        title: Text(
          'Диалог: ${quest.scene}',
          style: textTheme.titleMedium,
        ),
        centerTitle: true,
      ),
      body: SafeArea(
        child: _finished
            ? _buildReward(textTheme)
            : ListView(
                key: const ValueKey<String>('dialogList'),
                padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
                children: [
                  // История разговора: прошлые шаги.
                  for (int i = 0; i < _stepIndex; i++)
                    _buildHistoryStep(quest.steps[i], _chosenReplies[i],
                        textTheme),
                  // Текущий шаг.
                  _buildNpcBubble(quest.steps[_stepIndex], textTheme,
                      isCurrent: true),
                  const SizedBox(height: 12),
                  for (int i = 0;
                      i < quest.steps[_stepIndex].replies.length;
                      i++)
                    _buildReplyButton(
                        quest.steps[_stepIndex].replies[i], i, textTheme),
                  if (_wrongTried.isNotEmpty) ...[
                    const SizedBox(height: 10),
                    Text(
                      '${quest.npcName} ждёт другого ответа. Попробуй ещё раз!',
                      style: textTheme.bodySmall
                          ?.copyWith(color: Colors.redAccent),
                    ),
                  ],
                ],
              ),
      ),
    );
  }

  Widget _buildNpcBubble(
    DialogStep step,
    TextTheme textTheme, {
    required bool isCurrent,
  }) {
    return Align(
      alignment: Alignment.centerLeft,
      child: Card(
        color: AppTheme.surface,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              CircleAvatar(
                radius: 18,
                backgroundColor:
                    AppTheme.portalPurple.withValues(alpha: 0.35),
                child: Icon(widget.quest.npcIcon, size: 20),
              ),
              const SizedBox(width: 10),
              ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 240),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      widget.quest.npcName,
                      style: textTheme.bodySmall
                          ?.copyWith(color: AppTheme.portalTeal),
                    ),
                    Text(
                      step.npcEn,
                      style: textTheme.bodyLarge
                          ?.copyWith(fontWeight: FontWeight.w600),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      step.npcRu,
                      style: textTheme.bodySmall
                          ?.copyWith(color: Colors.white70),
                    ),
                  ],
                ),
              ),
              _SpeakButton(text: step.npcEn),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildHistoryStep(DialogStep step, int chosenIndex,
      TextTheme textTheme) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _buildNpcBubble(step, textTheme, isCurrent: false),
          const SizedBox(height: 4),
          // Ответ игрока — справа.
          Align(
            alignment: Alignment.centerRight,
            child: Container(
              padding:
                  const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              decoration: BoxDecoration(
                color: AppTheme.portalTeal.withValues(alpha: 0.25),
                borderRadius: BorderRadius.circular(16),
              ),
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 260),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      step.replies[chosenIndex].en,
                      style: textTheme.bodyMedium
                          ?.copyWith(fontWeight: FontWeight.w600),
                    ),
                    Text(
                      step.replies[chosenIndex].ru,
                      style: textTheme.bodySmall
                          ?.copyWith(color: Colors.white70),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildReplyButton(
      DialogReply reply, int index, TextTheme textTheme) {
    final bool wrong = _wrongTried.contains(index);

    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Card(
        child: InkWell(
          onTap: wrong ? null : () => _onReply(index),
          borderRadius: BorderRadius.circular(14),
          child: Container(
            width: double.infinity,
            padding:
                const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(14),
              border: Border.all(
                color: wrong
                    ? Colors.redAccent
                    : AppTheme.portalPurple.withValues(alpha: 0.6),
                width: 2,
              ),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  reply.en,
                  style: textTheme.bodyLarge?.copyWith(
                    fontWeight: FontWeight.w600,
                    color: wrong ? Colors.white54 : Colors.white,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  reply.ru,
                  style: textTheme.bodySmall
                      ?.copyWith(color: Colors.white54),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildReward(TextTheme textTheme) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            const Icon(Icons.forum, color: AppTheme.portalTeal, size: 48),
            const SizedBox(height: 12),
            Text(
              'Разговор состоялся!',
              style: textTheme.headlineSmall
                  ?.copyWith(fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 12),
            if (_firstCompletion) ...[
              Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  const Icon(Icons.monetization_on,
                      color: Colors.amberAccent, size: 24),
                  const SizedBox(width: 8),
                  Text(
                    '+${widget.quest.coins} монет',
                    style: textTheme.titleMedium
                        ?.copyWith(fontWeight: FontWeight.bold),
                  ),
                  const SizedBox(width: 20),
                  const Icon(Icons.bolt,
                      color: AppTheme.portalTeal, size: 24),
                  const SizedBox(width: 8),
                  Text(
                    '+${widget.quest.xp} опыта',
                    style: textTheme.titleMedium
                        ?.copyWith(fontWeight: FontWeight.bold),
                  ),
                ],
              ),
            ] else ...[
              Text(
                'Повторение — без награды, но слова запоминаются.',
                style: textTheme.bodyMedium
                    ?.copyWith(color: Colors.white70),
              ),
            ],
            const SizedBox(height: 28),
            Row(
              children: [
                Expanded(
                  child: FilledButton.tonal(
                    onPressed: _restart,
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
}

/// Кнопка прослушивания реплики (TTS).
class _SpeakButton extends ConsumerWidget {
  const _SpeakButton({required this.text});

  final String text;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return IconButton(
      icon: const Icon(Icons.record_voice_over,
          size: 22, color: AppTheme.portalTeal),
      tooltip: 'Послушать',
      onPressed: () =>
          ref.read(speechServiceProvider).speak(text, respectVoiceSetting: false),
    );
  }
}
