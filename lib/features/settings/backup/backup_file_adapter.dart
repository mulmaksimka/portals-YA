// Файловый слой резервного копирования (BKP-002, ТЗ 3.1.20).
//
// Абстракция платформенных диалогов: настоящая реализация использует
// пакет file_picker (выбор/сохранение файла средствами системы).
// Виджет-тесты подменяют адаптер провайдером — платформенные каналы
// в тестовый контекст не поднимаются (приоритет: тестируемость).

import 'dart:convert';
import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';

/// Содержимое выбранного файла копии.
class BackupFilePayload {
  const BackupFilePayload({required this.name, required this.content});

  /// Имя выбранного файла (для сообщений пользователю).
  final String name;

  /// Текстовое содержимое копии (UTF-8).
  final String content;
}

/// Точка входа файлового слоя для UI резервного копирования.
abstract interface class BackupFileAdapter {
  /// Сохраняет копию в файл, выбранный пользователем.
  /// Возвращает имя/путь сохранённого файла или null, если пользователь
  /// отменил диалог. При ошибке записи бросает исключение.
  Future<String?> saveBackup({
    required String fileName,
    required String content,
  });

  /// Открывает диалог выбора файла копии.
  /// Возвращает содержимое файла или null, если выбор отменён.
  Future<BackupFilePayload?> pickBackup();
}

/// Реализация на пакете file_picker.
class FilePickerBackupAdapter implements BackupFileAdapter {
  const FilePickerBackupAdapter();

  @override
  Future<String?> saveBackup({
    required String fileName,
    required String content,
  }) async {
    final Uint8List bytes = Uint8List.fromList(utf8.encode(content));
    // jsonEncode даёт только UTF-8/ASCII — mimeType фиксированный.
    final Uri? uri = await FilePicker.saveFile(
      fileName: fileName,
      bytes: bytes,
      mimeType: 'application/json',
    );
    return uri?.toFilePath();
  }

  @override
  Future<BackupFilePayload?> pickBackup() async {
    final PlatformFile? file = await FilePicker.pickFile(
      type: FileType.custom,
      allowedExtensions: const <String>['json'],
    );
    if (file == null) {
      return null;
    }
    // Некорректная кодировка — контролируемый сбой чтения (UTF-8
    // без allowMalformed), его ловит вызывающий поток UI.
    final String content = utf8.decode(await file.readAsBytes());
    return BackupFilePayload(name: file.name, content: content);
  }
}
