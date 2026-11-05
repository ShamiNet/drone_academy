import 'dart:async';
import 'package:firebase_auth/firebase_auth.dart';
import 'dart:typed_data';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/material.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:drone_academy/main.dart';
import 'package:drone_academy/services/api_service.dart';
import 'package:drone_academy/utils/app_notifications.dart';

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

  FirebaseMessaging get _fcm => FirebaseMessaging.instance;
  final FlutterLocalNotificationsPlugin _localNotifications =
      FlutterLocalNotificationsPlugin();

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

  static const AndroidNotificationChannel _defaultChannel =
      AndroidNotificationChannel(
        'high_importance_channel_v2',
        '📢 التعميمات والواجبات اليومية',
        description: 'قناة إسناد المهام والاختبارات والتحديثات',
        importance: Importance.high,
        playSound: true,
        enableVibration: true,
      );

  Future<void>? _initialization;
  bool _signingOut = false;
  bool _navigationReady = false;
  Timer? _navigationTimer;

  void markNavigationReady() {
    _navigationReady = true;
  }

  Future<void> syncCurrentSession() async {
    try {
      if (ApiService.currentUser != null &&
          FirebaseAuth.instance.currentUser != null) {
        _signingOut = false;
      }
      if (_signingOut || FirebaseAuth.instance.currentUser == null) return;
      final token = await _fcm.getToken();
      if (token != null) await _syncTokenWithServer(token);
    } catch (error) {
      debugPrint('Notification registration unavailable: $error');
    }
  }

  Future<void> detachCurrentSession() async {
    _signingOut = true;
    _navigationReady = false;
    _navigationTimer?.cancel();
    try {
      final uid = FirebaseAuth.instance.currentUser?.uid;
      final token = await _fcm.getToken();
      if (uid != null && token != null) {
        final ref = FirebaseFirestore.instance
            .collection('academy_users')
            .doc(uid);
        await FirebaseFirestore.instance
            .runTransaction((tx) async {
              final profile = await tx.get(ref);
              if (profile.data()?['fcmToken'] == token) {
                tx.update(ref, {'fcmToken': FieldValue.delete()});
              }
            })
            .timeout(const Duration(seconds: 8));
      }
    } catch (error) {
      debugPrint('Notification detachment unavailable: $error');
    } finally {
      // Invalidate this installation token even if profile writes are denied.
      try {
        await _fcm.deleteToken().timeout(const Duration(seconds: 8));
      } catch (error) {
        debugPrint('Notification token invalidation unavailable: $error');
      }
      try {
        await _localNotifications.cancelAll();
      } catch (error) {
        debugPrint('Notification clearing unavailable: $error');
      }
    }
  }

  void _navigateByRoute(String? route) {
    final safeRoute =
        const {
          '/notifications',
          '/my_tasks',
          '/manage_tasks',
          '/terminology',
          '/daily-schedule',
        }.contains(route)
        ? route!
        : '/notifications';
    _navigationTimer?.cancel();
    var attempts = 0;
    _navigationTimer = Timer.periodic(const Duration(milliseconds: 250), (
      timer,
    ) {
      if (_signingOut || ++attempts > 120) {
        timer.cancel();
        return;
      }
      final uid = FirebaseAuth.instance.currentUser?.uid;
      final profileUid =
          ApiService.currentUser?['uid'] ?? ApiService.currentUser?['id'];
      if (uid == null ||
          !_navigationReady ||
          uid != profileUid ||
          navigatorKey.currentState == null) {
        return;
      }
      timer.cancel();
      navigatorKey.currentState!.pushNamed(safeRoute);
    });
  }

  Future<void> initNotifications({BuildContext? context}) =>
      _initialization ??= _initialize(context).catchError((Object error) {
        _initialization = null;
        debugPrint('Notification initialization unavailable: $error');
      });

  Future<void> _initialize(BuildContext? context) async {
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
      settings: initSettings,
      onDidReceiveNotificationResponse: (NotificationResponse details) {
        _navigateByRoute(details.payload);
      },
    );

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

    FirebaseMessaging.onMessage.listen((RemoteMessage message) async {
      final uid = FirebaseAuth.instance.currentUser?.uid;
      if (_signingOut ||
          uid == null ||
          (message.data['recipientUid'] != null &&
              message.data['recipientUid'] != uid)) {
        return;
      }
      final notification = message.notification;
      if (notification != null) {
        final priority = message.data['priority'] ?? 'high';
        final route = message.data['actionRoute'] ?? '/notifications';
        final isUrgent = priority == 'urgent';

        await _localNotifications.show(
          id: notification.hashCode,
          title: notification.title,
          body: notification.body,
          notificationDetails: NotificationDetails(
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

        final notificationContext = navigatorKey.currentState?.overlay?.context;
        if (notificationContext != null && notificationContext.mounted) {
          if (isUrgent) {
            AppNotifications.showError(
              notificationContext,
              "🚨 ${notification.title}: ${notification.body}",
            );
          } else {
            AppNotifications.showInfo(
              notificationContext,
              "${notification.title}: ${notification.body}",
            );
          }
        }
      }
    });

    FirebaseMessaging.onMessageOpenedApp.listen((RemoteMessage message) {
      if (message.data['recipientUid'] != null &&
          message.data['recipientUid'] !=
              FirebaseAuth.instance.currentUser?.uid) {
        return;
      }
      final route = message.data['actionRoute'] ?? '/notifications';
      _navigateByRoute(route);
    });

    _fcm.getInitialMessage().then((RemoteMessage? message) {
      if (message != null) {
        final route = message.data['actionRoute'] ?? '/notifications';
        _navigateByRoute(route);
      }
    });

    final launch = await _localNotifications.getNotificationAppLaunchDetails();
    if (launch?.didNotificationLaunchApp == true) {
      _navigateByRoute(launch?.notificationResponse?.payload);
    }
    await syncCurrentSession();
    _fcm.onTokenRefresh.listen((newToken) => _syncTokenWithServer(newToken));
  }

  Future<void> _syncTokenWithServer(String token) async {
    final uid = FirebaseAuth.instance.currentUser?.uid;
    if (uid == null || _signingOut) return;

    try {
      await FirebaseFirestore.instance
          .collection('academy_users')
          .doc(uid)
          .update({'fcmToken': token});
      debugPrint(
        "✅ [FCM] تم حفظ توكن الجهاز مباشرة في Firestore للمستخدم: $uid",
      );
    } catch (e) {
      debugPrint("❌ [FCM] خطأ في مزامنة توكن الإشعارات: $e");
    }
  }
}
