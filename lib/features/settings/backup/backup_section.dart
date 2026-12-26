// Секция «Резервное копирование» на экране настроек (BKP-002).
//
// Последовательность импорта по ТЗ 3.1.20 (шаги 107–116):
// 107 выбор файла — BackupFileAdapter.pickBackup; 108–110 формат,
// размер, версия схемы, целостность — BackupService.summarize;
// 111 предварительный показ — диалог с BackupSummary; 112 подтверждение —
// диалог «Заменить профиль?»; 113 создание резервной копии текущего
// состояния — внутренний снапшот в памяти в BackupService.restoreFromJson
// (INV-010/011, зарегистрированное ограничение: память не защищает от
// завершения процесса между заменой и откатом); 114 применение; 115
// проверка результата; 116 восстановление при ошибке — откат внутри
// сервиса. Повреждённый файл не уничтожает действующий профиль:
// все сбои до записи перехватываются как GameFailure.

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/backup/backup_service.dart';
import '../../../core/game/game_failure.dart';
import '../../../core/version.dart';
import 'backup_file_adapter.dart';
import 'backup_providers.dart';

/// Секция резервного копирования: экспорт копии профиля в файл и
/// восстановление из файла с предпросмотром и подтверждением.
class BackupSection extends ConsumerStatefulWidget {
  const BackupSection({super.key});

  @override
  ConsumerState<BackupSection> createState() => _BackupSectionState();
}

class _BackupSectionState extends ConsumerState<BackupSection> {
  bool _busy = false;

  String _exportFileName() {
    final DateTime now = DateTime.now();
    String two(int value) => value.toString().padLeft(2, '0');
    return 'portals_backup_${now.year}${two(now.month)}${two(now.day)}_'
        '${two(now.hour)}${two(now.minute)}.json';
  }

  String _formatDate(DateTime value) {
    String two(int v) => v.toString().padLeft(2, '0');
    return '${two(value.day)}.${two(value.month)}.${value.year} '
        '${two(value.hour)}:${two(value.minute)}';
  }

  Future<void> _export() async {
    if (_busy) return;
    setState(() => _busy = true);
    final ScaffoldMessengerState messenger = ScaffoldMessenger.of(context);
    try {
      final BackupService service = ref.read(backupServiceProvider);
      final String json =
          await service.exportJson(appVersion: AppVersion.fullVersion);
      final String? savedTo = await ref
          .read(backupFileAdapterProvider)
          .saveBackup(fileName: _exportFileName(), content: json);
      if (savedTo == null) {
        // Пользователь отменил сохранение — без сообщения.
        return;
      }
      messenger.showSnackBar(
        SnackBar(content: Text('Копия сохранена: $savedTo')),
      );
    } on GameFailure catch (error) {
      messenger.showSnackBar(
        SnackBar(content: Text('Не удалось создать копию: ${error.message}')),
      );
    } on Object {
      messenger.showSnackBar(
        const SnackBar(content: Text('Не удалось сохранить файл')),
      );
    } finally {
      if (mounted) {
        setState(() => _busy = false);
      }
    }
  }

  Future<void> _restore() async {
    if (_busy) return;
    setState(() => _busy = true);
    final ScaffoldMessengerState messenger = ScaffoldMessenger.of(context);
    try {
      final BackupFilePayload? payload =
          await ref.read(backupFileAdapterProvider).pickBackup();
      if (payload == null) {
        // Выбор отменён — без сообщения.
        return;
      }
      final BackupService service = ref.read(backupServiceProvider);
      // Шаги 108–110: формат, размер, версия схемы, целостность.
      // Любое нарушение — GameFailure до показа диалога.
      final BackupSummary summary = service.summarize(payload.content);
      // INV-004: копия со схемой новее текущей — отказ ДО диалога
      // подтверждения: пользователь видит сообщение, диалог не открыт,
      // профиль не тронут (ТЗ 3.1.20, шаг 108–110).
      if (summary.metadata.schemaVersion >
          AppVersion.profileSchemaVersion) {
        messenger.showSnackBar(
          SnackBar(
            content: Text(
              'Не удалось восстановить копию: копия создана в более новой '
              'версии (${summary.metadata.schemaVersion}, текущая '
              '${AppVersion.profileSchemaVersion}). Обновите приложение.',
            ),
          ),
        );
        return;
      }
      if (!mounted) return;
      final bool? confirmed = await showDialog<bool>(
        context: context,
        builder: (BuildContext context) => AlertDialog(
          title: const Text('Заменить профиль копией?'),
          content: SingleChildScrollView(
            child: Text(
              'Файл: ${payload.name}\n'
              'Схема: v${summary.metadata.schemaVersion} · '
              'Приложение: ${summary.metadata.appVersion}\n'
              'Создано: ${_formatDate(summary.metadata.createdAt.toLocal())}\n'
              'Профиль: ${summary.metadata.profileId}…\n\n'
              'Монеты: ${summary.coins} · Опыт: ${summary.xp}\n'
              'Уроков пройдено: ${summary.lessonsCompleted}\n'
              'Записей в профиле: ${summary.keyCount}',
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(context).pop(false),
              child: const Text('Отмена'),
            ),
            TextButton(
              onPressed: () => Navigator.of(context).pop(true),
              child: const Text('Заменить профиль'),
            ),
          ],
        ),
      );
      if (confirmed != true) {
        return;
      }
      // Шаги 113–116: снапшот текущего состояния, замена, откат при ошибке.
      await service.restoreFromJson(payload.content);
      messenger.showSnackBar(
        SnackBar(content: Text('Профиль восстановлен из ${payload.name}')),
      );
    } on GameFailure catch (error) {
      messenger.showSnackBar(
        SnackBar(
          content: Text('Не удалось восстановить копию: ${error.message}'),
        ),
      );
    } on Object {
      messenger.showSnackBar(
        const SnackBar(content: Text('Не удалось прочитать файл')),
      );
    } finally {
      if (mounted) {
        setState(() => _busy = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        ListTile(
          leading: const Icon(Icons.save_outlined),
          title: const Text('Сохранить копию'),
          subtitle: const Text('Файл JSON со всем прогрессом'),
          onTap: _busy ? null : () => _export(),
        ),
        ListTile(
          leading: const Icon(Icons.restore_outlined),
          title: const Text('Восстановить копию'),
          subtitle: const Text('Заменит текущий профиль файлом копии'),
          onTap: _busy ? null : () => _restore(),
        ),
      ],
    );
  }
}
