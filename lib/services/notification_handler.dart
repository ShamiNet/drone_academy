// lib/services/notification_handler.dart

import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:drone_academy/utils/app_notifications.dart';
import 'package:flutter/material.dart';

class NotificationHandler {
  static final NotificationHandler _instance = NotificationHandler._internal();
  factory NotificationHandler() => _instance;
  NotificationHandler._internal();

  final FirebaseMessaging _fcm = FirebaseMessaging.instance;

  Future<void> initialize(BuildContext context) async {
    // 1. طلب التصاريح الأمنية للإشعارات
    NotificationSettings settings = await _fcm.requestPermission(
      alert: true,
      badge: true,
      sound: true,
    );

    if (settings.authorizationStatus == AuthorizationStatus.authorized) {
      // ✅ التعديل الصحيح والمطابق للحزمة
      debugPrint('🔔 [FCM] تم تفعيل نظام التصاريح بنجاح.');
    }

    // 2. معالجة الإشعارات أثناء فتح التطبيق (Foreground)
    FirebaseMessaging.onMessage.listen((RemoteMessage message) {
      if (message.notification != null && context.mounted) {
        AppNotifications.showInfo(
          context,
          '${message.notification!.title}: ${message.notification!.body}',
        );
      }
    });

    // 3. معالجة الإشعارات عند الضغط عليها لفتح التطبيق من الخلفية
    FirebaseMessaging.onMessageOpenedApp.listen((RemoteMessage message) {
      debugPrint(
        '📩 [FCM] تم فتح التطبيق عبر الإشعار التكتيكي: ${message.data}',
      );
      // يمكنك هنا التوجيه مباشرة لشاشة الواجبات '/my_tasks' إن لزم الأمر
    });
  }
}
