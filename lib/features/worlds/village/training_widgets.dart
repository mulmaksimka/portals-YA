import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/dictionary/dictionary_service.dart';
import '../../../core/speech/speech_service.dart';
import '../../../core/storage/profile_store.dart';
import '../../../core/theme/app_theme.dart';

/// Состояние варианта ответа в тренировочных механиках.
enum ChipState { idle, correct, wrong, faded }

/// Вариант ответа (кнопка-плитка) для тренировочных механик.
class AnswerChip extends StatelessWidget {
  const AnswerChip({
    super.key,
    required this.label,
    required this.state,
    this.onTap,
  });

  final String label;
  final ChipState state;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final Color fill;
    final Color border;
    final Color textColor;

    switch (state) {
      case ChipState.idle:
        fill = AppTheme.surface;
        border = AppTheme.portalPurple.withValues(alpha: 0.6);
        textColor = Colors.white;
        break;
      case ChipState.correct:
        fill = Colors.green.withValues(alpha: 0.35);
        border = Colors.greenAccent;
        textColor = Colors.white;
        break;
      case ChipState.wrong:
        fill = Colors.red.withValues(alpha: 0.35);
        border = Colors.redAccent;
        textColor = Colors.white;
        break;
      case ChipState.faded:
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
        onTap: state == ChipState.idle ? onTap : null,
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

/// Карточка задания тренировки: английское слово и кнопка
/// прослушивания (живое аудио из словаря или системный TTS).
class WordPromptCard extends ConsumerWidget {
  const WordPromptCard({super.key, required this.en, this.hint});

  final String en;
  final String? hint;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return Container(
      width: 280,
      padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 20),
      decoration: BoxDecoration(
        color: AppTheme.surface,
        borderRadius: BorderRadius.circular(24),
        border: Border.all(color: AppTheme.portalPurple, width: 2),
        boxShadow: [
          BoxShadow(
            color: AppTheme.portalPurple.withValues(alpha: 0.35),
            blurRadius: 24,
          ),
        ],
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Flexible(
                child: Text(
                  en,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: Theme.of(context).textTheme.headlineMedium?.copyWith(
                        fontWeight: FontWeight.bold,
                        letterSpacing: 1,
                      ),
                ),
              ),
              IconButton(
                icon: const Icon(Icons.record_voice_over,
                    size: 22, color: AppTheme.portalTeal),
                tooltip: 'Послушать слово',
                onPressed: () async {
                  final bool played = await ref
                      .read(dictionaryServiceProvider)
                      .playPronunciation(en);
                  if (!played) {
                    await ref
                        .read(speechServiceProvider)
                        .speak(en, respectVoiceSetting: false);
                  }
                },
              ),
            ],
          ),
          if (hint != null)
            Text(
              hint!,
              textAlign: TextAlign.center,
              style: Theme.of(context)
                  .textTheme
                  .bodySmall
                  ?.copyWith(color: Colors.white70),
            ),
        ],
      ),
    );
  }
}

/// Тумблер озвучки слов в тренировочных механиках.
class VoiceToggle extends ConsumerStatefulWidget {
  const VoiceToggle({super.key});

  @override
  ConsumerState<VoiceToggle> createState() => _VoiceToggleState();
}

class _VoiceToggleState extends ConsumerState<VoiceToggle> {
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
