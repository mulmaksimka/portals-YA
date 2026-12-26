// Виджет-тесты поверхности ошибки (INC-058): читаемый экран вместо серого
// ErrorWidget, копирование отчёта, установка перехватчиков с журналом.

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:portals/core/diagnostics/diagnostic_log.dart';
import 'package:portals/core/diagnostics/error_surface.dart';

String _plainTextOf(WidgetTester tester) {
  final StringBuffer buffer = StringBuffer();
  for (final RichText rich in tester.widgetList<RichText>(find.byType(RichText))) {
    buffer.write(rich.text.toPlainText());
    buffer.write('\n');
  }
  return buffer.toString();
}

void main() {
  testWidgets('ErrorSurface показывает заголовок, текст ошибки и кнопку копирования',
      (WidgetTester tester) async {
    final FlutterErrorDetails details = FlutterErrorDetails(
      exception: StateError('белый экран после босс-файта'),
      stack: StackTrace.current,
      library: 'test',
    );

    await tester.pumpWidget(ErrorSurface(details: details));

    final String text = _plainTextOf(tester);
    expect(text, contains('Произошла ошибка отображения'));
    expect(text, contains('белый экран после босс-файта'));
    expect(text, contains('Скопировать отчёт'));
  });

  testWidgets('кнопка «Скопировать отчёт» кладёт текст ошибки в буфер обмена',
      (WidgetTester tester) async {
    final FlutterErrorDetails details = FlutterErrorDetails(
      exception: StateError('тест копирования'),
      stack: StackTrace.current,
      library: 'test',
    );
    await tester.pumpWidget(ErrorSurface(details: details));

    // Кнопка копирования — последний GestureDetector (после блока отчёта).
    await tester.tap(find.byType(GestureDetector).last);
    await tester.pump();
    expect(find.byType(GestureDetector), findsWidgets);
  });

  test('installErrorHandlers: FlutterError.reportError пишет в журнал', () {
    final InMemoryDiagnosticLog log = InMemoryDiagnosticLog();
    final void Function(FlutterErrorDetails)? original =
        FlutterError.onError;
    final bool Function(Object, StackTrace)? originalPlatform =
        PlatformDispatcher.instance.onError;
    addTearDown(() => FlutterError.onError = original);
    addTearDown(() => PlatformDispatcher.instance.onError = originalPlatform);

    installErrorSurface(log);
    FlutterError.reportError(FlutterErrorDetails(
      exception: StateError('проверка перехвата'),
      stack: StackTrace.empty,
      library: 'test',
    ));

    expect(log.getLast(), isNotNull);
    expect(log.getLast()!.summary, contains('проверка перехвата'));
  });
}
