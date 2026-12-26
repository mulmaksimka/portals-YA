import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter/services.dart';

import '../../core/notifications/reminder_service.dart';
import '../../core/storage/profile_store.dart';
import '../../core/version.dart';
import 'backup/backup_section.dart';
import '../../core/diagnostics/diagnostic_log.dart';

/// Настройки: звук, озвучка слов, вибро-режим тени, гайд,
/// аккаунт и сведения о приложении.
///
/// Тумблеры держат собственное состояние (плюс сразу записывают в Hive):
/// ProfileStore не уведомляет о изменениях, поэтому экран перерисовывает
/// себя сам через setState — иначе переключатель визуально не двигался.
class SettingsScreen extends ConsumerStatefulWidget {
  const SettingsScreen({super.key});

  @override
  ConsumerState<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends ConsumerState<SettingsScreen> {
  bool _soundOn = true;
  bool _voiceOn = true;
  bool _shadowOn = true;
  bool _reminderOn = false;
  int _reminderHour = 20;
  int _reminderMinute = 0;

  @override
  void initState() {
    super.initState();
    final ProfileStore store = ref.read(profileStoreProvider);
    _soundOn = store.soundOn;
    _voiceOn = store.voiceOn;
    _shadowOn = store.shadowOn;
    _reminderOn = store.reminderOn;
    _reminderHour = store.reminderHour;
    _reminderMinute = store.reminderMinute;
  }

  Future<void> _showGuide(BuildContext context) async {
    await showDialog<void>(
      context: context,
      builder: (BuildContext context) => AlertDialog(
        title: const Text('Правила и гайд'),
        content: const SingleChildScrollView(
          child: Text(
            'Portals — игра-курс английского A1–C1.\n\n'
            '• Миры: выбирай мир на карте и проходи уроки — сессии и чек.\n'
            '• Тренировки в Деревне: Снайпер (реакция), Тень страха '
            '(устойчивость), Словоед (еда), Подземелье (лут за бой), '
            'Разведка (повторение по расписанию).\n'
            '• Босс-файт приходит раз в неделю за жетоном.\n'
            '• Словарь: отмечай слова звёздочкой и откладывай на '
            'повторение — мини-игра закрепит их.\n'
            '• Монеты и опыт копятся в Профиле, звёзды дают прогресс миров.',
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(),
            child: const Text('Понятно'),
          ),
        ],
      ),
    );
  }

  String _fmtTime() {
    String two(int value) => value.toString().padLeft(2, '0');
    return '${two(_reminderHour)}:${two(_reminderMinute)}';
  }

  /// Включение/выключение напоминания. Уведомления локальные (без push):
  /// телефон сам показывает их в заданное время. Настройка сохраняется
  /// сразу; запрос разрешения (Android 13+) и планирование идут фоново —
  /// системный диалог может открыться сколько угодно, тумблер не зависает.
  Future<void> _setReminder(bool value) async {
    final ProfileStore store = ref.read(profileStoreProvider);
    await store.setReminderOn(value);
    if (!mounted) return;
    setState(() => _reminderOn = value);
    // Платформенные вызовы (разрешение, планировщик) — вне пути UI:
    // система может отвечать сколько угодно, тумблер не ждёт их.
    if (value) {
      unawaited(_requestAndSchedule(store));
    } else {
      unawaited(ReminderService.instance.cancel());
    }
  }

  Future<void> _requestAndSchedule(ProfileStore store) async {
    final bool? granted = await ReminderService.instance.requestPermission();
    if (granted == false) {
      // Явный отказ: не включаем напоминалку и возвращаем тумблер.
      await store.setReminderOn(false);
      unawaited(ReminderService.instance.cancel());
      if (!mounted) return;
      setState(() => _reminderOn = false);
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
        content: Text('Разрешение на уведомления не выдано'),
      ));
      return;
    }
    await ReminderService.instance.scheduleDaily(
      hour: _reminderHour,
      minute: _reminderMinute,
    );
  }


  String _diagnosticsSubtitle() {
    final DiagnosticLog? log = ref.read(diagnosticLogProvider);
    if (log == null) {
      return 'Лог ошибок недоступен';
    }
    final DiagnosticRecord? last = log.getLast();
    if (last == null) {
      return 'Записей об ошибках нет';
    }
    return 'Последняя ошибка: ${last.time}';
  }

  Future<void> _showDiagnostics(BuildContext context) async {
    final DiagnosticLog? log = ref.read(diagnosticLogProvider);
    if (log == null) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
        content: Text('Диагностика недоступна в этой сборке'),
      ));
      return;
    }
    final DiagnosticRecord? last = log.getLast();
    await showDialog<void>(
      context: context,
      builder: (BuildContext context) => AlertDialog(
        title: const Text('Диагностика'),
        content: SizedBox(
          width: double.maxFinite,
          child: last == null
              ? const Text(
                  'Записей об ошибках нет — приложение работало без ошибок '
                  'отображения.')
              : SingleChildScrollView(
                  child: Text(last.asReport()),
                ),
        ),
        actions: <Widget>[
          if (last != null)
            TextButton(
              onPressed: () {
                Clipboard.setData(ClipboardData(text: last.asReport()));
                Navigator.of(context).pop();
              },
              child: const Text('Скопировать'),
            ),
          if (last != null)
            TextButton(
              onPressed: () async {
                await log.clear();
                if (!context.mounted) return;
                setState(() {});
                Navigator.of(context).pop();
              },
              child: const Text('Очистить'),
            ),
          TextButton(
            onPressed: () => Navigator.of(context).pop(),
            child: const Text('Закрыть'),
          ),
        ],
      ),
    );
  }

  Future<void> _pickTime(BuildContext context) async {
    final TimeOfDay? picked = await showTimePicker(
      context: context,
      initialTime: TimeOfDay(hour: _reminderHour, minute: _reminderMinute),
    );
    if (picked == null) return;
    if (!mounted) return;
    setState(() {
      _reminderHour = picked.hour;
      _reminderMinute = picked.minute;
    });
    await ref.read(profileStoreProvider).setReminderTime(
          picked.hour,
          picked.minute,
        );
    if (_reminderOn) {
      await ReminderService.instance.scheduleDaily(
        hour: picked.hour,
        minute: picked.minute,
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final TextTheme textTheme = Theme.of(context).textTheme;

    return Scaffold(
      appBar: AppBar(title: const Text('Настройки'), centerTitle: true),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(8, 8, 8, 24),
          children: [
            SwitchListTile(
              value: _soundOn,
              onChanged: (bool value) {
                setState(() => _soundOn = value);
                ref.read(profileStoreProvider).setSoundOn(value);
              },
              secondary: const Icon(Icons.volume_up_outlined),
              title: const Text('Звуки игры'),
            ),
            SwitchListTile(
              value: _voiceOn,
              onChanged: (bool value) {
                setState(() => _voiceOn = value);
                ref.read(profileStoreProvider).setVoiceOn(value);
              },
              secondary: const Icon(Icons.record_voice_over_outlined),
              title: const Text('Озвучка слов'),
            ),
            SwitchListTile(
              value: _shadowOn,
              onChanged: (bool value) {
                setState(() => _shadowOn = value);
                ref.read(profileStoreProvider).setShadowOn(value);
              },
              secondary: const Icon(Icons.nightlight_outlined),
              title: const Text('Тень страха'),
              subtitle: const Text('Страшный режим тренировки'),
            ),
            const Divider(),
            const SwitchListTile(
              value: false,
              onChanged: null,
              secondary: Icon(Icons.dark_mode_outlined),
              title: Text('Отключить хоррор-мир'),
              subtitle: Text('Мир ещё не открыт — настройка появится позже'),
            ),
            SwitchListTile(
              value: _reminderOn,
              onChanged: (bool value) {
                _setReminder(value);
              },
              secondary: const Icon(Icons.notifications_outlined),
              title: const Text('Ежедневное напоминание'),
              subtitle: Text('Напомнит потренироваться в ${_fmtTime()}'),
            ),
            if (_reminderOn)
              ListTile(
                leading: const Icon(Icons.schedule_outlined),
                title: const Text('Время напоминания'),
                trailing: Text(_fmtTime()),
                onTap: () => _pickTime(context),
              ),
            const Divider(),
            const Divider(),
            const ListTile(
              leading: Icon(Icons.backup_outlined),
              title: Text('Резервное копирование'),
              subtitle: Text('Копия прогресса в файл и обратно'),
            ),
            const BackupSection(),
            ListTile(
              leading: const Icon(Icons.auto_stories_outlined),
              title: const Text('Правила игры и гайд'),
              onTap: () => _showGuide(context),
            ),
            const ListTile(
              leading: Icon(Icons.account_circle_outlined),
              title: Text('Аккаунт'),
              subtitle: Text('Вход через Яндекс'),
            ),
            const ListTile(
              leading: Icon(Icons.info_outline),
              title: Text('О приложении'),
              subtitle: Text('Portals v$appVersion'),
            ),

            const Divider(),
            ListTile(
              leading: const Icon(Icons.bug_report_outlined),
              title: const Text('Диагностика'),
              subtitle: Text(_diagnosticsSubtitle()),
              onTap: () => _showDiagnostics(context),
            ),
            ListTile(
              leading: const Icon(Icons.article_outlined),
              title: const Text('Лицензии открытого ПО'),
              subtitle: const Text('Пакеты, шрифты и ассеты проекта'),
              onTap: () {
                Navigator.of(context).push(
                  MaterialPageRoute<void>(
                    builder: (BuildContext context) => const LicensePage(
                      applicationName: 'Portals',
                      applicationVersion: appVersion,
                    ),
                  ),
                );
              },
            ),
            const SizedBox(height: 16),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 8),
              child: Text(
                'Тема оформления и скины интерфейса появятся вместе с '
                'магазинчиком наград.',
                style: textTheme.bodySmall?.copyWith(color: Colors.white54),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
