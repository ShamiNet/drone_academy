// lib/services/notification_service.dart

import 'dart:convert';
import 'dart:typed_data';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/material.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:drone_academy/main.dart';
import 'package:drone_academy/services/api_service.dart';
import 'package:drone_academy/utils/app_notifications.dart';
import 'package:http/http.dart' as http;

@pragma('vm:entry-point')
Future<void> _firebaseMessagingBackgroundHandler(RemoteMessage message) async {
  debugPrint(
    "📩 [FCM Background] إشعار بالخلفية: ${message.notification?.title}",
  );
}

class NotificationService {
  static final NotificationService _instance = NotificationService._internal();
  factory NotificationService() => _instance;
  NotificationService._internal();

  final FirebaseMessaging _fcm = FirebaseMessaging.instance;
  final FlutterLocalNotificationsPlugin _localNotifications =
      FlutterLocalNotificationsPlugin();

  // 📳 نمط اهتزاز مكثف ومزدوج لحالات الطوارئ التكتيكية
  static final Int64List _urgentVibrationPattern = Int64List.fromList([
    0,
    600,
    200,
    600,
    200,
    1000,
    600,
    200,
    600,
    200,
    1000,
    600,
    200,
    600,
    200,
    1000,
    600,
    200,
    600,
    200,
    1000,
  ]);

  // 🚨 1. قناة الطوارئ والعمليات التكتيكية (النغمة المخصصة والاهتزاز المكثف)
  static final AndroidNotificationChannel
  _urgentChannel = AndroidNotificationChannel(
    'urgent_tactical_channel_v4',
    '🚨 بلاغات العمليات والنداءات العاجلة',
    description:
        'قناة البلاغات التكتيكية الطارئة وأوامر العمليات بصوت خاص واهتزاز مكثف',
    importance: Importance.max,
    playSound: true,
    sound: const RawResourceAndroidNotificationSound('tactical_alarm'),
    enableVibration: true,
    vibrationPattern: _urgentVibrationPattern,
    enableLights: true,
    ledColor: const Color(0xFFFF0000),
  );

  // 🔔 2. قناة الإشعارات والتعميمات العامة
  static const AndroidNotificationChannel _defaultChannel =
      AndroidNotificationChannel(
        'high_importance_channel_v2',
        '📢 التعميمات والواجبات اليومية',
        description: 'قناة إسناد المهام والاختبارات والتحديثات',
        importance: Importance.high,
        playSound: true,
        enableVibration: true,
      );

  void _navigateByRoute(String? route) {
    if (route == null || route.isEmpty) return;
    debugPrint("🚀 [FCM Nav] التوجيه التلقائي للمسار: $route");

    Future.delayed(const Duration(milliseconds: 500), () {
      navigatorKey.currentState?.pushNamed(route);
    });
  }

  Future<void> initNotifications({BuildContext? context}) async {
    await _fcm.requestPermission(
      alert: true,
      badge: true,
      sound: true,
      provisional: false,
    );

    const AndroidInitializationSettings androidSettings =
        AndroidInitializationSettings('@mipmap/launcher_icon');
    const InitializationSettings initSettings = InitializationSettings(
      android: androidSettings,
    );

    await _localNotifications.initialize(
      initSettings,
      onDidReceiveNotificationResponse: (NotificationResponse details) {
        _navigateByRoute(details.payload);
      },
    );

    // تسجيل وتحديث القنوات في نظام أندرويد
    final androidPlugin = _localNotifications
        .resolvePlatformSpecificImplementation<
          AndroidFlutterLocalNotificationsPlugin
        >();
    await androidPlugin?.createNotificationChannel(_urgentChannel);
    await androidPlugin?.createNotificationChannel(_defaultChannel);

    FirebaseMessaging.onBackgroundMessage(_firebaseMessagingBackgroundHandler);

    await _fcm.setForegroundNotificationPresentationOptions(
      alert: true,
      badge: true,
      sound: true,
    );

    // 1️⃣ استلام الإشعار والتطبيق مفتوح (Foreground)
    FirebaseMessaging.onMessage.listen((RemoteMessage message) {
      final notification = message.notification;
      if (notification != null) {
        final priority = message.data['priority'] ?? 'high';
        final route = message.data['actionRoute'] ?? '/notifications';
        final isUrgent = priority == 'urgent';

        _localNotifications.show(
          notification.hashCode,
          notification.title,
          notification.body,
          NotificationDetails(
            android: AndroidNotificationDetails(
              isUrgent ? _urgentChannel.id : _defaultChannel.id,
              isUrgent ? _urgentChannel.name : _defaultChannel.name,
              channelDescription: isUrgent
                  ? _urgentChannel.description
                  : _defaultChannel.description,
              importance: isUrgent ? Importance.max : Importance.high,
              priority: isUrgent ? Priority.max : Priority.high,
              icon: '@mipmap/launcher_icon',
              playSound: true,
              sound: isUrgent
                  ? const RawResourceAndroidNotificationSound('tactical_alarm')
                  : null,
              enableVibration: true,
              vibrationPattern: isUrgent ? _urgentVibrationPattern : null,
              color: isUrgent ? Colors.red : const Color(0xFFFF9800),
            ),
          ),
          payload: route,
        );

        if (context != null && context.mounted) {
          if (isUrgent) {
            AppNotifications.showError(
              context,
              "🚨 ${notification.title}: ${notification.body}",
            );
          } else {
            AppNotifications.showInfo(
              context,
              "${notification.title}: ${notification.body}",
            );
          }
        }
      }
    });

    // 2️⃣ فتح التطبيق بالنقر على الإشعار عندما كان في الخلفية (Background)
    FirebaseMessaging.onMessageOpenedApp.listen((RemoteMessage message) {
      final route = message.data['actionRoute'] ?? '/notifications';
      _navigateByRoute(route);
    });

    // 3️⃣ فتح التطبيق بالنقر على الإشعار عندما كان مغلقاً تماماً (Terminated)
    _fcm.getInitialMessage().then((RemoteMessage? message) {
      if (message != null) {
        final route = message.data['actionRoute'] ?? '/notifications';
        _navigateByRoute(route);
      }
    });

    final token = await _fcm.getToken();
    if (token != null) _syncTokenWithServer(token);
    _fcm.onTokenRefresh.listen((newToken) => _syncTokenWithServer(newToken));
  }

  Future<void> _syncTokenWithServer(String token) async {
    final user = ApiService.currentUser;
    final uid = user?['uid'] ?? user?['id'];
    if (uid == null) return;

    try {
      final baseUrl = ApiService().baseUrl;
      await http.post(
        Uri.parse('$baseUrl/users'),
        headers: {'Content-Type': 'application/json'},
        body: json.encode({
          'uid': uid,
          'fcmToken': token,
          'requester': {'uid': uid, 'role': user?['role']},
        }),
      );
    } catch (e) {
      debugPrint("Token sync error: $e");
    }
  }
}
