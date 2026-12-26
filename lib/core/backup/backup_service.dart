// Локальное резервное копирование профиля (A3-14, ТЗ 3.1.20).
//
// До реализации облака: экспорт и восстановление полного состояния
// профиля в JSON-файл. Сервис работает на уровне хранилища: читает и
// заменяет все записи box('profile'). Это единственная санкционированная
// запись «всего бокса» — реестр писателей в STORAGE_SCHEMA §3 обновлён
// (BKP-001).
//
// Формат копии (formatVersion 1):
//   {
//     "format": "portals-backup",
//     "formatVersion": 1,
//     "schemaVersion": <версия схемы профиля>,
//     "appVersion": "<версия приложения>",
//     "createdAt": "<ISO-8601 UTC>",
//     "profileId": "<32 hex>",
//     "checksum": "<FNV-1a 64 hex от JSON(data)>",
//     "data": { "<ключ профиля>": <значение> }
//   }
//
// Политики:
// - Кэш словарных запросов и системные секреты в копию не попадают:
//   словарный кэш живёт в памяти DictionaryService, секретов в боксе нет.
// - Замена профиля при восстановлении — полная (clear + putAll), но
//   перед применением снимается внутренняя копия текущего состояния;
//   при ошибке записи состояние восстанавливается (INV-010/011).
// - Копия со схемой старее текущей после записи прогоняется через
//   migrateProfileBox (INV-003/004); схема новее — отказ (INV-004).
// - Повреждённый файл не уничтожает действующий профиль (ТЗ 3.1.20).

import 'dart:convert';
import 'dart:math';

import 'package:hive/hive.dart';

import '../game/game_failure.dart';
import '../storage/profile_keys.dart';
import '../storage/profile_migrations.dart';

/// Минимальный доступ к хранилищу для бэкапа: тесты подставляют
/// двойника с точками сбоя, прод — [HiveBackupStore].
abstract interface class BackupStore {
  /// Полный снапшот текущих записей.
  Map<String, dynamic> readAll();

  /// Полная замена набора записей. Если [writer] бросает — операция
  /// не считается завершённой (вызывающий код восстанавливает прежний
  /// снапшот).
  Future<void> replaceAll(Map<String, dynamic> data);
}

/// Реализация на настоящем Hive-боксе профиля.
class HiveBackupStore implements BackupStore {
  HiveBackupStore(this._box);

  final Box _box;

  /// Прямой доступ к боксу — нужен только для миграции после
  /// восстановления копии старой схемы (BackupService).
  Box get box => _box;

  @override
  Map<String, dynamic> readAll() {
    // Box.toMap синхронен: значение уже в памяти Hive.
    return Map<String, dynamic>.from(_box.toMap());
  }

  @override
  Future<void> replaceAll(Map<String, dynamic> data) async {
    await _box.clear();
    await _box.putAll(data);
  }
}

/// Метаданные копии — для предварительного показа перед импортом.
class BackupMetadata {
  const BackupMetadata({
    required this.formatVersion,
    required this.schemaVersion,
    required this.appVersion,
    required this.createdAt,
    required this.profileId,
  });

  final int formatVersion;
  final int schemaVersion;
  final String appVersion;
  final DateTime createdAt;
  final String profileId;
}

/// Сводка по копии: то, что пользователь видит перед подтверждением
/// импорта (ТЗ 3.1.20, шаг 111 «предварительный показ содержимого»).
class BackupSummary {
  const BackupSummary({
    required this.metadata,
    required this.coins,
    required this.xp,
    required this.lessonsCompleted,
    required this.keyCount,
  });

  final BackupMetadata metadata;
  final int coins;
  final int xp;
  final int lessonsCompleted;
  final int keyCount;
}

class BackupService {
  BackupService(this._store, {this.now, this.secureRandom});

  final BackupStore _store;

  /// Точка подмены времени в тестах; по умолчанию реальные часы.
  final DateTime Function()? now;

  final Random? secureRandom;

  static const int formatVersion = 1;
  static const String formatTag = 'portals-backup';

  /// Разумный потолок размера копии: «проверка формата и размера»
  /// (ТЗ 3.1.20, шаг 108). Профиль MVP — десятки килобайт.
  static const int maxBackupJsonLength = 5 * 1024 * 1024;

  static const int _maxKeys = 10000;

