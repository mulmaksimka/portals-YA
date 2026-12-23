import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive_flutter/hive_flutter.dart';

import 'package:portals/app.dart';
import 'package:portals/core/storage/profile_store.dart';

/// Фейковое хранилище профиля в памяти.
///
/// Оно заменяет настоящий Hive в виджет-тестах: внутри testWidgets
/// реальный файловый ввод-вывод не выполняется (тестовая зона
/// «замораживает» асинхронность), поэтому await на записи в бокс
/// зависал до таймаута. Подменяем провайдер — и тесты становятся
/// быстрыми и предсказуемыми.
class FakeProfileStore implements ProfileStore {
  FakeProfileStore({this.placementDone = false, this.level = 'A1'});

  @override
  bool placementDone;

  @override
  String level;

  @override
  Future<void> savePlacement(String newLevel) async {
    placementDone = true;
    level = newLevel;
  }

  @override
  Future<void> resetPlacement() async {
    placementDone = false;
  }
}

void main() {
  setUpAll(() async {
    // Для юнит-теста ProfileStore нужен настоящий Hive во временной папке.
    // В виджет-тестах Hive больше не используется совсем.
    Hive.init(Directory.systemTemp.createTempSync('portals_test').path);
    await Hive.openBox('profile');
  });

  test('ProfileStore сохраняет и сбрасывает результат теста уровня', () async {
    final store = ProfileStore(Hive.box('profile'));

    expect(store.placementDone, isFalse);
    expect(store.level, 'A1');

    await store.savePlacement('B1');
    expect(store.placementDone, isTrue);
    expect(store.level, 'B1');

    await store.resetPlacement();
    expect(store.placementDone, isFalse);
  });

  testWidgets(
    'Сплэш показывает название игры и при пройденном тесте открывает карту миров',
    (WidgetTester tester) async {
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            profileStoreProvider
                .overrideWithValue(FakeProfileStore(placementDone: true)),
          ],
          child: const PortalsApp(),
        ),
      );

      expect(find.text('Portals'), findsOneWidget);

      await tester.pump(const Duration(seconds: 3));
      await tester.pump(const Duration(milliseconds: 500));

      expect(find.text('Порталы'), findsOneWidget);
    },
  );

  testWidgets(
    'Без пройденного теста сплэш ведёт на портал-квест',
    (WidgetTester tester) async {
      await tester.pumpWidget(
        ProviderScope(
          overrides: [profileStoreProvider.overrideWithValue(FakeProfileStore())],
          child: const PortalsApp(),
        ),
      );

      await tester.pump(const Duration(seconds: 3));
      await tester.pump(const Duration(milliseconds: 500));

      expect(find.text('Хранитель порталов'), findsOneWidget);
    },
  );
}
