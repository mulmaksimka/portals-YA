import 'profile_logic.dart';

/// Пара «ключ–значение» в оперативной памяти: та же семантика
/// отсутствующего ключа и значения по умолчанию, что у Hive.
class InMemoryKeyValueStorage implements ProfileKeyValueStore {
  final Map<String, dynamic> _data = <String, dynamic>{};

  @override
  dynamic get(String key, {dynamic defaultValue}) {
    final Object? value = _data[key];
    return value ?? defaultValue;
  }

  @override
  Future<void> put(String key, dynamic value) async {
    _data[key] = value;
  }

  @override
  Future<void> putAll(Map<String, dynamic> entries) async {
    _data.addAll(entries);
  }
}

/// Хранилище профиля в памяти — для тестов: быстро, без файлов
/// на диске и с той же бизнес-логикой, что и HiveProfileStore
/// (вся логика живёт в ProfileLogic). Прогресс живёт только до конца
/// теста — как и положено подстановке.
class InMemoryProfileStore extends ProfileLogic {
  InMemoryProfileStore() : super(InMemoryKeyValueStorage());
}
