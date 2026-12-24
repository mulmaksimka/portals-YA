// Подключение адаптера игрового ядра к Riverpod (Файл № 37).
//
// Провайдер переиспользует уже существующие экземпляры репозитория и
// координатора: второй ProfileStore, Hive Box и репозиторий не
// создаются.
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'game_progress_facade.dart';

import 'game_providers.dart';

final gameProgressFacadeProvider =
    Provider<GameProgressFacade>((ref) {
  return GameProgressFacade(
    repository: ref.watch(
      gameProgressRepositoryProvider,
    ),
    coordinator: ref.watch(
      gameSessionCoordinatorProvider,
    ),
  );
});
