// Провайдеры игрового ядра (файл №29 патча второго асистента).
//
// Адаптация под проект: package:portals, HiveProfileStore вместо
// ProfileStore(box), xp-имена.
//
// Дают приложению один общий экземпляр репозитория и координатора,
// чтобы разные экраны не создавали независимые очереди записи в Hive.
//
// Подключение в composition root: Hive должен быть инициализирован,
// а Box — открыт до создания корневого виджета. profileBoxProvider
// переопределяется в ProviderScope.overrides тем же Box, который
// использует ProfileStore. Продуктовую политику (порог и награды)
// тоже нужно переопределить — дефолтов в этом файле намеренно нет.
//
// FutureProvider не подписывается на внешние изменения Hive: после
// записи через координатор экран должен инвалидировать или обновить
// gameProgressProvider явно. Для реактивного потока понадобится
// отдельный механизм уведомлений репозитория.

import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:hive/hive.dart';

import '../storage/hive_profile_store.dart';

import '../storage/profile_store.dart';

import 'game_progress_repository.dart';

import 'game_progress_snapshot.dart';

import 'game_session_coordinator.dart';

/// Подменяется в composition root приложения.
///
/// После открытия профиля передайте сюда тот же Box,
/// который использует ProfileStore.
final profileBoxProvider = Provider<Box<dynamic>>((ref) {
  throw StateError(
    'profileBoxProvider не настроен. '
    'Передайте открытый Hive Box через ProviderScope.overrides.',
  );
});

/// Единый ProfileStore для игрового ядра.
final profileStoreProvider = Provider<ProfileStore>((ref) {
  return HiveProfileStore(ref.watch(profileBoxProvider));
});

/// Один репозиторий на контейнер Riverpod.
///
/// Не создавайте этот репозиторий вручную на каждом экране:
/// сериализация изменений действует только внутри одного экземпляра.
final gameProgressRepositoryProvider =
    Provider<GameProgressRepository>((ref) {
  return GameProgressRepository(
    ref.watch(profileStoreProvider),
  );
});

/// Политика прохождения задаётся приложением.
///
/// Здесь намеренно нет продуктовых значений по умолчанию:
/// порог и размеры наград должны быть утверждены в конфигурации игры.
final lessonCompletionPolicyProvider =
    Provider<LessonCompletionPolicy>((ref) {
  throw StateError(
    'lessonCompletionPolicyProvider не настроен. '
    'Задайте продуктовую политику через ProviderScope.overrides.',
  );
});

final gameSessionCoordinatorProvider =
    Provider<GameSessionCoordinator>((ref) {
  return GameSessionCoordinator(
    repository: ref.watch(gameProgressRepositoryProvider),
    policy: ref.watch(lessonCompletionPolicyProvider),
  );
});

/// Текущее состояние прогресса.
///
/// FutureProvider не подписывается на внешние изменения Hive.
/// После записи через use case экран следует инвалидировать или
/// обновить явно. Для реактивного потока понадобится отдельный
/// механизм уведомлений репозитория.
final gameProgressProvider =
    FutureProvider<GameProgressSnapshot>((ref) {
  return ref.watch(gameProgressRepositoryProvider).load();
});
