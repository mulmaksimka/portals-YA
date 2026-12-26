// Виджет-тесты секции «Резервное копирование» (BKP-002, ТЗ 3.1.20).
//
// Файловый слой подменён двойником BackupFileAdapter, сервис —
// настоящий BackupService над Hive-боксом тестов: проверяются шаги
// 107–116 (выбор файла, валидация, предпросмотр, подтверждение,
// замена, откат при ошибке) вплоть до сообщений SnackBar.

import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive_flutter/hive_flutter.dart';
import 'package:portals/core/backup/backup_service.dart';
import 'package:portals/core/storage/profile_keys.dart';
import 'package:portals/core/version.dart';
import 'package:portals/features/settings/backup/backup_file_adapter.dart';
import 'package:portals/features/settings/backup/backup_providers.dart';
import 'package:portals/features/settings/backup/backup_section.dart';

class FakeBackupFileAdapter implements BackupFileAdapter {
  FakeBackupFileAdapter({
    this.saveResult,
    this.pickedContent,
    this.saveError,
    this.pickError,
  });

  final String? saveResult;
  String? pickedContent;
  final Object? saveError;
  final Object? pickError;

  int saveCalls = 0;
  int pickCalls = 0;
  String? savedFileName;
  String? savedContent;

  @override
  Future<String?> saveBackup({
    required String fileName,
    required String content,
  }) async {
    saveCalls++;
    if (saveError != null) {
      throw saveError!;
    }
    savedFileName = fileName;
    savedContent = content;
    return saveResult;
  }

  @override
  Future<BackupFilePayload?> pickBackup() async {
    pickCalls++;
    if (pickError != null) {
      throw pickError!;
    }
    if (pickedContent == null) {
      return null;
    }
    return BackupFilePayload(name: 'copy.json', content: pickedContent!);
  }
}

