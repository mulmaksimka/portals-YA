// Модель сложности (INC-053, пакет «№53–56»).
//
// Внутренние уровни сложности упражнений, а не уровни владения
// CEFR. При сохранении данных в будущем не использовать enum.index
// как постоянный идентификатор без утверждения формата схемы.

enum LearningDifficulty {
  foundation,
  elementary,
  intermediate,
  advanced,
  expert,
}

extension LearningDifficultyExtension on LearningDifficulty {
  int get level => index + 1;

  bool get isMinimum => this == LearningDifficulty.foundation;

  bool get isMaximum => this == LearningDifficulty.expert;

  LearningDifficulty increase() {
    if (isMaximum) {
      return this;
    }

    return LearningDifficulty.values[index + 1];
  }

  LearningDifficulty decrease() {
    if (isMinimum) {
      return this;
    }

    return LearningDifficulty.values[index - 1];
  }
}
