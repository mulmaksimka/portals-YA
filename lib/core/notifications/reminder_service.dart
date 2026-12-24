import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:timezone/data/latest_all.dart' as tzdata;
import 'package:timezone/timezone.dart' as tz;

/// Ежедневное напоминание о тренировке — локальное уведомление (без push).
/// Работает офлайн: телефон сам поднимает будильник в заданное время.
///
/// Все ошибки глотаются: напоминание — бонус, игра не должна падать,
/// если на устройстве нет платформенной поддержки уведомлений.
class ReminderService {
  ReminderService._();
  static final ReminderService instance = ReminderService._();

  static const int _id = 1;
  static const String _channelId = 'daily_reminder';
  static const String _channelName = 'Напоминание о тренировке';

  final FlutterLocalNotificationsPlugin _plugin =
      FlutterLocalNotificationsPlugin();
  bool _ready = false;

  Future<void> _ensureInit() async {
    if (_ready) return;
    try {
      tzdata.initializeTimeZones();
      const AndroidInitializationSettings android =
          AndroidInitializationSettings('@mipmap/ic_launcher');
      await _plugin.initialize(const InitializationSettings(android: android));
      _ready = true;
    } catch (_) {
      // Без платформенной поддержки (например, в тестах) — просто тихо.
    }
  }

  /// Просит разрешение показывать уведомления (Android 13+).
  /// Возвращает true/false, если ответ известен; null — ответ получить
  /// не удалось (например, тестовая среда) — решение за вызывающим.
  Future<bool?> requestPermission() async {
    try {
      final AndroidFlutterLocalNotificationsPlugin? impl =
          _plugin.resolvePlatformSpecificImplementation<
              AndroidFlutterLocalNotificationsPlugin>();
      return await impl?.requestNotificationsPermission();
    } catch (_) {
      return null;
    }
  }

  /// Планирует ежедневное напоминание на [hour]:[minute] по местному
  /// времени. Каждый вызов — перепланирование, поэтому напоминание
  /// всегда актуально и восстанавливается после перезапуска приложения.
  Future<void> scheduleDaily({required int hour, required int minute}) async {
    await _ensureInit();
    try {
      await _plugin.cancel(_id);
      // Часовой пояс устройства учитываем через текущее смещение:
      // в России нет перевода часов, поэтому смещение постоянно.
      final DateTime nowLocal = DateTime.now();
      final Duration offset = nowLocal.timeZoneOffset;
      final DateTime nextLocal = DateTime.utc(
        nowLocal.year,
        nowLocal.month,
        nowLocal.day,
        hour,
        minute,
      );
      DateTime next = nextLocal.subtract(offset);
      if (!next.isAfter(nowLocal.toUtc())) {
        next = next.add(const Duration(days: 1));
      }
      await _plugin.zonedSchedule(
        _id,
        'Порталы ждут тебя!',
        'Заходи на тренировку — сохрани серию дней.',
        tz.TZDateTime.from(next, tz.UTC),
        const NotificationDetails(
          android: AndroidNotificationDetails(
            _channelId,
            _channelName,
            channelDescription: 'Ежедневное напоминание о тренировке',
            importance: Importance.defaultImportance,
            priority: Priority.defaultPriority,
          ),
        ),
        androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
        uiLocalNotificationDateInterpretation:
            UILocalNotificationDateInterpretation.absoluteTime,
        matchDateTimeComponents: DateTimeComponents.time,
      );
    } catch (_) {
      // Молча: заставка напоминания лучше, чем падение игры.
    }
  }

  Future<void> cancel() async {
    try {
      await _plugin.cancel(_id);
    } catch (_) {
      // Молча.
    }
  }
}
