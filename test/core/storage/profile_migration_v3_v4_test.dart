// Тесты миграции v3 → v4 (A3-06 этап 2): словарные ключи переезжают
// с написаний en на детерминированные wordId '<уровень>:<en>'.
// Контракт: архив исходников, возобновляемость, повреждение без записи.
import 'package:flutter_test/flutter_test.dart';
import 'package:portals/core/storage/profile_keys.dart';
import 'package:portals/core/storage/profile_migration_failure.dart';
import 'package:portals/core/storage/profile_migrations.dart';
import 'package:portals/data/content/word_id.dart';

void main() {
  final Map<String, dynamic> v3Profile = <String, dynamic>{
    'schemaVersion': 3,
    ProfileKeys.favorites: <String>['cat', 'house'],
    ProfileKeys.repeats: <String>['dog'],
    ProfileKeys.scout: <String, Map<String, num>>{
      'cat': <String, num>{'n': 2, 'ef': 2.6, 'iv': 3, 'due': 100},
    },
    ProfileKeys.reviewCards: <String, Map<String, Object?>>{
      'cat': <String, Object?>{
        'wordId': 'cat',
        'repetitions': 1,
        'intervalDays': 3,
        'easeFactor': 2.6,
        'due': 100,
        'lastReviewed': 97,
      },
    },
    ProfileKeys.reviewQueue: <String>['cat', 'dog'],
  };

  test('мигрирует словарные ключи на wordId и сохраняет архивы', () async {
    final box = _FakeBox(Map<String, dynamic>.from(v3Profile));
    await migrateProfileBox(box);

    expect(box.get('schemaVersion'), 4);
    expect(box.get(ProfileKeys.favorites), <String>['1:cat', '1:house']);
    expect(box.get(ProfileKeys.repeats), <String>['1:dog']);
    expect(box.get(ProfileKeys.scout), <String, Map<String, num>>{
      '1:cat': <String, num>{'n': 2, 'ef': 2.6, 'iv': 3, 'due': 100},
    });
    final Map<String, Object?> card =
        box.get(ProfileKeys.reviewCards) as Map<String, Object?>;
    expect(card.keys, <String>['1:cat']);
    expect(card['1:cat']!['wordId'], '1:cat');
    expect(card['1:cat']!['repetitions'], 1);
    expect(box.get(ProfileKeys.reviewQueue), <String>['1:cat', '1:dog']);

    // Архивы исходников сохранены как есть.
    expect(box.get(kFavoritesV3BackupKey), <String>['cat', 'house']);
    expect(box.get(kRepeatsV3BackupKey), <String>['dog']);
    expect(box.get(kScoutV3BackupKey), isA<Map>());
    expect(box.get(kReviewCardsV3BackupKey), isA<Map>());
    expect(box.get(kReviewQueueV3BackupKey), <String>['cat', 'dog']);
  });

  test('идемпотентна: повторный запуск не перезаписывает данные', () async {
    final box = _FakeBox(Map<String, dynamic>.from(v3Profile));
    await migrateProfileBox(box);
    final snapshot = Map<String, dynamic>.from(box.data);
    await migrateProfileBox(box);
    expect(box.data, snapshot);
  });

  test('возобновляемость: архив есть, ключи уже конвертированы — без дублей',
      () async {
    final box = _FakeBox(<String, dynamic>{
      'schemaVersion': 3, // версия не дописана (прерванная миграция)
      ProfileKeys.favorites: <String>['1:cat'],
      kFavoritesV3BackupKey: <String>['cat'],
      ProfileKeys.repeats: <String>['1:dog'],
      kRepeatsV3BackupKey: <String>['dog'],
    });
    await migrateProfileBox(box);
    expect(box.get('schemaVersion'), 4);
    // Конвертация не повторяется: нет '1:1:cat'.
    expect(box.get(ProfileKeys.favorites), <String>['1:cat']);
    expect(box.get(kFavoritesV3BackupKey), <String>['cat']);
  });

  test('ключи без значений не получают архивов', () async {
    final box = _FakeBox(<String, dynamic>{'schemaVersion': 3});
    await migrateProfileBox(box);
    expect(box.get('schemaVersion'), 4);
    expect(box.containsKey(kFavoritesV3BackupKey), isFalse);
    expect(box.containsKey(kRepeatsV3BackupKey), isFalse);
    expect(box.containsKey(kScoutV3BackupKey), isFalse);
    expect(box.containsKey(kReviewCardsV3BackupKey), isFalse);
    expect(box.containsKey(kReviewQueueV3BackupKey), isFalse);
  });

  test('повреждённое значение: corruptedWordKeys, версия не дописана',
      () async {
    final box = _FakeBox(<String, dynamic>{
      'schemaVersion': 3,
      ProfileKeys.favorites: <String>[42],
    });
    await expectLater(
      migrateProfileBox(box),
      throwsA(isA<ProfileMigrationFailure>().having(
        (ProfileMigrationFailure e) => e.type,
        'type',
        ProfileMigrationFailureType.corruptedWordKeys,
      )),
    );
    // Данные не перезаписаны, версия схемы не дописана.
    expect(box.get('schemaVersion'), 3);
    expect(box.get(ProfileKeys.favorites), <String>[42]);
    expect(box.containsKey(kFavoritesV3BackupKey), isFalse);
  });

  test('пустая строка в списке — corruptedWordKeys', () async {
    final box = _FakeBox(<String, dynamic>{
      'schemaVersion': 3,
      ProfileKeys.repeats: <String>['  '],
    });
    await expectLater(
      migrateProfileBox(box),
      throwsA(isA<ProfileMigrationFailure>().having(
        (ProfileMigrationFailure e) => e.type,
        'type',
        ProfileMigrationFailureType.corruptedWordKeys,
      )),
    );
    expect(box.get('schemaVersion'), 3);
  });

  test('после миграции методы моста читают написания en', () async {
    final box = _FakeBox(Map<String, dynamic>.from(v3Profile));
    await migrateProfileBox(box);
    // Мост из profile_logic проверен в profile_logic-тестах; здесь
    // фиксируем контракты wordId-функций, на которых он построен.
    expect(isWordIdLike('1:cat'), isTrue);
    expect(isWordIdLike('cat'), isFalse);
    expect(enFromWordId('1:cat'), 'cat');
    expect(enFromWordId('cat'), isNull);
    expect(wordIdFor(1, '  Cat '), '1:cat');
  });
}

class _FakeBox {
  _FakeBox(this.data);

  final Map<String, dynamic> data;

  Object? get(String key) => data[key];

  bool containsKey(String key) => data.containsKey(key);

  Future<void> put(String key, Object? value) async {
    data[key] = value;
  }
}
