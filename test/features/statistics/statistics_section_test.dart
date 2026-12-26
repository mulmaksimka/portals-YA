// Виджет-тесты секции статистики (AUD-INTG-002).
//
// Подменяем repository InMemory-двойником: реальный Hive-ввод-вывод
// внутри testWidgets запрещён (fake-async зона замораживает await —
// см. widget_test.dart). Проверяем: пустая история, агрегаты за период,
// переключение периодов и каталог достижений INC-056.

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:portals/core/statistics/learning_activity_record.dart';
import 'package:portals/core/statistics/statistics_providers.dart';
import 'package:portals/features/statistics/learning_activity_history.dart';
import 'package:portals/features/statistics/statistics_section.dart';

Future<void> pumpSection(
  WidgetTester tester, {
  required InMemoryLearningActivityHistory history,
}) async {
  await tester.pumpWidget(
    ProviderScope(
      overrides: <Override>[
        learningActivityRepositoryProvider.overrideWithValue(history),
      ],
      child: MaterialApp(
        home: Scaffold(
          body: SafeArea(
            // ListView в актуальном Flutter не const — const ставим на литерал списка.
            child: ListView(children: const <Widget>[StatisticsSection()]),
          ),
        ),
      ),
    ),
  );
  // Микрозадачи FutureProvider успевают выполниться внутри testWidgets
  // (таймеров здесь нет — только pump).
  await tester.pump(const Duration(milliseconds: 50));
  await tester.pump(const Duration(milliseconds: 50));
}

void main() {
  testWidgets('пустая история: заглушка и достижения с нулевым прогрессом',
      (WidgetTester tester) async {
    await pumpSection(
      tester,
      history: InMemoryLearningActivityHistory(),
    );

    expect(find.text('Учебная статистика'), findsOneWidget);
    expect(find.text('Достижения'), findsOneWidget);
    expect(
      find.textContaining('Пока нет занятий'),
      findsOneWidget,
    );
    // Достижение first_session: 0 из 1.
    expect(find.text('Первый шаг'), findsOneWidget);
    expect(find.text('0 из 1'), findsOneWidget);
  });

  testWidgets('агрегаты за 7 дней: две сессии, точность и стрик',
      (WidgetTester tester) async {
    final InMemoryLearningActivityHistory history =
        InMemoryLearningActivityHistory();

    final DateTime now = DateTime.now();
    final DateTime today = DateTime(now.year, now.month, now.day, 12);
    final DateTime yesterday =
        DateTime(now.year, now.month, now.day - 1, 12);

    await history.append(
      LearningActivityRecord(
        id: 'session:1:1:today',
        startedAt: today,
        completedAt: today,
        totalExercises: 10,
        correctAnswers: 8,
      ),
    );
    await history.append(
      LearningActivityRecord(
        id: 'session:1:2:yesterday',
        startedAt: yesterday,
        completedAt: yesterday,
        totalExercises: 10,
        correctAnswers: 10,
      ),
    );

    await pumpSection(tester, history: history);

    expect(find.text('20'), findsOneWidget); // Упражнений
    expect(find.text('18'), findsOneWidget); // Верных ответов
    expect(find.text('90%'), findsOneWidget); // Точность
    expect(find.text('2/2'), findsOneWidget); // Стрик текущий/рекорд
    // «2» встречается дважды: сессий завершено и активных дней.
    expect(find.text('2'), findsNWidgets(2));
  });

  testWidgets('переключение периода: «Сегодня» скрывает вчерашнюю сессию',
      (WidgetTester tester) async {
    final InMemoryLearningActivityHistory history =
        InMemoryLearningActivityHistory();

    final DateTime now = DateTime.now();
    final DateTime today = DateTime(now.year, now.month, now.day, 12);
    final DateTime yesterday =
        DateTime(now.year, now.month, now.day - 1, 12);

    await history.append(
      LearningActivityRecord(
        id: 'session:1:1:today',
        startedAt: today,
        completedAt: today,
        totalExercises: 10,
        correctAnswers: 8,
      ),
    );
    await history.append(
      LearningActivityRecord(
        id: 'session:1:2:yesterday',
        startedAt: yesterday,
        completedAt: yesterday,
        totalExercises: 10,
        correctAnswers: 10,
      ),
    );

    await pumpSection(tester, history: history);

    await tester.tap(find.text('Сегодня'));
    await tester.pump(const Duration(milliseconds: 50));
    await tester.pump(const Duration(milliseconds: 50));

    expect(find.text('10'), findsOneWidget); // Упражнений
    expect(find.text('80%'), findsOneWidget); // Точность
  });
}
