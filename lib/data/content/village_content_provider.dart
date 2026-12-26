/// Провайдер контента Деревни (audit A3-07, этап 2).
///
/// Загружает и валидирует контент один раз и кэширует результат
/// на время жизни контейнера провайдеров. После правки JSON
/// (CONTENT_GUIDE.md) экраны перечитывают контент через
/// ref.invalidate(villageContentProvider) — без перезапуска приложения.
library;

import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'content_repository.dart';

/// Типы контента доступны из провайдера — экранам этапа 2 не нужны
/// дополнительные импорты литеральных файлов.
export 'content_repository.dart' show VillageContent;
export 'village_models.dart'
    show DialogReply, DialogStep, VillageDialogQuest, SprintWord,
        VillageLevelWords, WordSense, wordIdFor;

/// Асинхронный контент Деревни: словарь уровней, темы и диалоговые квесты.
///
/// RootBundle читает локальный ассет, ошибки маловероятны; при сбое
/// валидации экраны получают AsyncError и показывают читаемую
/// поверхность ошибки (INC-058).
final villageContentProvider = FutureProvider<VillageContent>(
  (ref) => loadVillageContent(),
);
