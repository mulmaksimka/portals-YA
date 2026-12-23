import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/storage/profile_store.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/ui/soft_route.dart';
import '../../worlds/world_map_screen.dart';

/// Экран результата: показывает вычисленный уровень,
/// сохраняет его и открывает путь на карту миров.
class PlacementResultScreen extends ConsumerStatefulWidget {
  const PlacementResultScreen({super.key, required this.level});

  final String level;

  @override
  ConsumerState<PlacementResultScreen> createState() =>
      _PlacementResultScreenState();
}

class _PlacementResultScreenState extends ConsumerState<PlacementResultScreen> {
  @override
  void initState() {
    super.initState();
    // Сохраняем уровень, как только экран показан.
    Future<void>.microtask(() {
      ref.read(profileStoreProvider).savePlacement(widget.level);
    });
  }

  String get _description {
    switch (widget.level) {
      case 'A1':
        return 'Совсем начинающий путник. Деревня новичков встретит тебя как родную.';
      case 'A2':
        return 'Базовый путник. Многие двери уже открыты — начнём с города и причала.';
      case 'B1':
        return 'Уверенный путник. Тебе по силам Неоновый рубеж и Дороги пустоши.';
      case 'B2':
        return 'Опытный путник. Впереди особняки, руины и звёздные корабли.';
      case 'C1':
        return 'Мастер порталов. Даже Ночной экспресс не устоит перед тобой.';
      default:
        return 'Путник с неизвестной судьбой. Портал выберет дорогу сам.';
    }
  }

  @override
  Widget build(BuildContext context) {
    final TextTheme textTheme = Theme.of(context).textTheme;

    return Scaffold(
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            children: [
              const Spacer(),
              TweenAnimationBuilder<double>(
                tween: Tween<double>(begin: 0, end: 1),
                duration: const Duration(milliseconds: 700),
                curve: Curves.easeOutBack,
                builder: (BuildContext context, double value, Widget? child) {
                  return Transform.scale(scale: value, child: child);
                },
                child: Container(
                  width: 120,
                  height: 120,
                  decoration: BoxDecoration(
                    gradient: const LinearGradient(
                      colors: [AppTheme.portalPurple, AppTheme.portalTeal],
                      begin: Alignment.topLeft,
                      end: Alignment.bottomRight,
                    ),
                    shape: BoxShape.circle,
                    boxShadow: [
                      BoxShadow(
                        color: AppTheme.portalPurple.withValues(alpha: 0.45),
                        blurRadius: 48,
                        spreadRadius: 8,
                      ),
                    ],
                  ),
                  child: const Icon(Icons.door_sliding, color: Colors.white, size: 48),
                ),
              ),
              const SizedBox(height: 28),
              Text('Портал открывается!', style: textTheme.headlineSmall?.copyWith(color: Colors.white)),
              const SizedBox(height: 12),
              Text(
                'Твой уровень — ${widget.level}',
                style: textTheme.headlineMedium?.copyWith(
                  color: AppTheme.portalTeal,
                  fontWeight: FontWeight.bold,
                ),
              ),
              const SizedBox(height: 12),
              Text(
                _description,
                textAlign: TextAlign.center,
                style: textTheme.bodyLarge?.copyWith(color: Colors.white70),
              ),
              const Spacer(),
              SizedBox(
                width: double.infinity,
                child: FilledButton(
                  onPressed: () {
                    Navigator.of(context).pushReplacement(
                      SoftRoute<void>(
                        builder: (BuildContext context) => const WorldMapScreen(),
                      ),
                    );
                  },
                  child: const Text('Открыть карту порталов'),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
