import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:portals/app.dart';

void main() {
  testWidgets(
    'Сплэш показывает название игры и переходит на карту миров',
    (WidgetTester tester) async {
      await tester.pumpWidget(const ProviderScope(child: PortalsApp()));

      // Заставка видна сразу после запуска.
      expect(find.text('Portals'), findsOneWidget);

      // Проходим время заставки и анимацию перехода.
      await tester.pump(const Duration(seconds: 3));
      await tester.pump(const Duration(milliseconds: 500));

      // Должна открыться карта миров.
      expect(find.text('Порталы'), findsOneWidget);
    },
  );
}
