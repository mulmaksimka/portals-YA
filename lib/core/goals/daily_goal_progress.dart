// Состояние цели (INC-055, пакет «№53–56»).

import 'daily_goal.dart';

class DailyGoalProgress {
  DailyGoalProgress({
    required this.goal,
    required this.current,
  }) {
    if (current < 0) {
      throw ArgumentError.value(current, 'current');
    }
  }

  final DailyGoal goal;
  final int current;

  int get remaining => (goal.target - current).clamp(0, goal.target).toInt();

  bool get isCompleted => current >= goal.target;

  double get ratio {
    if (goal.target == 0) {
      return 1;
    }

    return (current / goal.target).clamp(0.0, 1.0).toDouble();
  }
}
