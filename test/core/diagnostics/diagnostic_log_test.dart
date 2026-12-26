// Юнит-тесты журнала ошибок (INC-058): append/getLast/clear, перезапись,
// битые записи, обрезка длинного стека. Реальный box на диске —
// прецедент hive_learning_attempt_history_test: reopen через await
// Hive.close() и повторный openBox с тем же именем.

import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:portals/core/diagnostics/diagnostic_log.dart';

void main() {
  late Directory tempDir;

  setUp(() {
    tempDir = Directory.systemTemp.createTempSync('portals_diagnostics');
    Hive.init(tempDir.path);
  });

  tearDown(() async {
    await Hive.close();
    if (tempDir.existsSync()) {
      tempDir.deleteSync(recursive: true);
    }
  });

  // Имя фиксированное, не из часов: reopen переоткрывает ТОТ ЖЕ бокс,
  // остальные тесты в своих setUp/tearDown изолированы по директории.
  Future<Box> openBox() => Hive.openBox('diag_test_box');

  test('InMemoryDiagnosticLog: append, getLast, clear', () async {
    final InMemoryDiagnosticLog log = InMemoryDiagnosticLog();
    expect(log.getLast(), isNull);

    await log.append(summary: 'boom', stack: 'at line 1');
    final DiagnosticRecord? last = log.getLast();
    expect(last, isNotNull);
    expect(last!.summary, 'boom');
    expect(last.stack, 'at line 1');
    expect(last.time, isNotEmpty);

    await log.clear();
    expect(log.getLast(), isNull);
  });

  test('InMemoryDiagnosticLog: новая запись перезаписывает прежнюю', () async {
    final InMemoryDiagnosticLog log = InMemoryDiagnosticLog();
    await log.append(summary: 'first', stack: 's1');
    await log.append(summary: 'second', stack: 's2');
    expect(log.getLast()!.summary, 'second');
  });

  test('HiveDiagnosticLog: запись живёт после reopen', () async {
    final Box first = await openBox();
    final HiveDiagnosticLog log = HiveDiagnosticLog(first);
    await log.append(summary: 'сбой построения', stack: 'stack');
    await Hive.close();

    final Box reopened = await openBox();
    final HiveDiagnosticLog second = HiveDiagnosticLog(reopened);
    expect(second.getLast()!.summary, 'сбой построения');
  });

  test('HiveDiagnosticLog: отсутствующий ключ — null', () async {
    final Box box = await openBox();
    expect(HiveDiagnosticLog(box).getLast(), isNull);
  });

  test('HiveDiagnosticLog: битая запись читается как null', () async {
    final Box box = await openBox();
    await box.put('diagnosticsLastError', 'garbage');
    expect(HiveDiagnosticLog(box).getLast(), isNull);

    await box.put('diagnosticsLastError', <String, Object>{
      'time': '2026-12-26T00:00:00.000',
      'summary': <int>[1, 2],
      'stack': 'ok',
    });
    expect(HiveDiagnosticLog(box).getLast(), isNull);
  });

  test('HiveDiagnosticLog: длинный стек обрезается с пометкой', () async {
    final Box box = await openBox();
    final HiveDiagnosticLog log = HiveDiagnosticLog(box);
    final String longStack = 'frame\n' * 1000;
    await log.append(summary: 's', stack: longStack);
    final String stored = log.getLast()!.stack;
    expect(stored.length, lessThanOrEqualTo(kMaxDiagnosticStackChars + 20));
    expect(stored, contains('[обрезано]'));
  });
}
