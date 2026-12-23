import 'package:flutter/material.dart';

import '../../core/theme/app_theme.dart';
import '../../core/ui/soft_route.dart';
import 'placement/placement_test_screen.dart';

/// Вступительная сцена онбординга: Хранитель порталов
/// приглашает пройти короткий портал-квест.
class OnboardingIntroScreen extends StatelessWidget {
  const OnboardingIntroScreen({super.key});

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
                duration: const Duration(milliseconds: 800),
                curve: Curves.easeOutBack,
                builder: (BuildContext context, double value, Widget? child) {
                  return Transform.scale(scale: value, child: child);
                },
                child: Container(
                  width: 104,
                  height: 104,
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
              ),
              const SizedBox(height: 24),
              Text(
                'Хранитель порталов',
                style: textTheme.headlineSmall?.copyWith(
                  color: Colors.white,
                  fontWeight: FontWeight.bold,
                ),
              ),
              const SizedBox(height: 16),
              Text(
                'Приветствую, путник! Перед тобой — врата между мирами. '
                'Каждый портал ведёт в мир со своим характером: где-то неон и '
                'скорость, где-то тени и шёпот, где-то долгий поезд и хитрые вопросы.',
                textAlign: TextAlign.center,
                style: textTheme.bodyLarge?.copyWith(color: Colors.white70),
              ),
              const SizedBox(height: 16),
              Text(
                'Но сначала я должен понять, какая дверь тебе по силам. '
                'Пройди короткий портал-квест: 12 вопросов, 5–7 минут. '
                'Верные ответы подряд вспыхивают ярче — портал поднимается выше. '
                'Ошибка чуть гасит его свет. В конце откроется твой уровень.',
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
                        builder: (BuildContext context) => const PlacementTestScreen(),
                      ),
                    );
                  },
                  child: const Text('Войти в портал'),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