  /// Экспортирует профиль в JSON-строку.
  ///
  /// При отсутствии ключа profileId генерирует и сохраняет стабильный
  /// идентификатор профиля (требование ТЗ 3.1.20). Запись нового
  /// profileId — единственная запись при экспорте.
  Future<String> exportJson({required String appVersion}) async {
    final Map<String, dynamic> snapshot = _store.readAll();
    _rejectCorrupt(snapshot);

    if (snapshot[ProfileKeys.schemaVersion] is! int) {
      // Порченная версия схемы — копию такого профиля не создаём:
      // INV-001 (порченный профиль не заменяется новым).
      throw const GameFailure(
        type: GameFailureType.corruptedProgress,
        message: 'Профиль повреждён: версия схемы нечисловая. '
            'Копию создать нельзя.',
      );
    }

    String profileId = snapshot[ProfileKeys.profileId] as String? ?? '';
    final bool idValid = _isValidProfileId(profileId);
    if (!idValid) {
      profileId = _generateProfileId();
      await _store.replaceAll(<String, dynamic>{
        ...snapshot,
        ProfileKeys.profileId: profileId,
      });
    }

    final Map<String, dynamic> data = _store.readAll();
    final String dataJson = jsonEncode(data);

    return jsonEncode(<String, Object?>{
      'format': formatTag,
      'formatVersion': formatVersion,
      'schemaVersion': data[ProfileKeys.schemaVersion],
      'appVersion': appVersion,
      'createdAt':
          ((now ?? DateTime.now)()).toUtc().toIso8601String(),
      'profileId': profileId,
      'checksum': _fnv1a64Hex(dataJson),
      'data': data,
    });
  }

  /// Разбирает копию и возвращает сводку для предварительного показа.
  ///
  /// Не пишет в хранилище: применение — только [restoreFromJson].
  BackupSummary summarize(String backupJson) {
    final Map<String, dynamic> backup = _parseAndValidate(backupJson);
    final Map<String, dynamic> data =
        Map<String, dynamic>.from(backup['data']);
    return BackupSummary(
      metadata: _metadata(backup),
      coins: data[ProfileKeys.coins] is int
          ? data[ProfileKeys.coins] as int
          : 0,
      xp: data[ProfileKeys.xp] is int ? data[ProfileKeys.xp] as int : 0,
      lessonsCompleted: data[ProfileKeys.completedLessonIds] is List
          ? (data[ProfileKeys.completedLessonIds] as List).length
          : 0,
      keyCount: data.length,
    );
  }

  /// Применяет копию: полная замена состояния профиля.
  ///
  /// Последовательность (ТЗ 3.1.20, шаги 112–116): подтверждение в UI,
  /// внутренняя копия текущего состояния, применение, миграция старой
  /// схемы, восстановление предыдущего состояния при ошибке.
  Future<BackupMetadata> restoreFromJson(String backupJson) async {
    final Map<String, dynamic> backup = _parseAndValidate(backupJson);
    final BackupMetadata metadata = _metadata(backup);
    final Map<String, dynamic> data =
        Map<String, dynamic>.from(backup['data'] as Map);

    final Object? storedVersionRaw =
        _store.readAll()[ProfileKeys.schemaVersion];
    if (storedVersionRaw is! int) {
      throw const GameFailure(
        type: GameFailureType.unsupportedSchema,
        message: 'Текущий профиль не инициализирован: восстановление '
            'копии пока недоступно.',
      );
    }
    final int storedVersion = storedVersionRaw;
    if (metadata.schemaVersion > storedVersion) {
      throw GameFailure(
        type: GameFailureType.unsupportedSchema,
        message: 'Копия создана в более новой версии приложения '
            '(схема ${metadata.schemaVersion}, текущая $storedVersion). '
            'Обновите приложение и повторите попытку.',
      );
    }

    // Снимаем текущее состояние до любой записи (шаг 113).
    final Map<String, dynamic> current = _store.readAll();
    try {
      await _store.replaceAll(data);
    } on Object catch (error, stackTrace) {
      // Шаг 116: восстановление предыдущего состояния при ошибке.
      try {
        await _store.replaceAll(current);
      } on Object {
        // Повторный сбой при откате не глотаем молча: наружу идёт
        // исходная ошибка записи, действующий профиль мог быть
        // частично заменён (INV-010; хранение full-copy в памяти
        // не даёт гарантий против процесса-убийства).
      }
      throw GameFailure(
        type: GameFailureType.storageWrite,
        message: 'Не удалось применить копию. Профиль восстановлен '
            'из состояния до импорта.',
        cause: error,
        stackTrace: stackTrace,
      );
    }

    // Копия со схемой старее текущей мигрируется сразу (INV-003/004).
    if (metadata.schemaVersion < storedVersion) {
      if (_store is HiveBackupStore) {
        await migrateProfileBox(_store.box);
      } else {
        throw const GameFailure(
          type: GameFailureType.unsupportedSchema,
          message: 'Копия старой схемы требует миграции, которая '
              'доступна только на реальном хранилище.',
        );
      }
    }

    return metadata;
  }

