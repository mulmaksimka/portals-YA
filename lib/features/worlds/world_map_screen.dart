import 'package:flutter/material.dart';

import 'world_info.dart';

/// Главный экран — карта порталов.
/// Пока это первый набросок: список миров, открыт только A1.
class WorldMapScreen extends StatelessWidget {
  const WorldMapScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Порталы')),
      body: SafeArea(
        child: ListView.builder(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
          itemCount: worlds.length,
          itemBuilder: (BuildContext context, int index) {
            final WorldInfo world = worlds[index];
            return _WorldCard(world: world);
          },
        ),
      ),
    );
  }
}

class _WorldCard extends StatelessWidget {
  const _WorldCard({required this.world});

  final WorldInfo world;

  @override
  Widget build(BuildContext context) {
    final TextTheme textTheme = Theme.of(context).textTheme;

    return Padding(
      padding: const EdgeInsets.only(bottom: 16),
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
              padding: const EdgeInsets.all(20),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Icon(world.icon, color: Colors.white, size: 32),
                      const Spacer(),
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
                      if (world.isLocked) ...[
                        const SizedBox(width: 8),
                        const Icon(Icons.lock_outline, color: Colors.white70),
                      ],
                    ],
                  ),
                  const SizedBox(height: 12),
                  Text(
                    world.title,
                    style: textTheme.titleLarge?.copyWith(
                      color: Colors.white,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    world.subtitle,
                    style: textTheme.bodyMedium
                        ?.copyWith(color: Colors.white.withValues(alpha: 0.85)),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  void _onTap(BuildContext context) {
    final SnackBar snackBar = world.isLocked
        ? const SnackBar(
            content: Text('Этот мир ещё строится. Открывайте его позже!'),
          )
        : const SnackBar(
            content: Text('Уровни Деревни новичков появятся на следующем шаге'),
          );

    ScaffoldMessenger.of(context).showSnackBar(snackBar);
  }
}
