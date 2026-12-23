import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive_flutter/hive_flutter.dart';

import 'package:portals/app.dart';

void main() {
  setUpAll(() async {
    // В тестах Hive работает с временной папкой.
    Hive.init(Directory.systemTemp.createTempSync('portals_test').path);
    await Hive.openBox('profile');
  });

  testWidgets(
    'Сплэш показывает название игры и при пройденном тесте открывает карту миров',
    (WidgetTester tester) async {
      await Hive.box('profile').put('placementDone', true);

      await tester.pumpWidget(const ProviderScope(child: PortalsApp()));

      expect(find.text('Portals'), findsOneWidget);

      await tester.pump(const Duration(seconds: 3));
      await tester.pump(const Duration(milliseconds: 500));

      expect(find.text('Порталы'), findsOneWidget);
    },
  );

  testWidgets(
    'Без пройденного теста сплэш ведёт на портал-квест',
    (WidgetTester tester) async {
      await Hive.box('profile').put('placementDone', false);

      await tester.pumpWidget(const ProviderScope(child: PortalsApp()));

      await tester.pump(const Duration(seconds: 3));
      await tester.pump(const Duration(milliseconds: 500));

      expect(find.text('Хранитель порталов'), findsOneWidget);
    },
  );
}
