/// Реестр очередей операций профиля (INC-044, файл №8).
///
/// Общая очередь для всех компонентов, использующих один и тот же
/// объект хранилища. Для Hive идентификатором служит объект Box
/// (HiveProfileStore создаётся над одним Box в нескольких местах —
/// RISK-008), для in-memory — объект внутреннего KV-хранилища.
///
/// Важно: нельзя создавать ProfileOperationQueue в каждом экземпляре
/// сервиса. Сериализация гарантируется только при одном экземпляре
/// очереди на один объект хранилища; гарантия ограничена одним
/// isolate и идентичностью объекта storageIdentity.
library;

import 'profile_operation_queue.dart';

abstract final class ProfileOperationRegistry {
  /// Слабые ссылки: очередь живёт, пока жив идентификатор хранилища
  /// (Box), и не удерживает устаревшие объекты.
  static final Expando<ProfileOperationQueue> _queues =
      Expando<ProfileOperationQueue>('portals_profile_operations');

  static ProfileOperationQueue forStorage(Object storageIdentity) {
    final ProfileOperationQueue? existing = _queues[storageIdentity];
    if (existing != null) {
      return existing;
    }
    final ProfileOperationQueue created = ProfileOperationQueue();
    _queues[storageIdentity] = created;
    return created;
  }
}
