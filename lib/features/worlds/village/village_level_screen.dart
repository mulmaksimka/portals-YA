import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/storage/profile_store.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/ui/soft_route.dart';
import '../../../data/content/village_content_provider.dart';
import '../../statistics/error_review_screen.dart';
import '../world_info.dart';
import 'arcade_sprint_screen.dart';
import 'dialog_quest_screen.dart';
import 'raid_screen.dart';
import 'recall_training_screen.dart';
import 'shadow_screen.dart';
import 'sniper_screen.dart';
import 'word_eater_screen.dart';

/// Карта уровня Деревни новичков.
///
/// Уровень = 3 сессии + финальный чек. Сессии открываются по очереди,
/// чек — после всех трёх. Звёзды уровня выдаются за чек:
/// 1 — прошёл, 2 — точность 70%+, 3 — точность 90%+ и серия 10.
class VillageLevelScreen extends ConsumerStatefulWidget {
  const VillageLevelScreen({super.key, required this.world});

  final WorldInfo world;

  @override
  ConsumerState<VillageLevelScreen> createState() =>
      _VillageLevelScreenState();
}

class _VillageLevelScreenState extends ConsumerState<VillageLevelScreen> {
  int _level = 1;

  @override
  void initState() {
    super.initState();
    final ProfileStore store = ref.read(profileStoreProvider);
    int chosen = 1;
    for (int i = 1; i <= 3; i++) {
      final bool unlocked = _isLevelUnlocked(store, i);
      if (unlocked && store.starsFor(i) == 0) {
        chosen = i;
        break;
      }
      chosen = i;
    }
    _level = chosen;
  }

  bool _isLevelUnlocked(ProfileStore store, int level) =>
      level == 1 || store.starsFor(level - 1) >= 1;

  Future<void> _openSession(int session, bool isCheck) async {
    await Navigator.of(context).push(
      SoftRoute<void>(
        builder: (BuildContext context) => ArcadeSprintScreen(
          world: widget.world,
          level: _level,
          session: session,
          isCheck: isCheck,
        ),
      ),
    );
    // Результат мог изменить прогресс — обновляем карту.
    if (mounted) {
      setState(() {});
    }
  }

  Future<void> _openDialog() async {
    // Контент теперь асинхронный (этап 2 A3-07): читаем перед навигацией.
    final VillageContent content = await ref.read(villageContentProvider.future);
    if (!mounted) return;
    final VillageDialogQuest quest = content.quests
        .firstWhere((VillageDialogQuest q) => q.level == _level);
    await Navigator.of(context).push(
      SoftRoute<void>(
        builder: (BuildContext context) => DialogQuestScreen(quest: quest),
      ),
    );
    // Прогресс мог измениться — обновляем карту уровня.
    if (mounted) {
      setState(() {});
    }
  }

  /// Письменное воспоминание (п. 223 ТЗ): вписать перевод по памяти.
  Future<void> _openRecall() async {
    await Navigator.of(context).push(
      SoftRoute<void>(
        builder: (BuildContext context) =>
            RecallTrainingScreen(world: widget.world, level: _level),
      ),
    );
    if (mounted) {
      setState(() {});
    }
  }

  Future<void> _openSniper() async {
    await Navigator.of(context).push(
      SoftRoute<void>(
        builder: (BuildContext context) =>
            SniperScreen(world: widget.world, level: _level),
      ),
    );
    if (mounted) {
      setState(() {});
    }
  }

  Future<void> _openShadow() async {
    await Navigator.of(context).push(
      SoftRoute<void>(
        builder: (BuildContext context) =>
            ShadowScreen(world: widget.world, level: _level),
      ),
    );
    if (mounted) {
      setState(() {});
    }
  }

  Future<void> _openWordEater() async {
    await Navigator.of(context).push(
      SoftRoute<void>(
        builder: (BuildContext context) =>
            WordEaterScreen(world: widget.world, level: _level),
      ),
    );
    if (mounted) {
      setState(() {});
    }
  }

  Future<void> _openRaid() async {
    await Navigator.of(context).push(
      SoftRoute<void>(
        builder: (BuildContext context) =>
            RaidScreen(world: widget.world, level: _level),
      ),
    );
    if (mounted) {
      setState(() {});
    }
  }