void main() {
  setUpAll(() async {
    Hive.init(Directory.systemTemp.createTempSync('portals_bkp2').path);
    await Hive.openBox(ProfileKeys.profileBoxName);
  });

  setUp(() async {
    final Box box = Hive.box(ProfileKeys.profileBoxName);
    await box.clear();
    await box.put(ProfileKeys.schemaVersion, AppVersion.profileSchemaVersion);
    await box.put(ProfileKeys.coins, 100);
    await box.put(ProfileKeys.xp, 50);
  });

  /// Валидная копия из отдельного бокса-источника (не подменой JSON,
  /// а экспортом сервиса — checksum корректен по построению).
  Future<String> makeCopy({
    required int schemaVersion,
    int coins = 500,
    int xp = 250,
  }) async {
    final Box source = await Hive.openBox(
      'bkp_source_${schemaVersion}_$coins',
    );
    await source.clear();
    await source.put(ProfileKeys.schemaVersion, schemaVersion);
    await source.put(ProfileKeys.coins, coins);
    await source.put(ProfileKeys.xp, xp);
    final BackupService sourceService = BackupService(HiveBackupStore(source));
    return sourceService.exportJson(appVersion: 'v0.19.51');
  }

  Future<FakeBackupFileAdapter> pumpSection(
    WidgetTester tester, {
    FakeBackupFileAdapter? adapter,
  }) async {
    final FakeBackupFileAdapter fake = adapter ?? FakeBackupFileAdapter();
    final BackupService service =
        BackupService(HiveBackupStore(Hive.box(ProfileKeys.profileBoxName)));
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          backupServiceProvider.overrideWithValue(service),
          backupFileAdapterProvider.overrideWithValue(fake),
        ],
        child: MaterialApp(
          home: Scaffold(
            body: ListView(children: const <Widget>[BackupSection()]),
          ),
        ),
      ),
    );
    await tester.pump();
    return fake;
  }

  testWidgets(
    'BKP-011: экспорт — сервисный JSON уходит в адаптер, SnackBar, '
    'profileId появляется в боксе',
    (WidgetTester tester) async {
      final FakeBackupFileAdapter fake = await pumpSection(tester);

      await tester.tap(find.text('Сохранить копию'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));

      expect(fake.saveCalls, 1);
      final String content = fake.savedContent!;
      expect(content, contains('"format":"portals-backup"'));
      expect(content, contains('"schemaVersion":3'));
      // profileId сгенерирован и записан в бокс при первом экспорте.
      final Box box = Hive.box(ProfileKeys.profileBoxName);
      final String? profileId = box.get(ProfileKeys.profileId) as String?;
      expect(profileId, isNotNull);
      expect(profileId!.length, 32);
      expect(content, contains('"profileId":"$profileId"'));
      expect(
        find.textContaining('Копия сохранена: portals_backup_'),
        findsOneWidget,
      );
      // Данные профиля не изменены экспортом (кроме добавления profileId).
      expect(box.get(ProfileKeys.coins), 100);
      expect(box.get(ProfileKeys.xp), 50);
    },
  );

  testWidgets(
    'BKP-012: отмена сохранения — без SnackBar, файл не записан',
    (WidgetTester tester) async {
      final FakeBackupFileAdapter fake = await pumpSection(
        tester,
        adapter: FakeBackupFileAdapter(saveResult: null),
      );

      await tester.tap(find.text('Сохранить копию'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));

      expect(fake.saveCalls, 1);
      expect(find.textContaining('Копия сохранена'), findsNothing);
      expect(find.textContaining('Не удалось'), findsNothing);
    },
  );

  testWidgets(
    'BKP-013: сбой записи файла — SnackBar, профиль не уничтожен',
    (WidgetTester tester) async {
      await pumpSection(
        tester,
        adapter: FakeBackupFileAdapter(saveError: Exception('disk full')),
      );

      await tester.tap(find.text('Сохранить копию'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));

      expect(find.text('Не удалось сохранить файл'), findsOneWidget);
      // Действующий профиль жив: файловый слой не трогает бокс
      // (INV-010). Единственная запись экспорта — profileId (BKP-001).
      final Box box = Hive.box(ProfileKeys.profileBoxName);
      expect(box.get(ProfileKeys.coins), 100);
      expect(box.get(ProfileKeys.xp), 50);
    },
  );

  testWidgets(
    'BKP-014: восстановление — предпросмотр, подтверждение, замена профиля',
    (WidgetTester tester) async {
      final String copy = await makeCopy(schemaVersion: 3);
      await pumpSection(
        tester,
        adapter: FakeBackupFileAdapter(pickedContent: copy),
      );

      await tester.tap(find.text('Восстановить копию'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));

      // Предварительный показ (шаг 111): сводка по копии.
      expect(find.text('Заменить профиль копией?'), findsOneWidget);
      expect(find.textContaining('Монеты: 500'), findsOneWidget);
      expect(find.textContaining('Опыт: 250'), findsOneWidget);

      // Подтверждение (шаг 112) и применение (шаг 114).
      await tester.tap(find.text('Заменить профиль'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));

      final Box box = Hive.box(ProfileKeys.profileBoxName);
      expect(box.get(ProfileKeys.coins), 500);
      expect(box.get(ProfileKeys.xp), 250);
      // profileId переехал из копии (не пересоздан).
      expect(
        box.get(ProfileKeys.profileId),
        (await Hive.openBox('bkp_source_3_500')).get(ProfileKeys.profileId),
      );
      expect(
        find.text('Профиль восстановлен из copy.json'),
        findsOneWidget,
      );
    },
  );

  testWidgets(
    'BKP-015: отмена в диалоге подтверждения — профиль не изменён',
    (WidgetTester tester) async {
      final String copy = await makeCopy(schemaVersion: 3);
      await pumpSection(
        tester,
        adapter: FakeBackupFileAdapter(pickedContent: copy),
      );

      await tester.tap(find.text('Восстановить копию'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
      await tester.tap(find.text('Отмена'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));

      final Box box = Hive.box(ProfileKeys.profileBoxName);
      expect(box.get(ProfileKeys.coins), 100);
      expect(box.get(ProfileKeys.xp), 50);
      expect(find.textContaining('Профиль восстановлен'), findsNothing);
    },
  );

  testWidgets(
    'BKP-016: повреждённая копия — SnackBar, профиль не тронут',
    (WidgetTester tester) async {
      await pumpSection(
        tester,
        adapter: FakeBackupFileAdapter(pickedContent: '{not a json'),
      );

      await tester.tap(find.text('Восстановить копию'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));

      expect(
        find.textContaining('Не удалось восстановить копию'),
        findsOneWidget,
      );
      expect(find.text('Заменить профиль копией?'), findsNothing);
      final Box box = Hive.box(ProfileKeys.profileBoxName);
      expect(box.get(ProfileKeys.coins), 100);
      expect(box.get(ProfileKeys.xp), 50);
    },
  );

  testWidgets(
    'BKP-017: копия схемы новее — отказ до диалога, без записи (INV-004)',
    (WidgetTester tester) async {
      final String copy = await makeCopy(schemaVersion: 9);
      await pumpSection(
        tester,
        adapter: FakeBackupFileAdapter(pickedContent: copy),
      );

      await tester.tap(find.text('Восстановить копию'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));

      expect(
        find.textContaining('Не удалось восстановить копию'),
        findsOneWidget,
      );
      expect(find.text('Заменить профиль копией?'), findsNothing);
      final Box box = Hive.box(ProfileKeys.profileBoxName);
      expect(box.get(ProfileKeys.coins), 100);
      expect(box.get(ProfileKeys.xp), 50);
    },
  );

  testWidgets(
    'BKP-018: отмена выбора файла — без диалога и без SnackBar',
    (WidgetTester tester) async {
      final FakeBackupFileAdapter fake = await pumpSection(tester);

      await tester.tap(find.text('Восстановить копию'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));

      expect(fake.pickCalls, 1);
      expect(find.text('Заменить профиль копией?'), findsNothing);
      expect(find.textContaining('Не удалось'), findsNothing);
    },
  );
}
