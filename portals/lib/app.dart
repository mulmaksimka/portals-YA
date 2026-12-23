import 'package:flutter/material.dart';

import 'core/theme/app_theme.dart';
import 'features/onboarding/splash_screen.dart';

/// Корневой виджет приложения.
class PortalsApp extends StatelessWidget {
  const PortalsApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Portals',
      debugShowCheckedModeBanner: false,
      theme: AppTheme.dark(),
      darkTheme: AppTheme.dark(),
      home: const SplashScreen(),
    );
  }
}
