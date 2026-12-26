// Юнит-тесты журнала ошибок (INC-058): append/getLast/clear, перезапись,
// битые записи, обрезка длинного стека. Реальный box на диске —
// прецедент hive_learning_attempt_history_test.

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

  tearDown(() {
    Hive.deleteFromDisk();
    tempDir.deleteSync(recursive: true);
  });

  Future<Box> openBox() async {
    final Box box = await Hive.openBox('diag_test_${DateTime.now().millisecondsSinceEpoch}');
    return box;
  }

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
    await first.close();

    final Box second = await openBox();
    final HiveDiagnosticLog reopened = HiveDiagnosticLog(second);
    expect(reopened.getLast()!.summary, 'сбой построения');
    await second.close();
  });

  test('HiveDiagnosticLog: отсутствующий ключ — null', () async {
    final Box box = await openBox();
    final HiveDiagnosticLog log = HiveDiagnosticLog(box);
    expect(log.getLast(), isNull);
    await box.close();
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
    await box.close();
  });

  test('длинный стек обрезается с пометкой', () async {
    final InMemoryDiagnosticLog log = InMemoryDiagnosticLog();
    final String longStack = 'frame\n' * 1000;
    await log.append(summary: 's', stack: longStack);
    final String stored = log.getLast()!.stack;
    expect(stored.length, lessThanOrEqualTo(kMaxDiagnosticStackChars + 20));
    expect(stored, contains('[обрезано]'));
  });
}
