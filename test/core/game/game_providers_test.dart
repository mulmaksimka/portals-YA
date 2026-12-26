// Тесты Riverpod-провайдеров (файл №30 патча второго асистента).
//
// Адаптация под проект: package:portals, xp-имена; hive-импорт
// profile_store.dart не нужен — провайдеры создают HiveProfileStore.

import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:portals/core/game/game_providers.dart';
import 'package:portals/core/game/game_session_coordinator.dart';
import 'package:portals/core/storage/profile_store.dart';

void main() {
  late Directory directory;
  late Box<dynamic> box;
  late ProviderContainer container;

  setUp(() async {
    directory = await Directory.systemTemp.createTemp(
      'portals_game_providers_',
    );

    box = await Hive.openBox<dynamic>(
      'game_providers_test',
      path: directory.path,
    );

    container = ProviderContainer(
      overrides: [
        profileBoxProvider.overrideWithValue(box),
        lessonCompletionPolicyProvider.overrideWithValue(
          LessonCompletionPolicy(
            minimumCorrectPercent: 80,
            xpReward: 25,
            coinsReward: 10,
          ),
        ),
      ],
    );
  });

  tearDown(() async {
    container.dispose();

    if (box.isOpen) {
      await box.close();
    }

    if (await directory.exists()) {
      await directory.delete(recursive: true);
    }
  });

  test('использует один экземпляр репозитория в контейнере', () {
    final first = container.read(gameProgressRepositoryProvider);
    final second = container.read(gameProgressRepositoryProvider);

    expect(identical(first, second), isTrue);
  });

  test('профильный провайдер един: экземпляр переиспользуется (A3-11)', () {
    // После аудита A3-11 профильный провайдер один на приложение:
    // его читают и экраны (core/storage), и игровое ядро (этот файл).
    final first = container.read(profileStoreProvider);
    final second = container.read(profileStoreProvider);

    expect(identical(first, second), isTrue);
    expect(first, isA<HiveProfileStore>());
  });

  test('создаёт координатор с внедрёнными зависимостями', () {
    final coordinator =
        container.read(gameSessionCoordinatorProvider);

    expect(coordinator, isA<GameSessionCoordinator>());
  });

  test('загружает начальный снимок из Hive', () async {
    final snapshot = await container.read(gameProgressProvider.future);

    expect(snapshot.xp, 0);
    expect(snapshot.coins, 0);
    expect(snapshot.completedLessonIds, isEmpty);
  });

  test('после записи провайдер можно перечитать', () async {
    final repository =
        container.read(gameProgressRepositoryProvider);

    // Без at: провайдеры используют реальные часы, как и в приложении.
    // Фиксированная дата из прошлого сломала бы ежедневную цель:
    // репозиторий считает её откатом системных часов.
    await repository.completeLesson(
      lessonId: 'lesson_001',
      xpReward: 25,
      coinsReward: 10,
    );

    container.invalidate(gameProgressProvider);

    final snapshot = await container.read(gameProgressProvider.future);

    expect(snapshot.xp, 25);
    expect(snapshot.coins, 10);
    expect(snapshot.completedLessonIds, contains('lesson_001'));
  });

  test('без override Box провайдер сообщает об ошибке настройки', () {
    final unconfigured = ProviderContainer();
    addTearDown(unconfigured.dispose);

    expect(
      () => unconfigured.read(profileBoxProvider),
      throwsStateError,
    );
  });
}
