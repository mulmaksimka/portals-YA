import 'package:hive_flutter/hive_flutter.dart';

import 'profile_logic.dart';

/// Пара «ключ–значение» поверх открытого Hive-бокса.
class HiveKeyValueStorage implements ProfileKeyValueStore {
  HiveKeyValueStorage(this._box);

  final Box _box;

  @override
  dynamic get(String key, {dynamic defaultValue}) =>
      _box.get(key, defaultValue: defaultValue);

  @override
  Future<void> put(String key, dynamic value) => _box.put(key, value);

  @override
  Future<void> putAll(Map<String, dynamic> entries) => _box.putAll(entries);
}

/// Хранилище профиля игрока на Hive: данные хранятся локально,
/// на устройстве. Единственная реализация, которую использует
/// само приложение.
class HiveProfileStore extends ProfileLogic {
  HiveProfileStore(Box box) : super(HiveKeyValueStorage(box));
}
