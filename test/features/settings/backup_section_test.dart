// Виджет-тесты секции «Резервное копирование» (BKP-002, ТЗ 3.1.20).
//
// Хранилище — настоящий BackupService поверх двойника MemoryBackupStore:
// логика сервиса (checksum, schema gate, генерация profileId) сохранена
// полностью. Файловый слой — двойник FakeBackupFileAdapter.
//
// Настоящий Hive в виджет-тестах НЕ используется — устоявшийся паттерн
// проекта (см. комментарий в test/widget_test.dart): testWidgets
// исполняется в fake-async зоне, где реальные асинхронные операции
// Hive (файловый I/O) никогда не завершаются. Именно это зависало
// BKP-012/013 в CI #65 (26.12.2026): после первого экспорта реальная
// запись profileId вставала в очередь записи Hive, и все последующие
// await box.* в setUp/test не завершались до таймаута (10 минут на
// тест). Поведение настоящего хранилища (замена профиля, откат при
// сбое INV-010/011, миграции) покрыто в
// test/core/backup/backup_service_test.dart (BKP-001).

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:portals/core/backup/backup_service.dart';
import 'package:portals/core/storage/profile_keys.dart';
import 'package:portals/core/version.dart';
import 'package:portals/features/settings/backup/backup_file_adapter.dart';
import 'package:portals/features/settings/backup/backup_providers.dart';
import 'package:portals/features/settings/backup/backup_section.dart';

/// Хранилище в памяти для BackupService: те же контракты readAll/
/// replaceAll, что и у HiveBackupStore, но без файлового I/O —
/// безопасно в fake-async зоне виджет-тестов.
class MemoryBackupStore implements BackupStore {
  MemoryBackupStore([Map<String, dynamic>? initial])
      : _data = Map<String, dynamic>.from(
          initial ?? const <String, dynamic>{},
        );

  final Map<String, dynamic> _data;

  /// Значение по ключу — для проверок в тестах.
  Object? value(String key) => _data[key];

  @override
  Map<String, dynamic> readAll() => Map<String, dynamic>.from(_data);

