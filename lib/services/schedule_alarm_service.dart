import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:timezone/data/latest_all.dart' as tz;
import 'package:timezone/timezone.dart' as tz;
import 'package:drone_academy/models/daily_schedule_model.dart';

class ScheduleAlarmService {
  static final ScheduleAlarmService _instance =
      ScheduleAlarmService._internal();
  factory ScheduleAlarmService() => _instance;
  ScheduleAlarmService._internal();

  final FlutterLocalNotificationsPlugin _notifications =
      FlutterLocalNotificationsPlugin();

  Future<void> init() async {
    tz.initializeTimeZones();
    const initSettings = InitializationSettings(
      android: AndroidInitializationSettings('@mipmap/launcher_icon'),
      iOS: DarwinInitializationSettings(
        requestAlertPermission: true,
        requestSoundPermission: true,
      ),
    );
    await _notifications.initialize(settings: initSettings);
  }

  Future<void> syncAlarms(List<DailyScheduleItem> items) async {
    await _notifications.cancelAll();
    for (final item in items) {
      final eventStart = item.startDateTime;
      if (eventStart == null) continue;
      final reminderTime = eventStart.subtract(
        Duration(minutes: item.remindMinutesBefore),
      );

      if (reminderTime.isAfter(DateTime.now())) {
        final tzTime = tz.TZDateTime.from(reminderTime, tz.local);
        const androidDetails = AndroidNotificationDetails(
          'daily_schedule_channel',
          'تنبيهات البرنامج اليومي',
          importance: Importance.max,
          priority: Priority.high,
          playSound: true,
          enableVibration: true,
        );
        await _notifications.zonedSchedule(
          id: item.id.hashCode,
          title: "⏰ اقتراب موعد: ${item.title}",
          body: "يبدأ في [${item.location}].",
          scheduledDate: tzTime,
          notificationDetails: const NotificationDetails(
            android: androidDetails,
          ),
          androidScheduleMode: AndroidScheduleMode.exactAllowWhileIdle,
        );
      }
    }
  }
}
