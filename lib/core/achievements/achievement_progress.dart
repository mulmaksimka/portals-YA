// Состояние достижения (INC-056, пакет «№53–56»).

import 'achievement_definition.dart';

class AchievementProgress {
  const AchievementProgress({
    required this.definition,
    required this.currentValue,
  });

  final AchievementDefinition definition;
  final int currentValue;

  bool get isCompleted => currentValue >= definition.threshold;

  double get ratio {
    if (definition.threshold == 0) {
      return 1;
    }

    return (currentValue / definition.threshold)
        .clamp(0.0, 1.0)
        .toDouble();
  }

  int get remaining =>
      (definition.threshold - currentValue)
          .clamp(0, definition.threshold)
          .toInt();
}
