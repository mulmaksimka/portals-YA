import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'diagnostic_log.dart';

/// INC-058 «Чёрный ящик»: перехват ошибок и читаемая поверхность ошибки
/// вместо стандартного серого ErrorWidget в release-сборке.
///
/// Установка выполняется один раз в composition root (main.dart) до runApp.
/// После этого исключения построения виджетов показываются пользователю
/// стилизованным экраном с кнопкой «Скопировать», а текст исключения
/// дублируется в журнал «Настройки → Диагностика» (ключ
/// ProfileKeys.diagnosticsLastError).
///
/// Штатная диагностика не глушится: прежний FlutterError.onError сохраняется
/// и вызывается после записи; ErrorWidget.builder заменяется всегда —
/// стандартный серый прямоугольник бесполезен для отчёта об ошибке.

/// Устанавливает FlutterError.onError, PlatformDispatcher.onError и
/// ErrorWidget.builder. Возвращает прежний FlutterError.onError вызывающему
/// код не требуется: он сохранён в замыкании.
void installErrorSurface(DiagnosticLog log) {
  final void Function(FlutterErrorDetails)? originalFlutterError =
      FlutterError.onError;
  FlutterError.onError = (FlutterErrorDetails details) {
    final String summary = details.exceptionAsString();
    final String stack = details.stack?.toString() ?? '';
    unawaited(recordDiagnostic(
      log,
      summary: summary,
      stack: stack,
    ));
    originalFlutterError?.call(details);
  };
  ErrorWidget.builder = (FlutterErrorDetails details) =>
      ErrorSurface(details: details);

  final bool Function(Object, StackTrace)? originalPlatformError =
      PlatformDispatcher.instance.onError;
  PlatformDispatcher.instance.onError = (Object error, StackTrace stack) {
    unawaited(recordDiagnostic(
      log,
      summary: error.toString(),
      stack: stack.toString(),
    ));
    originalPlatformError?.call(error, stack);
    return true;
  };
}

/// Запись с гарантией: сама диагностика не бросает исключений.
Future<void> recordDiagnostic(
  DiagnosticLog log, {
  required String summary,
  required String stack,
}) async {
  try {
    await log.append(summary: summary, stack: stack);
  } catch (error) {
    debugPrint('[DIAGNOSTICS] failed to record error: $error');
  }
}

/// Читаемая поверхность ошибки. Не зависит от MaterialApp: ошибку построения
/// можно поймать до темы, поэтому текст рисуется RichText с явными стилями
/// (inherit: false), кнопки — GestureDetector (InkWell требует Material).
class ErrorSurface extends StatelessWidget {
  const ErrorSurface({super.key, required this.details});

  final FlutterErrorDetails details;

  @override
  Widget build(BuildContext context) {
    final String summary = details.exceptionAsString();
    final String stack = details.stack?.toString() ?? '';
    final String report = 'Время: ${DateTime.now().toIso8601String()}\n\n'
        'Ошибка:\n${trimDiagnosticText(summary, 1500)}\n\n'
        'Стек:\n${trimDiagnosticText(stack, 2500)}';

    return Directionality(
      textDirection: TextDirection.ltr,
      child: ColoredBox(
        color: const Color(0xFF2B2B3A),
        child: ListView(
          padding: const EdgeInsets.fromLTRB(20, 48, 20, 24),
          children: <Widget>[
            RichText(
              text: const TextSpan(
                style: TextStyle(
                  inherit: false,
                  fontSize: 18,
                  fontWeight: FontWeight.bold,
                  color: Colors.white,
                ),
                text: 'Произошла ошибка отображения',
              ),
            ),
            const SizedBox(height: 8),
            RichText(
              text: const TextSpan(
                style: TextStyle(
                  inherit: false,
                  fontSize: 13,
                  color: Colors.white70,
                ),
                text: 'Скопируйте текст ниже и пришлите разработчику — '
                    'так ошибку можно починить.',
              ),
            ),
            const SizedBox(height: 12),
            GestureDetector(
              onTap: () =>
                  unawaited(Clipboard.setData(ClipboardData(text: report))),
              child: Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: Colors.white12,
                  borderRadius: BorderRadius.circular(12),
                ),
                child: RichText(
                  text: TextSpan(
                    style: const TextStyle(
                      inherit: false,
                      fontSize: 11,
                      color: Colors.white,
                    ),
                    text: report,
                  ),
                ),
              ),
            ),
            const SizedBox(height: 12),
            GestureDetector(
              onTap: () =>
                  unawaited(Clipboard.setData(ClipboardData(text: report))),
              child: Container(
                padding: const EdgeInsets.symmetric(vertical: 12),
                decoration: BoxDecoration(
                  color: Colors.white24,
                  borderRadius: BorderRadius.circular(12),
                ),
                child: RichText(
                  text: const TextSpan(
                    style: TextStyle(
                      inherit: false,
                      fontSize: 14,
                      fontWeight: FontWeight.bold,
                      color: Colors.white,
                    ),
                    text: 'Скопировать отчёт',
                  ),
                ),
              ),
            ),
            const SizedBox(height: 16),
            RichText(
              text: const TextSpan(
                style: TextStyle(
                  inherit: false,
                  fontSize: 12,
                  color: Colors.white54,
                ),
                text: 'Приложение продолжит работу, но этот экран недоступен. '
                    'Текст ошибки также сохранён в «Настройки → Диагностика».',
              ),
            ),
          ],
        ),
      ),
    );
  }
}
