// Виджет-тесты секции «Диагностика» в настройках (INC-058).
//
// Покрывают пользовательскую поверхность «чёрного ящика»: подзаголовок
// секции в трёх состояниях журнала, диалог просмотра, кнопки
// «Скопировать» и «Очистить», случай, когда журнал недоступен
// (провайдер null — сборка без диагностики).
//
// Хранилище профиля — настоящий InMemoryProfileStore (без файлового
// I/O, безопасен в fake-async зоне виджет-тестов; прецедент: секция
// «Резервное копирование» использует двойники вместо настоящего Hive).
// Журнал ошибок — InMemoryDiagnosticLog: контракты append/getLast/clear
// идентичны HiveDiagnosticLog, а сама обрезка/байт-точность покрыты в
// test/core/diagnostics/diagnostic_log_test.dart.

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:portals/core/diagnostics/diagnostic_log.dart';
import 'package:portals/core/storage/in_memory_profile_store.dart';
import 'package:portals/core/storage/profile_store.dart';
import 'package:portals/features/settings/settings_screen.dart';

void main() {
  /// Поднимает SettingsScreen с заданным журналом (null — «недоступен»).
  Future<void> pumpSettings(WidgetTester tester, DiagnosticLog? log) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          profileStoreProvider.overrideWithValue(InMemoryProfileStore()),
          if (log != null) diagnosticLogProvider.overrideWithValue(log),
        ],
        child: const MaterialApp(home: SettingsScreen()),
      ),
    );
    await tester.pump();
    await tester.pump();

    // Секция «Диагностика» внизу списка — докручиваем до неё (ListView
    // настроек длинный; прецедент dragUntilVisible в widget_test.dart).
    await tester.dragUntilVisible(
      find.text('Диагностика'),
      find.byType(ListView).first,
      const Offset(0, -300),
    );
    await tester.pump();
  }

  Future<void> openDiagnostics(WidgetTester tester) async {
    await tester.tap(find.text('Диагностика'));
    await tester.pump();
    await tester.pump();
  }

  testWidgets(
    'Секция: без записей подзаголовок «Записей об ошибках нет», '
    'в диалоге нет кнопок копирования и очистки',
    (WidgetTester tester) async {
      await pumpSettings(tester, InMemoryDiagnosticLog());

      expect(find.text('Записей об ошибках нет'), findsOneWidget);
      expect(find.byIcon(Icons.bug_report_outlined), findsOneWidget);

      await openDiagnostics(tester);
      expect(find.byType(AlertDialog), findsOneWidget);
      expect(
        find.textContaining('приложение работало без ошибок'),
        findsOneWidget,
      );
      expect(find.text('Закрыть'), findsOneWidget);
      expect(find.text('Скопировать'), findsNothing);
      expect(find.text('Очистить'), findsNothing);
    },
  );

  testWidgets(
    'Секция: с записью подзаголовок с временем, диалог показывает '
    'отчёт, «Очистить» удаляет запись и закрывает диалог',
    (WidgetTester tester) async {
      final InMemoryDiagnosticLog log = InMemoryDiagnosticLog();
      await log.append(
        summary: 'сбой построения экрана',
        stack: 'at settings_test.dart:1',
      );

      await pumpSettings(tester, log);

      expect(find.textContaining('Последняя ошибка: '), findsOneWidget);

      await openDiagnostics(tester);
      expect(find.textContaining('сбой построения экрана'), findsOneWidget);
      expect(find.text('Скопировать'), findsOneWidget);
      expect(find.text('Очистить'), findsOneWidget);

      await tester.tap(find.text('Очистить'));
      await tester.pump();
      await tester.pump();

      expect(log.getLast(), isNull);
      expect(find.byType(AlertDialog), findsNothing);
      expect(find.text('Записей об ошибках нет'), findsOneWidget);
    },
  );

  testWidgets(
    'Секция: журнал недоступен — подзаголовок «Лог ошибок недоступен», '
    'тап показывает snackbar вместо диалога',
    (WidgetTester tester) async {
      await pumpSettings(tester, null);

      expect(find.text('Лог ошибок недоступен'), findsOneWidget);

      await openDiagnostics(tester);
      expect(find.text('Диагностика недоступна в этой сборке'), findsOneWidget);
      expect(find.byType(AlertDialog), findsNothing);
    },
  );

  testWidgets(
    'Диалог: кнопка «Скопировать» закрывает диалог и сохраняет запись',
    (WidgetTester tester) async {
      final InMemoryDiagnosticLog log = InMemoryDiagnosticLog();
      await log.append(summary: 'сломалось', stack: 'at x:1');

      await pumpSettings(tester, log);
      await openDiagnostics(tester);

      await tester.tap(find.text('Скопировать'));
      await tester.pump();
      await tester.pump();

      // Диалог закрыт, запись журнала на месте (копирование не очищает).
      expect(find.byType(AlertDialog), findsNothing);
      expect(log.getLast()!.summary, 'сломалось');
    },
  );
}
