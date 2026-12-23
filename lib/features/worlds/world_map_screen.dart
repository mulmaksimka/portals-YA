import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../onboarding/placement/placement_test_screen.dart';
import '../../core/sound/sound_service.dart';
import '../../core/storage/profile_store.dart';
import '../../core/ui/soft_route.dart';
import 'village/village_level_screen.dart';
import 'world_info.dart';

/// Главный экран — карта порталов.
/// Карточки миров выплывают по очереди, портал-иконка пульсирует,
/// запертые миры ждут своей очереди.
class WorldMapScreen extends ConsumerWidget {
  const WorldMapScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Порталы'),
        actions: [
          const _SoundToggle(),
          IconButton(
            icon: const Icon(Icons.restart_alt),
            tooltip: 'Перепройти тест уровня',
            onPressed: () {
              Navigator.of(context).pushReplacement(
                SoftRoute<void>(
                  builder: (BuildContext context) => const PlacementTestScreen(),
                ),
              );
            },
          ),
        ],
      ),
      body: SafeArea(
        child: ListView.builder(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
          itemCount: worlds.length,
          itemBuilder: (BuildContext context, int index) {
            return _WorldCard(world: worlds[index], index: index);
          },
        ),
      ),
    );
  }
}

class _WorldCard extends StatefulWidget {
  const _WorldCard({required this.world, required this.index});

  final WorldInfo world;
  final int index;

  @override
  State<_WorldCard> createState() => _WorldCardState();
}

class _WorldCardState extends State<_WorldCard>
    with SingleTickerProviderStateMixin {
  late final AnimationController _pulseController = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1800),
  )..repeat(reverse: true);

  @override
  void dispose() {
    _pulseController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final WorldInfo world = widget.world;
    final TextTheme textTheme = Theme.of(context).textTheme;

    return Padding(
      padding: const EdgeInsets.only(bottom: 16),
      child: TweenAnimationBuilder<double>(
        tween: Tween<double>(begin: 0, end: 1),
        duration: Duration(milliseconds: 450 + widget.index * 60),
        curve: Curves.easeOut,
        builder: (BuildContext context, double value, Widget? child) {
          return Opacity(
            opacity: value,
            child: Transform.translate(
              offset: Offset(0, 16 * (1 - value)),
              child: child,
            ),
          );
        },
        child: Card(
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: () => _onTap(context),
            child: DecoratedBox(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  colors: world.colors,
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                ),
              ),
              child: Padding(
                padding: const EdgeInsets.all(18),
                child: Row(
                  children: [
                    AnimatedBuilder(
                      animation: _pulseController,
                      builder: (BuildContext context, Widget? child) {
                        return Transform.scale(
                          scale: 1 + 0.06 * _pulseController.value,
                          child: child,
                        );
                      },
                      child: Container(
                        width: 54,
                        height: 54,
                        decoration: BoxDecoration(
                          gradient: const LinearGradient(
                            colors: [Colors.white38, Colors.white12],
                            begin: Alignment.topLeft,
                            end: Alignment.bottomRight,
                          ),
                          shape: BoxShape.circle,
                          border: Border.all(color: Colors.white54),
                        ),
                        child: Icon(world.icon, color: Colors.white, size: 26),
                      ),
                    ),
                    const SizedBox(width: 14),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            world.title,
                            style: textTheme.titleMedium?.copyWith(
                              color: Colors.white,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            '${world.genre} · ${world.subtitle}',
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: textTheme.bodySmall
                                ?.copyWith(color: Colors.white.withValues(alpha: 0.85)),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 8),
                    Column(
                      children: [
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 10,
                            vertical: 4,
                          ),
                          decoration: BoxDecoration(
                            color: Colors.black.withValues(alpha: 0.25),
                            borderRadius: BorderRadius.circular(999),
                          ),
                          child: Text(
                            world.cefrLabel,
                            style: textTheme.labelMedium?.copyWith(
                              color: Colors.white,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                        if (world.isLocked)
                          const Padding(
                            padding: EdgeInsets.only(top: 6),
                            child: Icon(Icons.lock_outline,
                                color: Colors.white70, size: 20),
                          ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  void _onTap(BuildContext context) {
    if (widget.world.isLocked) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Этот мир ещё строится. Открывайте его позже!'),
        ),
      );
      return;
    }

    // Пока открыт только мир Деревни новичков — остальные
    // на следующих шагах.
    if (widget.world.id == 'village') {
      Navigator.of(context).push(
        SoftRoute<void>(
          builder: (BuildContext context) =>
              VillageLevelScreen(world: widget.world),
        ),
      );
      return;
    }

    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('Этот мир ещё строится. Открывайте его позже!')),
    );
  }
}

/// Кнопка включения/выключения звука в шапке карты миров.
class _SoundToggle extends ConsumerStatefulWidget {
  const _SoundToggle();

  @override
  ConsumerState<_SoundToggle> createState() => _SoundToggleState();
}

class _SoundToggleState extends ConsumerState<_SoundToggle> {
  late bool _on;

  @override
  void initState() {
    super.initState();
    _on = ref.read(profileStoreProvider).soundOn;
  }

  Future<void> _toggle() async {
    final bool newValue = !_on;
    setState(() => _on = newValue);
    await ref.read(profileStoreProvider).setSoundOn(newValue);
    if (newValue) {
      // Подтверждаем включение коротким щелчком.
      await ref.read(soundServiceProvider).play(SoundEffect.click);
    }
  }

  @override
  Widget build(BuildContext context) {
    return IconButton(
      icon: Icon(_on ? Icons.volume_up : Icons.volume_off),
      tooltip: _on ? 'Выключить звук' : 'Включить звук',
      onPressed: _toggle,
    );
  }
}
