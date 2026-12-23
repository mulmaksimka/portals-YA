import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/storage/profile_store.dart';
import '../../core/theme/app_theme.dart';
import '../../core/ui/soft_route.dart';
import '../../core/version.dart';
import '../worlds/world_map_screen.dart';
import 'onboarding_intro_screen.dart';

/// Стартовая заставка: короткая сцена с названием игры, затем переход
/// на портал-квест (если тест ещё не пройден) или на карту миров.
class SplashScreen extends ConsumerStatefulWidget {
  const SplashScreen({super.key});

  @override
  ConsumerState<SplashScreen> createState() => _SplashScreenState();
}

class _SplashScreenState extends ConsumerState<SplashScreen> {
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    _timer = Timer(const Duration(seconds: 2), _goToNextScreen);
  }

  @override
  void dispose() {
    // Отменяем таймер при уходе с экрана: без этого в тестах висят
    // «незавершённые таймеры», а в приложении — лишние будильники.
    _timer?.cancel();
    super.dispose();
  }

  void _goToNextScreen() {
    if (!mounted) return;
    final bool done = ref.read(profileStoreProvider).placementDone;

    Navigator.of(context).pushReplacement(
      SoftRoute<void>(
        builder: (BuildContext context) =>
            done ? const WorldMapScreen() : const OnboardingIntroScreen(),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Center(
        child: TweenAnimationBuilder<double>(
          tween: Tween<double>(begin: 0, end: 1),
          duration: const Duration(milliseconds: 800),
          curve: Curves.easeOut,
          builder: (BuildContext context, double value, Widget? child) {
            return Opacity(
              opacity: value,
              child: Transform.scale(scale: 0.9 + 0.1 * value, child: child),
            );
          },
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Container(
                width: 110,
                height: 110,
                decoration: const BoxDecoration(
                  gradient: LinearGradient(
                    colors: [AppTheme.portalPurple, AppTheme.portalTeal],
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                  ),
                  shape: BoxShape.circle,
                ),
                child: const Icon(Icons.auto_awesome, color: Colors.white, size: 44),
              ),
              const SizedBox(height: 24),
              Text(
                'Portals',
                style: Theme.of(context).textTheme.headlineMedium?.copyWith(
                      color: Colors.white,
                      fontWeight: FontWeight.bold,
                      letterSpacing: 2,
                    ),
              ),
              const SizedBox(height: 8),
              Text(
                'Учи английский, шагая по мирам',
                style: Theme.of(context)
                    .textTheme
                    .bodyMedium
                    ?.copyWith(color: Colors.white70),
              ),
              const SizedBox(height: 16),
              Text(
                'v$appVersion',
                style: Theme.of(context)
                    .textTheme
                    .bodySmall
                    ?.copyWith(color: Colors.white38),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
