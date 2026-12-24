import 'package:flutter_test/flutter_test.dart';
import 'package:portals/core/game/player_progression.dart';
import 'package:portals/core/storage/in_memory_profile_store.dart';

void main() {
  late InMemoryProfileStore profileStore;
  late PlayerProgression progression;

  setUp(() {
    profileStore = InMemoryProfileStore();
    progression = PlayerProgression(profileStore);
  });

  test('уровень 1 начинается с нулевого опыта', () {
    expect(progression.current.level, 1);
    expect(progression.current.progress, 0);
  });

  test('уровень повышается на установленном пороге', () async {
    await profileStore.addXp(99);
    expect(progression.current.level, 1);

    await profileStore.addXp(1);
    expect(progression.current.level, 2);
  });

  test('прогресс ограничен диапазоном от 0 до 1', () async {
    // 150 XP: второй уровень начинается со 100, третий с 250 —
    // прогресс внутри уровня 50/150 = 1/3 (исправление №15 из №18).
    await profileStore.addXp(150);

    expect(progression.current.level, 2);
    expect(progression.current.progress, closeTo(1 / 3, 0.001));
  });

  test('максимальный уровень сохраняет опыт сверх порога', () async {
    await profileStore.addXp(5000);

    expect(progression.current.level, PlayerProgression.maxLevel);
    expect(progression.current.isMaxLevel, isTrue);
    expect(progression.current.experienceForNextLevel, 0);
  });

  test('проверяет повышение уровня до начисления награды', () async {
    await profileStore.addXp(90);

    expect(progression.willLevelUp(9), isFalse);
    expect(progression.willLevelUp(10), isTrue);
  });

  test('не принимает отрицательное дополнительное значение опыта', () {
    expect(
      () => progression.willLevelUp(-1),
      throwsArgumentError,
    );
  });
}
