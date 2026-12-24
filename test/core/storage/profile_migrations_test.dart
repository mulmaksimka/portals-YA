import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:portals/core/storage/profile_migrations.dart';
import 'package:portals/core/time/calendar_policy.dart';

/// Подстановка вместо Box: карта в памяти, та же семантика
/// отсутствующего ключа и значения по умолчанию.
/// Поле названо [data]: у Hive-бокса уже есть геттер values.
class _MemoryBox extends Fake implements Box {
  _MemoryBox([Map<String, Object?>? initial])
      : data = <String, Object?>{...?initial};

  final Map<String, Object?> data;

  @override
  dynamic get(
    dynamic key, {
    dynamic defaultValue,
  }) {
    return data.containsKey(key) ? data[key] : defaultValue;
  }

  @override
  Future<void> put(dynamic key, dynamic value) async {
    data[key] = value;
  }
}

void main() {
  group('migrateProfileBox', () {
    test('устанавливает текущую версию для профиля без версии', () async {
      final _MemoryBox box = _MemoryBox();
      await migrateProfileBox(box);
      expect(box.data['schemaVersion'], kProfileSchemaVersion);
    });

    test('обновляет схему версии 1 до текущей', () async {
      final _MemoryBox box = _MemoryBox(<String, Object?>{
        'schemaVersion': 1,
        'coins': 42,
      });
      await migrateProfileBox(box);
      expect(box.data['schemaVersion'], kProfileSchemaVersion);
      // Данные игрока не тронуты.
      expect(box.data['coins'], 42);
    });

    test('не понижает версию схемы, если она выше текущей', () async {
      final _MemoryBox box = _MemoryBox(<String, Object?>{
        'schemaVersion': kProfileSchemaVersion + 1,
        'coins': 42,
      });
      await migrateProfileBox(box);
      expect(
        box.data['schemaVersion'],
        kProfileSchemaVersion + 1,
      );
      expect(box.data['coins'], 42);
    });

    test('мигрирует день стрика из UTC в локальный (v2 → v3)', () async {
      final _MemoryBox box = _MemoryBox(<String, Object?>{
        'schemaVersion': 2,
        'streakCurrent': 3,
        'streakBest': 5,
        'streakLastDay': 20455,
      });
      await migrateProfileBox(box);
      expect(box.data['schemaVersion'], kProfileSchemaVersion);
      // Старое значение сохраняется как архив — данные не удаляем.
      expect(box.data['streakLastDayUtcBackup'], 20455);
      expect(
        box.data['streakLastDay'],
        CalendarPolicy.localDayFromUtcDay(20455),
      );
    });
  });
}
