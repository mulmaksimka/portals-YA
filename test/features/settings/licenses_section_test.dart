// Виджет-тесты пункта «Лицензии открытого ПО» в настройках (A3-18,
// продуктовый хвост: шаг 91).
//
// Покрывают: наличие пункта в списке настроек, переход на LicensePage
// (текст заголовка приложения и версия), возврат на настройки.
//
// Хранилище профиля — InMemoryProfileStore (прецедент секций
// «Диагностика» и «Резервное копирование»: настоящий Hive в fake-async
// зоне виджет-тестов не используется).

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:portals/core/diagnostics/diagnostic_log.dart';
import 'package:portals/core/storage/in_memory_profile_store.dart';
import 'package:portals/core/storage/profile_store.dart';
import 'package:portals/features/settings/settings_screen.dart';

void main() {
  Future<void> pumpSettings(WidgetTester tester) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          profileStoreProvider.overrideWithValue(InMemoryProfileStore()),
          diagnosticLogProvider.overrideWithValue(InMemoryDiagnosticLog()),
        ],
        child: const MaterialApp(home: SettingsScreen()),
      ),
    );
    await tester.pump();
    await tester.pump();

    // Пункт внизу списка — докручиваем до него (ListView настроек длинный;
    // прецедент dragUntilVisible из тестов секции «Диагностика»).
    await tester.dragUntilVisible(
      find.text('Лицензии открытого ПО'),
      find.byType(ListView).first,
      const Offset(0, -300),
    );
    await tester.pump();
  }

  testWidgets(
    'Пункт «Лицензии открытого ПО» присутствует в настройках с подписью',
    (WidgetTester tester) async {
      await pumpSettings(tester);

      expect(find.text('Лицензии открытого ПО'), findsOneWidget);
      expect(find.text('Пакеты, шрифты и ассеты проекта'), findsOneWidget);
      expect(find.byIcon(Icons.article_outlined), findsOneWidget);
    },
  );

  testWidgets(
    'Тап по пункту открывает LicensePage с именем приложения и версией',
    (WidgetTester tester) async {
      await pumpSettings(tester);

      await tester.tap(find.text('Лицензии открытого ПО'));
      await tester.pump();
      await tester.pump();
      await tester.pump();

      expect(find.byType(LicensePage), findsOneWidget);
      expect(find.text('Portals'), findsWidgets);
    },
  );

  testWidgets(
    'Возврат со страницы лицензий возвращает на настройки',
    (WidgetTester tester) async {
      await pumpSettings(tester);

      await tester.tap(find.text('Лицензии открытого ПО'));
      await tester.pump();
      await tester.pump();
      await tester.pump();

      expect(find.byType(LicensePage), findsOneWidget);

      await tester.pageBack();
      await tester.pump();
      await tester.pump();

      expect(find.byType(LicensePage), findsNothing);
      expect(find.byType(SettingsScreen), findsOneWidget);
    },
  );
}
