import 'profile_logic.dart';

/// Пара «ключ–значение» в оперативной памяти: та же семантика
/// отсутствующего ключа и значения по умолчанию, что у Hive.
///
/// Колбэки [failOnGet] и [failOnPut] — точки имитации сбоя для
/// тестов надёжности (INC-042, M42-13..17): они вызываются перед
/// операцией и могут бросить исключение (тип выбирает тест), после
/// чего операция не выполняется.
class InMemoryKeyValueStorage implements ProfileKeyValueStore {
  InMemoryKeyValueStorage();

  final Map<String, dynamic> _data = <String, dynamic>{};

  /// Вызывается перед каждым get; может бросить исключение.
  void Function(String key)? failOnGet;

  /// Вызывается перед каждым put/putAll; может бросить исключение.
  void Function(String key)? failOnPut;

  @override
  dynamic get(String key, {dynamic defaultValue}) {
    failOnGet?.call(key);
    // Как в Hive: явное null-значение существующего ключа возвращается
    // как есть, а не заменяется defaultValue (INC-043 — различаем
    // «ключа нет» и «ключ со значением null»).
    if (_data.containsKey(key)) {
      return _data[key];
    }
    return defaultValue;
  }

  @override
  bool containsKey(String key) {
    // Проверка наличия ключа подчиняется той же политике имитации
    // сбоя чтения, что и get (INC-043): тест управляет сбоями через
    // один колбэк failOnGet.
    failOnGet?.call(key);
    return _data.containsKey(key);
  }

  @override
  Future<void> put(String key, dynamic value) async {
    failOnPut?.call(key);
    _data[key] = value;
  }

  @override
  Future<void> putAll(Map<String, dynamic> entries) async {
    for (final String key in entries.keys) {
      failOnPut?.call(key);
    }
    _data.addAll(entries);
  }
}

/// Хранилище профиля в памяти — для тестов: быстро, без файлов
/// на диске и с той же бизнес-логикой, что и HiveProfileStore
/// (вся логика живёт в ProfileLogic). Прогресс живёт только до конца
/// теста — как и положено подстановке.
class InMemoryProfileStore extends ProfileLogic {
  final InMemoryKeyValueStorage kv;

  // В инициализаторе нельзя ссылаться на поле экземпляра (super(kv)
  // против поля kv) — ошибка компиляции (PRE-043-002). Перенаправляем:
  // один экземпляр хранилища одновременно передаётся полю и родителю.
  InMemoryProfileStore() : this._(InMemoryKeyValueStorage());

  InMemoryProfileStore._(InMemoryKeyValueStorage storage)
    : kv = storage,
      super(storage, storageIdentity: storage);

  /// Точка сбоя чтения: тест присваивает колбэк, бросающий исключение.
  set failOnGet(void Function(String key)? value) => kv.failOnGet = value;

  /// Точка сбоя записи: тест присваивает колбэк, бросающий исключение.
  set failOnPut(void Function(String key)? value) => kv.failOnPut = value;
}