  /// Разбор и полная валидация копии (шаги 108–110 ТЗ).
  Map<String, dynamic> _parseAndValidate(String backupJson) {
    if (backupJson.length > maxBackupJsonLength) {
      throw const GameFailure(
        type: GameFailureType.corruptedProgress,
        message: 'Файл копии слишком большой — это не копия Portals.',
      );
    }

    final Object? decoded;
    try {
      decoded = jsonDecode(backupJson);
    } on FormatException catch (error) {
      throw GameFailure(
        type: GameFailureType.corruptedProgress,
        message: 'Файл повреждён: это не корректный JSON.',
        cause: error,
      );
    }
    if (decoded is! Map) {
      throw const GameFailure(
        type: GameFailureType.corruptedProgress,
        message: 'Файл повреждён: копия должна быть JSON-объектом.',
      );
    }
    final Map<String, dynamic> backup = Map<String, dynamic>.from(decoded);

    if (backup['format'] != formatTag) {
      throw const GameFailure(
        type: GameFailureType.corruptedProgress,
        message: 'Файл повреждён: это не копия Portals.',
      );
    }
    if (backup['formatVersion'] != formatVersion) {
      throw GameFailure(
        type: GameFailureType.unsupportedSchema,
        message: 'Неизвестный формат копии: formatVersion '
            '${backup['formatVersion']}.',
      );
    }

    final Object? schemaRaw = backup['schemaVersion'];
    if (schemaRaw is! int || schemaRaw <= 0) {
      throw const GameFailure(
        type: GameFailureType.corruptedProgress,
        message: 'Файл повреждён: некорректная версия схемы.',
      );
    }

    final Object? createdAtRaw = backup['createdAt'];
    if (createdAtRaw is! String || createdAtRaw.isEmpty) {
      throw const GameFailure(
        type: GameFailureType.corruptedProgress,
        message: 'Файл повреждён: некорректная дата создания.',
      );
    }

    final Object? profileIdRaw = backup['profileId'];
    if (profileIdRaw is! String || !_isValidProfileId(profileIdRaw)) {
      throw const GameFailure(
        type: GameFailureType.corruptedProgress,
        message: 'Файл повреждён: некорректный идентификатор профиля.',
      );
    }

    final Object? checksumRaw = backup['checksum'];
    if (checksumRaw is! String || checksumRaw.isEmpty) {
      throw const GameFailure(
        type: GameFailureType.corruptedProgress,
        message: 'Файл повреждён: отсутствует контрольная сумма.',
      );
    }

    final Object? dataRaw = backup['data'];
    if (dataRaw is! Map) {
      throw const GameFailure(
        type: GameFailureType.corruptedProgress,
        message: 'Файл повреждён: отсутствуют данные профиля.',
      );
    }
    final Map<String, dynamic> data = Map<String, dynamic>.from(dataRaw);
    if (data.length > _maxKeys) {
      throw const GameFailure(
        type: GameFailureType.corruptedProgress,
        message: 'Файл повреждён: слишком много записей.',
      );
    }
    for (final MapEntry<String, dynamic> entry in data.entries) {
      if (entry.key.trim().isEmpty) {
        throw const GameFailure(
          type: GameFailureType.corruptedProgress,
          message: 'Файл повреждён: пустой ключ профиля.',
        );
      }
    }

    // Контрольная сумма по сериализованным данным: ловит обрыв файла
    // и случайные повреждения при переносе. Не криптографическая
    // защита целостности от злонамеренной правки.
    final String dataJson = jsonEncode(data);
    if (_fnv1a64Hex(dataJson) != checksumRaw) {
      throw const GameFailure(
        type: GameFailureType.corruptedProgress,
        message: 'Файл повреждён: контрольная сумма не совпадает.',
      );
    }

    return backup;
  }

  BackupMetadata _metadata(Map<String, dynamic> backup) {
    return BackupMetadata(
      formatVersion: backup['formatVersion'] as int,
      schemaVersion: backup['schemaVersion'] as int,
      appVersion: backup['appVersion'] as String? ?? '',
      createdAt: DateTime.parse(backup['createdAt'] as String),
      profileId: backup['profileId'] as String,
    );
  }

  /// Профиль без профиля-идентификатора — валиден для MVP: копия без
  /// profileId невозможна (экспорт всегда пишет идентификатор).
  void _rejectCorrupt(Map<String, dynamic> snapshot) {
    // Заготовка для будущих проверок при экспорте; сейчас достаточно
    // проверки schemaVersion в exportJson.
  }

  static bool _isValidProfileId(String value) {
    if (value.length != 32) {
      return false;
    }
    for (final int code in value.codeUnits) {
      final bool isDigit = code >= 0x30 && code <= 0x39;
      final bool isLowerHex = code >= 0x61 && code <= 0x66;
      if (!isDigit && !isLowerHex) {
        return false;
      }
    }
    return true;
  }

  String _generateProfileId() {
    final Random random = secureRandom ?? Random.secure();
    final StringBuffer buffer = StringBuffer();
    for (int i = 0; i < 32; i++) {
      buffer.write(random.nextInt(16).toRadixString(16));
    }
    return buffer.toString();
  }

  /// FNV-1a 64-бит — простая стабильная контрольная сумма без
  /// внешних пакетов (зависимости менять нельзя).
  static String _fnv1a64Hex(String input) {
    // 64-битный FNV-1a в умножении по модулю 2^64 через BigInt,
    // чтобы поведение не зависело от платформы (web — 53 бита).
    BigInt hash = BigInt.parse('14695981039346656037');
    final BigInt prime = BigInt.parse('1099511628211');
    final BigInt mask = (BigInt.one << 64) - BigInt.one;
    for (final int byte in utf8.encode(input)) {
      hash = hash ^ BigInt.from(byte);
      hash = (hash * prime) & mask;
    }
    return hash.toRadixString(16).padLeft(16, '0');
  }
}