  Future<void> _openErrorReview() async {
    await Navigator.of(context).push(
      SoftRoute<void>(
        builder: (BuildContext context) =>
            ErrorReviewScreen(world: widget.world),
      ),
    );
    // Тренировка могла исправить ошибки — перечитываем список и карту.
    ref.invalidate(errorReviewItemsProvider);
    if (mounted) {
      setState(() {});
    }
  }

  @override
  Widget build(BuildContext context) {
    final ProfileStore store = ref.watch(profileStoreProvider);
    final TextTheme textTheme = Theme.of(context).textTheme;

    final int sessionsDone = store.sessionsDoneFor(_level);
    final int stars = store.starsFor(_level);

    final int errorCount =
        ref.watch(errorReviewItemsProvider).valueOrNull?.length ?? 0;

    // Контент Деревни теперь асинхронный (этап 2 A3-07): карточка диалога
    // берёт сцену и награду из провайдера; до загрузки — без сцены.
    final VillageContent? content =
        ref.watch(villageContentProvider).valueOrNull;
    VillageDialogQuest? dialogQuest;
    for (final VillageDialogQuest q
        in content?.quests ?? const <VillageDialogQuest>[]) {
      if (q.level == _level) {
        dialogQuest = q;
        break;
      }
    }

    return Scaffold(
      appBar: AppBar(
        title: Text(
          '${widget.world.title} · ${widget.world.cefrLabel}',
          style: textTheme.titleMedium,
        ),
        centerTitle: true,
      ),
      body: SafeArea(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
              child: Row(
                children: [
                  Text('Уровень $_level', style: textTheme.titleLarge),
                  const Spacer(),
                  for (int i = 1; i <= 3; i++)
                    Icon(
                      i <= stars ? Icons.star : Icons.star_border,
                      color: Colors.amberAccent,
                      size: 24,
                    ),
                ],
              ),
            ),
            // Выбор уровня: линейное открытие. Wrap, чтобы чипы
            // не переполняли узкий экран.
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  for (int i = 1; i <= 3; i++)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 0),
                      child: ChoiceChip(
                        label: Text(
                          _isLevelUnlocked(store, i)
                              ? 'Уровень $i'
                              : 'Уровень $i 🔒',
                        ),
                        selected: _level == i,
                        onSelected: (bool selected) {
                          if (_isLevelUnlocked(store, i)) {
                            setState(() => _level = i);
                          } else {
                            ScaffoldMessenger.of(context).showSnackBar(
                              const SnackBar(
                                content: Text(
                                    'Сначала пройди предыдущий уровень: нужен финальный чек.'),
                              ),
                            );
                          }
                        },
                      ),
                    ),
                ],
              ),
            ),
            Expanded(
              child: ListView(
                padding: const EdgeInsets.all(16),
                children: [
                  for (int session = 1; session <= 3; session++)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 12),
                      child: _NodeCard(
                        icon: sessionsDone >= session
                            ? Icons.check_circle
                            : (sessionsDone == session - 1
                                ? Icons.play_circle_fill
                                : Icons.lock_outline),
                        title: 'Сессия $session',
                        subtitle: '5 новых слов · ~5 минут',
                        done: sessionsDone >= session,
                        locked: sessionsDone < session - 1,
                        onTap: sessionsDone >= session - 1
                            ? () => _openSession(session, false)
                            : null,
                      ),
                    ),
                  _NodeCard(
                    icon: stars >= 1
                        ? Icons.emoji_events
                        : (sessionsDone >= 3
                            ? Icons.local_fire_department
                            : Icons.lock_outline),
                    title: 'Финальный чек',
                    subtitle: sessionsDone >= 3
                        ? 'Мини-босс: 10 слов · сложнее и быстрее'
                        : 'Откроется после трёх сессий',
                    done: stars >= 1,
                    locked: sessionsDone < 3,
                    onTap: sessionsDone >= 3
                        ? () => _openSession(4, true)
                        : null,
                  ),
                  _NodeCard(
                    icon: store.isDialogDone(_level)
                        ? Icons.check_circle
                        : (sessionsDone >= 1
                            ? Icons.record_voice_over
                            : Icons.lock_outline),
                    title: dialogQuest == null
                        ? 'Диалог'
                        : 'Диалог: ${dialogQuest.scene}',
                    subtitle: sessionsDone >= 1
                        ? (store.isDialogDone(_level)
                            ? 'Повторить разговор (без награды)'
                            : 'Выбери верные реплики · +${dialogQuest?.coins ?? 0} монет')
                        : 'Откроется после первой сессии',
                    done: store.isDialogDone(_level),
                    locked: sessionsDone < 1,
                    onTap: sessionsDone >= 1 ? _openDialog : null,
                  ),
                  // Тренировочные механики: доступны всегда, они
                  // закрепляют слова без продвижения по сессиям.
                  _NodeCard(
                    icon: Icons.edit_note,
                    title: 'Вспомни слово',
                    subtitle: 'Впиши перевод по памяти · 5 слов',
                    done: false,
                    locked: false,
                    onTap: _openRecall,
                  ),
                  _NodeCard(
                    icon: Icons.gps_fixed,
                    title: 'Снайпер',
                    subtitle: 'Попади в верный перевод из движущихся мишеней · 10 раундов',
                    done: false,
                    locked: false,
                    onTap: _openSniper,
                  ),
                  _NodeCard(
                    icon: store.shadowOn
                        ? Icons.dark_mode
                        : Icons.dark_mode_outlined,
                    title: 'Тень страха',
                    subtitle: store.shadowOn
                        ? 'Отгони тень верными ответами · 12 вопросов'
                        : 'Выключено · включи на экране игры',
                    done: false,
                    locked: !store.shadowOn,
                    onTap: store.shadowOn ? _openShadow : null,
                  ),
                  _NodeCard(
                    icon: Icons.pets,
                    title: 'Словоед',
                    subtitle: 'Накорми Словоеда верным переводом · 3 жизни',
                    done: false,
                    locked: false,
                    onTap: _openWordEater,
                  ),
                  _NodeCard(
                    icon: Icons.inventory_2,
                    title: 'Подземелье',
                    subtitle: 'Одолей врагов и собирай лут · 8 комнат + босс из редких слов',
                    done: false,
                    locked: false,
                    onTap: _openRaid,
                  ),
                  // Тренировка по ошибкам: слова с последней неверной
                  // попыткой из истории попыток (INC-051). Всегда
                  // доступна — как остальные тренировочные механики.
                  _NodeCard(
                    icon: errorCount > 0
                        ? Icons.error_outline
                        : Icons.verified,
                    title: 'Повторение ошибок',
                    subtitle: errorCount > 0
                        ? 'Ошибок: $errorCount · тренируйся и исправляй'
                        : 'Ошибок нет — так держать!',
                    done: false,
                    locked: false,
                    onTap: _openErrorReview,
                  ),
                  if (stars >= 1)
                    Padding(
                      padding: const EdgeInsets.only(top: 8),
                      child: Center(
                        child: Text(
                          'Уровень $_level пройден — портал пульсирует сильнее!',
                          style: textTheme.bodySmall
                              ?.copyWith(color: AppTheme.portalTeal),
                        ),
                      ),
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

class _NodeCard extends StatelessWidget {
  const _NodeCard({
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.done,
    required this.locked,
    required this.onTap,
  });

  final IconData icon;
  final String title;
  final String subtitle;
  final bool done;
  final bool locked;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final Color accent = done
        ? AppTheme.portalTeal
        : (locked ? Colors.white38 : AppTheme.portalPurple);

    return Card(
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(20),
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Row(
            children: [
              Icon(icon, color: accent, size: 32),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      style: Theme.of(context).textTheme.titleMedium?.copyWith(
                            fontWeight: FontWeight.bold,
                            color: locked ? Colors.white54 : Colors.white,
                          ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      subtitle,
                      style: Theme.of(context)
                          .textTheme
                          .bodySmall
                          ?.copyWith(color: Colors.white70),
                    ),
                  ],
                ),
              ),
              if (!locked && !done)
                Icon(Icons.chevron_right, color: accent),
            ],
          ),
        ),
      ),
    );
  }
}
