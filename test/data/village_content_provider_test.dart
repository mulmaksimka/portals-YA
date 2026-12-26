import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:portals/data/content/village_content_provider.dart';

/// Тесты провайдера контента Деревни (audit A3-07, этап 2).
///
/// Провайдер — единственный асинхронный источник контента для экранов:
/// кэш на время жизни контейнера и перезагрузка через invalidate.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('провайдер кэширует VillageContent до invalidate', () async {
    final ProviderContainer container = ProviderContainer();
    addTearDown(container.dispose);

    final VillageContent first =
        await container.read(villageContentProvider.future);
    final VillageContent second =
        await container.read(villageContentProvider.future);

    expect(identical(first, second), isTrue);
    expect(first.levels.map((l) => l.level), <int>[1, 2, 3]);
    expect(first.quests.map((q) => q.level), <int>[1, 2, 3]);
  });

  test('invalidate перезагружает контент новым инстансом', () async {
    final ProviderContainer container = ProviderContainer();
    addTearDown(container.dispose);

    final VillageContent first =
        await container.read(villageContentProvider.future);
    container.invalidate(villageContentProvider);
    final VillageContent second =
        await container.read(villageContentProvider.future);

    expect(identical(first, second), isFalse);
    expect(second.levels.length, first.levels.length);
  });
}