  @override
  Future<void> replaceAll(Map<String, dynamic> data) async {
    _data
      ..clear()
      ..addAll(data);
  }
}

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
  /// Собирает секцию с подменёнными провайдерами. Хранилище —
  /// MemoryBackupStore с типовым профилем (актуальная схема профиля,
  /// монеты 100, опыт 50).
  /// Возвращает (адаптер, хранилище): все проверки идут по двойникам.
  Future<(FakeBackupFileAdapter, MemoryBackupStore)> pumpSection(
    WidgetTester tester, {
    FakeBackupFileAdapter? adapter,
  }) async {
    final MemoryBackupStore store = MemoryBackupStore(<String, dynamic>{
      ProfileKeys.schemaVersion: AppVersion.profileSchemaVersion,
      ProfileKeys.coins: 100,
      ProfileKeys.xp: 50,
    });
    final BackupService service = BackupService(store);
    final FakeBackupFileAdapter fake = adapter ?? FakeBackupFileAdapter();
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
    return (fake, store);
  }

  /// Валидная копия из отдельного хранилища-источника: экспорт делает
  /// настоящий сервис — checksum корректен по построению. Возвращает
  /// копию и хранилище-источник (нужно для проверки переноса profileId).
  Future<(String, MemoryBackupStore)> makeCopy({
    required int schemaVersion,
    int coins = 500,
    int xp = 250,
  }) async {
    final MemoryBackupStore source = MemoryBackupStore(<String, dynamic>{
      ProfileKeys.schemaVersion: schemaVersion,
      ProfileKeys.coins: coins,
      ProfileKeys.xp: xp,
    });
    final BackupService sourceService = BackupService(source);
    final String copy =
        await sourceService.exportJson(appVersion: 'v0.19.52');
    return (copy, source);
  }

  testWidgets(
    'BKP-011: экспорт — сервисный JSON уходит в адаптер, SnackBar, '
    'profileId появляется в хранилище',
    (WidgetTester tester) async {
      // Успешный адаптер: saveBackup возвращает имя файла — иначе секция
      // трактует null как отмену пользователем и SnackBar не показывает
      // (это ожидаемое поведение секции, оно проверяется в BKP-012).
      final (FakeBackupFileAdapter fake, MemoryBackupStore store) =
          await pumpSection(
        tester,
        adapter: FakeBackupFileAdapter(
          saveResult: 'portals_backup_test.json',
        ),
      );

      await tester.tap(find.text('Сохранить копию'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));

      expect(fake.saveCalls, 1);
      final String content = fake.savedContent!;
      expect(content, contains('"format":"portals-backup"'));
      expect(
        content,
        contains('"schemaVersion":${AppVersion.profileSchemaVersion}'),
      );
      // profileId сгенерирован и записан в хранилище при первом экспорте.
      final String profileId = store.value(ProfileKeys.profileId) as String;
      expect(profileId.length, 32);
      expect(content, contains('"profileId":"$profileId"'));
      expect(
        find.textContaining('Копия сохранена: portals_backup_'),
        findsOneWidget,
      );
      // Данные профиля не изменены экспортом (кроме добавления profileId).
      expect(store.value(ProfileKeys.coins), 100);
      expect(store.value(ProfileKeys.xp), 50);
    },
  );

  testWidgets(
    'BKP-012: отмена сохранения — без SnackBar, файл не записан',
    (WidgetTester tester) async {
      final (FakeBackupFileAdapter fake, _) = await pumpSection(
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
      final (_, MemoryBackupStore store) = await pumpSection(
        tester,
        adapter: FakeBackupFileAdapter(saveError: Exception('disk full')),
      );

      await tester.tap(find.text('Сохранить копию'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));

      expect(find.text('Не удалось сохранить файл'), findsOneWidget);
      // Действующий профиль жив: файловый слой не трогает хранилище
      // (INV-010). Единственная запись экспорта — profileId (BKP-001).
      expect(store.value(ProfileKeys.coins), 100);
      expect(store.value(ProfileKeys.xp), 50);
    },
  );

  testWidgets(
    'BKP-014: восстановление — предпросмотр, подтверждение, замена профиля',
    (WidgetTester tester) async {
      final (String copy, MemoryBackupStore source) =
          await makeCopy(schemaVersion: AppVersion.profileSchemaVersion);
      final (_, MemoryBackupStore store) = await pumpSection(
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

      expect(store.value(ProfileKeys.coins), 500);
      expect(store.value(ProfileKeys.xp), 250);
      // profileId переехал из копии (не пересоздан).
      expect(
        store.value(ProfileKeys.profileId),
        source.value(ProfileKeys.profileId),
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
      final (String copy, _) = await makeCopy(schemaVersion: AppVersion.profileSchemaVersion);
      final (_, MemoryBackupStore store) = await pumpSection(
        tester,
        adapter: FakeBackupFileAdapter(pickedContent: copy),
      );

      await tester.tap(find.text('Восстановить копию'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
      await tester.tap(find.text('Отмена'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));

      expect(store.value(ProfileKeys.coins), 100);
      expect(store.value(ProfileKeys.xp), 50);
      expect(find.textContaining('Профиль восстановлен'), findsNothing);
    },
  );

  testWidgets(
    'BKP-016: повреждённая копия — SnackBar, профиль не тронут',
    (WidgetTester tester) async {
      final (_, MemoryBackupStore store) = await pumpSection(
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
      expect(store.value(ProfileKeys.coins), 100);
      expect(store.value(ProfileKeys.xp), 50);
    },
  );

  testWidgets(
    'BKP-017: копия схемы новее — отказ до диалога, без записи (INV-004)',
    (WidgetTester tester) async {
      final (String copy, _) = await makeCopy(schemaVersion: 9);
      final (_, MemoryBackupStore store) = await pumpSection(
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
      expect(store.value(ProfileKeys.coins), 100);
      expect(store.value(ProfileKeys.xp), 50);
    },
  );

  testWidgets(
    'BKP-018: отмена выбора файла — без диалога и без SnackBar',
    (WidgetTester tester) async {
      final (FakeBackupFileAdapter fake, _) = await pumpSection(tester);

      await tester.tap(find.text('Восстановить копию'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));

      expect(fake.pickCalls, 1);
      expect(find.text('Заменить профиль копией?'), findsNothing);
      expect(find.textContaining('Не удалось'), findsNothing);
    },
  );
}
