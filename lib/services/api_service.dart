import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';
import 'package:device_info_plus/device_info_plus.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/material.dart'; // ضروري للـ Navigator و Scaffold
import 'package:drone_academy/models/ai_query_history.dart';
import 'package:drone_academy/services/offline_outbox_service.dart';
import 'package:connectivity_plus/connectivity_plus.dart';

// ⚡ نظام تخزين مؤقت مع وقت انتهاء الصلاحية
class CachedData {
  final List<dynamic> data;
  final DateTime expiresAt;

  CachedData(this.data, this.expiresAt);

  bool get isExpired => DateTime.now().isAfter(expiresAt);
}

enum OfflineSubmitStatus { synced, queued, failed }

class ApiService {
  static final ApiService _instance = ApiService._internal();
  factory ApiService() => _instance;
  ApiService._internal();

  // متغير التايمر الخاص بفحص الحظر
  Timer? _statusCheckTimer;

  // تأكد من أن هذا الرابط صحيح ويعمل
  final String baseUrl = 'http://72.60.80.201:3000/api';
  // ⚡ تحسين: تقليل معدل الـ polling من 5 ثوانٍ إلى 60 ثانية لتوفير الحصص
  final Duration pollingInterval = const Duration(seconds: 60);

  // نظام ذاكرة مؤقتة مع TTL
  final Map<String, CachedData> _memoryCache = {};
  final Duration _cacheTTL = const Duration(minutes: 5);

  static Map<String, dynamic>? currentUser;
  static const String _userKey = 'cached_user_data';

  String createClientMutationId(String prefix) {
    return '${prefix}_${DateTime.now().microsecondsSinceEpoch}';
  }

  int _asInt(dynamic value, {int fallback = 0}) {
    if (value is int) return value;
    if (value is num) return value.toInt();
    return int.tryParse(value?.toString() ?? '') ?? fallback;
  }

  List<dynamic> _sortTrainingsList(List<dynamic> trainings) {
    final sorted = List<dynamic>.from(trainings);
    sorted.sort((a, b) {
      final levelComparison = _asInt(a['level']).compareTo(_asInt(b['level']));
      if (levelComparison != 0) return levelComparison;

      final orderComparison = _asInt(
        a['order'],
        fallback: 999999,
      ).compareTo(_asInt(b['order'], fallback: 999999));
      if (orderComparison != 0) return orderComparison;

      final titleA = (a['title'] ?? '').toString().toLowerCase();
      final titleB = (b['title'] ?? '').toString().toLowerCase();
      return titleA.compareTo(titleB);
    });
    return sorted;
  }

  Future<void> _invalidateCacheKey(String key) async {
    _memoryCache.remove(key);
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(key);
  }

  Future<void> _invalidateTrainingsCache() async {
    await _invalidateCacheKey('CACHE_TRAININGS');
  }

  Future<void> _invalidateStepsCache(String trainingId) async {
    await _invalidateCacheKey('CACHE_STEPS_$trainingId');
  }

  Future<void> _invalidateResultsCache({String? traineeUid}) async {
    await _invalidateCacheKey('CACHE_RESULTS_ALL');
    if (traineeUid != null && traineeUid.isNotEmpty) {
      await _invalidateCacheKey('CACHE_RESULTS_$traineeUid');
    }
  }

  Future<void> _invalidateDailyNotesCache({String? traineeUid}) async {
    await _invalidateCacheKey('CACHE_DAILY_NOTES_ALL');
    if (traineeUid != null && traineeUid.isNotEmpty) {
      await _invalidateCacheKey('CACHE_DAILY_NOTES_$traineeUid');
    }
  }

  Future<void> _invalidateCompetitionEntriesCache({
    String? competitionId,
    String? traineeUid,
  }) async {
    if (competitionId != null && competitionId.isNotEmpty) {
      await _invalidateCacheKey('CACHE_COMP_ENTRIES_$competitionId');
    }
    if (traineeUid != null && traineeUid.isNotEmpty) {
      await _invalidateCacheKey('CACHE_COMP_ENTRIES_TRAINEE_$traineeUid');
    }
  }

  // جلب بنك المصطلحات التكتيكية (بالكاش المحلي)
  Future<List<dynamic>> getTerminology({
    String category = 'all',
    bool forceRefresh = false,
  }) {
    final cacheKey = 'CACHE_TERMINOLOGY_$category';
    return fetchWithCache(
      cacheKey: cacheKey,
      fetcher: () async {
        String url = '$baseUrl/terminology';
        if (category != 'all') {
          url += '?category=$category';
        }
        final response = await http.get(Uri.parse(url));
        if (response.statusCode == 200) {
          return List<dynamic>.from(json.decode(response.body));
        }
        return [];
      },
      forceRefresh: forceRefresh,
    );
  }

  /// إرسال نتيجة تحدي المصطلحات للسيرفر
  Future<bool> submitChallengeResult(Map<String, dynamic> challengeData) async {
    try {
      final response = await http.post(
        Uri.parse('$baseUrl/terminology/challenge/submit'),
        headers: {'Content-Type': 'application/json'},
        body: json.encode(challengeData),
      );
      return response.statusCode == 200;
    } catch (e) {
      _logError("SUBMIT_CHALLENGE", e.toString());
      return false;
    }
  }

  /// جلب لوحة الصدارة لمتسابقي تحدي المصطلحات
  Future<List<dynamic>> fetchChallengeLeaderboard() async {
    try {
      final response = await http.get(
        Uri.parse('$baseUrl/terminology/challenge/leaderboard'),
      );
      if (response.statusCode == 200) {
        return List<dynamic>.from(json.decode(response.body));
      }
      return [];
    } catch (e) {
      _logError("FETCH_LEADERBOARD", e.toString());
      return [];
    }
  }

  /// جلب كافة سجلات التحديات التفصيلية (خاص بالمالك)
  Future<List<dynamic>> fetchOwnerAllChallenges() async {
    try {
      final response = await http.get(
        Uri.parse('$baseUrl/admin/terminology/challenges/all'),
      );
      if (response.statusCode == 200) {
        return List<dynamic>.from(json.decode(response.body));
      }
      return [];
    } catch (e) {
      _logError("FETCH_ALL_CHALLENGES", e.toString());
      return [];
    }
  }

  Future<Map<String, dynamic>> fetchChallengeConfig() async {
    try {
      final res = await http.get(
        Uri.parse('$baseUrl/terminology/challenge/config'),
      );
      if (res.statusCode == 200) {
        return json.decode(res.body);
      }
    } catch (e) {
      _logError("FETCH_CHALLENGE_CONFIG", e.toString());
    }
    return {
      'isEnabled': true,
      'secondsPerQuestion': 10,
      'questionCount': 10,
      'targetCategory': 'all',
      'enableCombo': true,
      'pointsPerQuestion': 100,
    };
  }

  Future<bool> updateChallengeConfig(Map<String, dynamic> config) async {
    try {
      final res = await http.post(
        Uri.parse('$baseUrl/terminology/challenge/config'),
        headers: {'Content-Type': 'application/json'},
        body: json.encode(config),
      );
      return res.statusCode == 200;
    } catch (e) {
      _logError("UPDATE_CHALLENGE_CONFIG", e.toString());
      return false;
    }
  }

  Future<bool> resetChallengeLeaderboard() async {
    try {
      final res = await http.delete(
        Uri.parse('$baseUrl/terminology/challenge/reset-leaderboard'),
      );
      return res.statusCode == 200;
    } catch (e) {
      _logError("RESET_LEADERBOARD", e.toString());
      return false;
    }
  }

  /// هذه هي الدالة التي ستقوم باستدعائها عند ضغط زر "حفظ التقييم"
  /// إرسال التقييم مع دعم الحفظ في طابور عدم الاتصال
  Future<void> submitEvaluation(Map<String, dynamic> evaluationData) async {
    final payload = Map<String, dynamic>.from(evaluationData);
    payload['clientMutationId'] ??= createClientMutationId('evaluation');

    final connectivityResult = await Connectivity().checkConnectivity();
    final bool hasInternet =
        !connectivityResult.contains(ConnectivityResult.none) &&
        connectivityResult.isNotEmpty;

    if (hasInternet) {
      try {
        final response = await http
            .post(
              Uri.parse('$baseUrl/save-evaluation'),
              body: jsonEncode(payload),
              headers: {"Content-Type": "application/json"},
            )
            .timeout(const Duration(seconds: 10));

        if (response.statusCode == 200) {
          debugPrint("✅ [EVALUATION] Synced directly to server.");
          return;
        }
      } catch (_) {
        // فشل الإرسال رغم وجود اتصال، الانتقال للحفظ المحلي
      }
    }

    await _saveToOfflineQueue(payload);
  }

  // دالة الحفظ الاحتياطي في طابور المزامنة المحلي
  Future<void> _saveToOfflineQueue(Map<String, dynamic> evaluationData) async {
    try {
      await OfflineOutboxService.instance.enqueue(
        type: OfflineMutationType.addResult,
        payload: evaluationData,
      );
      debugPrint("📦 [OFFLINE] Evaluation queued in OfflineOutboxService.");
    } catch (e) {
      debugPrint("⚠️ [OFFLINE_ERROR] Failed to enqueue evaluation: $e");
    }
  }

  /// إرسال إشعار تعميم فوري لجميع المتدربين عبر السيرفر
  Future<bool> sendBroadcastNotification(String title, String body) async {
    try {
      final response = await http.post(
        Uri.parse(
          '$baseUrl/notifications/broadcast',
        ), // تأكد من مطابقة هذا المسار مع الـ Node.js
        headers: {
          "Content-Type": "application/json",
          // أضف توكن المصادقة هنا إذا كان السيرفر يتطلب ذلك
          // "Authorization": "Bearer $_token"
        },
        body: jsonEncode({'title': title, 'body': body}),
      );

      if (response.statusCode == 200) {
        return true;
      } else {
        debugPrint('❌ فشل إرسال الإشعار من السيرفر: ${response.body}');
        return false;
      }
    } catch (e) {
      debugPrint('❌ خطأ في الاتصال بسيرفر الإشعارات: $e');
      return false;
    }
  }

  Future<Map<String, dynamic>> sendCustomNotification({
    required String title,
    required String body,
    String targetType = 'all',
    dynamic targetValue = '',
    String priority = 'high',
    String categoryType = 'broadcast',
    String actionRoute = '/notifications',
  }) async {
    try {
      final res = await http.post(
        Uri.parse('$baseUrl/notifications/custom-send'),
        headers: {'Content-Type': 'application/json'},
        body: json.encode({
          'title': title,
          'body': body,
          'targetType': targetType,
          'targetValue': targetValue,
          'priority': priority,
          'categoryType': categoryType,
          'actionRoute': actionRoute,
        }),
      );
      if (res.statusCode == 200) {
        return json.decode(res.body);
      }
    } catch (e) {
      _logError("SEND_CUSTOM_NOTIF", e.toString());
    }
    return {'success': false};
  }

  // داخل ملف api_service.dart
  // دالة حذف جميع أخطاء النظام
  // دالة حذف جميع أخطاء النظام (مع تتبع الأخطاء)
  Future<void> deleteAllErrorLogs() async {
    print("=== 🚀 [التطبيق] بدء عملية حذف السجلات الشاملة ===");
    try {
      // تأكد من أن baseUrl هو رابط السيرفر الصحيح
      final url = Uri.parse('$baseUrl/system_errors_all');
      print("- [التطبيق] الرابط المستهدف: $url");

      final response = await http.delete(url);

      print("- [التطبيق] حالة الاستجابة (StatusCode): ${response.statusCode}");
      print("- [التطبيق] محتوى الاستجابة (Body): ${response.body}");

      if (response.statusCode != 200) {
        throw Exception(
          'فشل في حذف السجلات: كود الخطأ ${response.statusCode}\nالرسالة: ${response.body}',
        );
      }
      print("=== ✅ [التطبيق] انتهت العملية بنجاح ===");
    } catch (e) {
      print("- [التطبيق] ❌ حدث خطأ أثناء الاتصال أو الحذف: $e");
      throw Exception('خطأ أثناء محاولة الحذف: $e');
    }
  }

  /// تحديث الصلاحيات بشكل جماعي (لواء محدد أو الجميع)
  Future<Map<String, dynamic>> updateBulkPermissions({
    required String targetType,
    String? targetValue,
    required bool includeAdmins,
    required Map<String, bool> permissions,
  }) async {
    try {
      final response = await http.put(
        Uri.parse('$baseUrl/admin/permissions/bulk'),
        headers: {"Content-Type": "application/json"},
        body: jsonEncode({
          "targetType": targetType, // 'brigade' أو 'all'
          "targetValue": targetValue,
          "includeAdmins": includeAdmins,
          "permissions": permissions,
        }),
      );

      if (response.statusCode == 200) {
        return jsonDecode(response.body);
      } else {
        throw Exception('فشل في تحديث الصلاحيات: ${response.body}');
      }
    } catch (e) {
      print("UPDATE_BULK_PERMISSIONS_ERROR: $e");
      throw Exception('تعذر الاتصال بالخادم لتحديث الصلاحيات');
    }
  }

  /// تحديث نتيجة اختبار المتدرب بعد التصحيح اليدوي
  /// تحديث نتيجة اختبار المتدرب بعد التصحيح اليدوي
  Future<bool> updateQuizResult(
    String resultId,
    int newScore,
    String feedback, {
    Map<String, dynamic>? manualScores, // ✅ إضافة هذا المعامل
  }) async {
    try {
      final response = await http.put(
        Uri.parse('$baseUrl/admin/quizzes/update-result/$resultId'),
        headers: {"Content-Type": "application/json"},
        body: jsonEncode({
          "earnedScore": newScore,
          "feedback": feedback,
          "manualScores": manualScores ?? {}, // ✅ إرسال العلامات اليدوية
        }),
      );
      return response.statusCode == 200;
    } catch (e) {
      print("UPDATE_RESULT_ERROR: $e");
      return false;
    }
  }

  /// حذف نتيجة اختبار فردية
  Future<bool> deleteQuizResult(String resultId) async {
    try {
      final response = await http.delete(
        Uri.parse('$baseUrl/admin/quizzes/result/$resultId'),
      );
      return response.statusCode == 200;
    } catch (e) {
      print("DELETE_RESULT_ERROR: $e");
      return false;
    }
  }

  /// مسح سجل الاختبارات بالكامل
  Future<bool> deleteAllQuizResults() async {
    try {
      final response = await http.delete(
        Uri.parse('$baseUrl/admin/quizzes/all-results'),
      );
      return response.statusCode == 200;
    } catch (e) {
      print("DELETE_ALL_RESULTS_ERROR: $e");
      return false;
    }
  }

  // نظام مراقبة حالة المستخدم (الحظر)
  // ===========================================================================

  // دالة لبدء مراقبة حالة المستخدم (هل تم حظره؟)
  void startUserStatusMonitoring(BuildContext context) {
    _statusCheckTimer?.cancel();

    // فحص دوري كل 60 ثانية لحماية البطارية والسيرفر
    _statusCheckTimer = Timer.periodic(const Duration(seconds: 60), (
      timer,
    ) async {
      final user = currentUser;
      if (user == null) return;

      final uid = user['uid'] ?? user['id'];
      if (uid == null) return;

      try {
        final freshData = await fetchUser(uid, isBackgroundCheck: true);

        if (freshData != null) {
          if (freshData['isBlocked'] == true) {
            timer.cancel();
            await logout();

            if (context.mounted) {
              Navigator.of(
                context,
              ).pushNamedAndRemoveUntil('/', (route) => false);
              ScaffoldMessenger.of(context).showSnackBar(
                const SnackBar(
                  content: Text(
                    "⛔ تم حظر حسابك من قبل الإدارة. تم تسجيل الخروج.",
                  ),
                  backgroundColor: Colors.red,
                  duration: Duration(seconds: 5),
                ),
              );
            }
          } else {
            currentUser = freshData;
            final prefs = await SharedPreferences.getInstance();
            await prefs.setString(_userKey, json.encode(freshData));
          }
        }
      } catch (_) {
        // تجاهل أخطاء الشبكة في المراقبة الخلفية لتفادي إغراق السيرفر
      }
    });
  }

  void _logError(String tag, dynamic error, {String? tempUserName}) {
    final errStr = error.toString();

    // تجاهل أخطاء انقطاع الشبكة ومهلة الاتصال من الوصول لقاعدة بيانات الأخطاء
    final isNetworkIssue =
        errStr.contains('SocketException') ||
        errStr.contains('TimeoutException') ||
        errStr.contains('Connection timed out') ||
        errStr.contains('ClientException');

    if (isNetworkIssue) {
      debugPrint("⚠️ [NETWORK_ISSUE][$tag] $errStr");
      return;
    }

    debugPrint("🔴 [API_ERROR][$tag] $errStr");
    logAppError(
      error: "API Error [$tag]: $errStr",
      stackTrace: StackTrace.current.toString(),
      customUserName: tempUserName,
    );
  }

  // إيقاف المراقبة عند الخروج
  void stopMonitoring() {
    _statusCheckTimer?.cancel();
  }

  // ===========================================================================
  // دوال التسجيل (Logging)
  // ===========================================================================

  void _log(String tag, String message) {
    print("🚀 [API][$tag] $message");
  }

  // [تعديل] استقبال الاسم المخصص
  Future<void> logAppError({
    required String error,
    required String stackTrace,
    String? customUserName, // معامل جديد
  }) async {
    try {
      final user = currentUser;

      // المنطق الجديد:
      // 1. إذا مررنا اسماً مخصصاً (مثل الإيميل عند فشل الدخول) نستخدمه.
      // 2. وإلا، نحاول جلب الاسم من المستخدم المسجل حالياً.
      // 3. وإلا، نكتب "زائر مجهول".
      String finalName =
          customUserName ??
          user?['displayName'] ??
          user?['email'] ??
          'Unknown (Not Logged In)';

      await http.post(
        Uri.parse('$baseUrl/system_errors'),
        headers: {'Content-Type': 'application/json'},
        body: json.encode({
          'error': error,
          'stackTrace': stackTrace,
          'userId': user?['uid'] ?? user?['id'] ?? 'Anonymous',
          'userName': finalName, // استخدام الاسم المحسن
          'deviceInfo': Platform.isAndroid ? 'Android' : 'iOS',
          'timestamp': DateTime.now().toIso8601String(),
        }),
      );
    } catch (e) {
      print("Failed to log error to server: $e");
    }
  }

  Future<String?> _getDeviceId() async {
    final DeviceInfoPlugin deviceInfo = DeviceInfoPlugin();
    try {
      if (Platform.isAndroid) {
        final androidInfo = await deviceInfo.androidInfo;
        return androidInfo.id;
      } else if (Platform.isIOS) {
        final iosInfo = await deviceInfo.iosInfo;
        return iosInfo.identifierForVendor;
      }
    } catch (e) {
      print("Error getting device ID: $e");
    }
    return null;
  }

  // ===========================================================================
  // Connectivity & Debugging Utilities
  // ===========================================================================

  /// Test if the server is reachable and responsive
  Future<Map<String, dynamic>> testServerConnectivity() async {
    _log("CONNECTIVITY_TEST", "Testing connection to: $baseUrl");

    try {
      final response = await http
          .get(Uri.parse('$baseUrl/ping'))
          .timeout(
            const Duration(seconds: 10),
            onTimeout: () =>
                throw TimeoutException('Server connection timeout'),
          );

      if (response.statusCode == 200) {
        _log("CONNECTIVITY_TEST", "✅ Server is reachable!");
        return {
          'success': true,
          'message': 'Server is online and responding',
          'statusCode': 200,
          'responseTime': 'Received within 10 seconds',
        };
      } else {
        _logError(
          "CONNECTIVITY_TEST",
          "Server returned unexpected status: ${response.statusCode}",
        );
        return {
          'success': false,
          'message': 'Server returned status ${response.statusCode}',
          'statusCode': response.statusCode,
        };
      }
    } on TimeoutException catch (e) {
      _logError("CONNECTIVITY_TEST", "Connection timeout: $e");
      return {
        'success': false,
        'message': 'Connection timeout (10 seconds)',
        'error': 'The server is not responding in time. It may be offline.',
        'suggestion': 'Check if qaaz.live is accessible from your network',
      };
    } on SocketException catch (e) {
      _logError("CONNECTIVITY_TEST", "Network error: ${e.message}");
      return {
        'success': false,
        'message': 'Network error: ${e.message}',
        'error': 'Cannot reach the server',
        'suggestion': 'Check your internet connection and firewall settings',
      };
    } catch (e) {
      _logError("CONNECTIVITY_TEST", "Unexpected error: $e");
      return {
        'success': false,
        'message': 'Unexpected error: $e',
        'error': e.toString(),
      };
    }
  }

  // ===========================================================================
  // 0. Auth & Signup & Device Blocking
  // ===========================================================================

  // ✅ دالة إنشاء الحساب عبر السيرفر (ضرورية للحظر)
  Future<Map<String, dynamic>> signup({
    required String email,
    required String password,
    required String displayName,
    required String role,
    required String affiliation, // الحقل الجديد المضمون
  }) async {
    _log("SIGNUP", "Attempting signup for: $email");

    final deviceId = await _getDeviceId();
    String? fcmToken;
    try {
      fcmToken = await FirebaseMessaging.instance.getToken();
    } catch (e) {
      print("FCM Token Error: $e");
    }

    try {
      final response = await http.post(
        Uri.parse('$baseUrl/signup'),
        headers: {'Content-Type': 'application/json'},
        body: json.encode({
          'email': email,
          'password': password,
          'displayName': displayName,
          'role': role,
          'affiliation':
              affiliation, // إرسال التبعية المحددة إلى السيرفر لربطها بالقاعدة
          'deviceId': deviceId, // إرسال هوية الجهاز
          'fcmToken': fcmToken,
        }),
      );

      final data = json.decode(response.body);

      if (response.statusCode == 200 && data['success'] == true) {
        _log("SIGNUP", "Signup Successful: ${data['uid']}");

        // 🛠️ تأمين وتوحيد حقل المعرف الفريد فور إنشاء الحساب
        final String resolvedUid = data['uid'] ?? data['id'] ?? '';
        data['uid'] = resolvedUid;
        data['id'] = resolvedUid;

        await login(email, password);
        return {'success': true};
      } else {
        _logError("SIGNUP_FAIL", data['error'] ?? response.body);
        return {
          'success': false,
          'error': data['error'] ?? 'Signup failed',
          'reason': data['reason'], // سبب الحظر
        };
      }
    } catch (e) {
      _logError("SIGNUP_EXCEPTION", e.toString());
      return {'success': false, 'error': 'Connection error'};
    }
  }

  // استبدل دالة login القديمة بهذه الدالة المحدثة
  // استبدل دالة login القديمة بهذه الدالة المحدثة
  Future<Map<String, dynamic>> login(String email, String password) async {
    _log("LOGIN", "Attempting login for: $email");
    _log("LOGIN", "Server URL: $baseUrl/login");

    final deviceId = await _getDeviceId();

    // ✅ 1. جلب التوكن الخاص بالجهاز الجديد
    String? currentFcmToken;
    try {
      currentFcmToken = await FirebaseMessaging.instance.getToken();
      _log("LOGIN", "FCM Token Fetched: $currentFcmToken");
    } catch (e) {
      print("FCM Token Error during login: $e");
    }

    try {
      final response = await http
          .post(
            Uri.parse('$baseUrl/login'),
            headers: {'Content-Type': 'application/json'},
            body: json.encode({
              'email': email,
              'password': password,
              'deviceId': deviceId,
              'fcmToken': currentFcmToken, // ✅ 2. إرسال التوكن مع الطلب للسيرفر
            }),
          )
          .timeout(
            const Duration(seconds: 15),
            onTimeout: () =>
                throw TimeoutException('Server connection timeout'),
          );

      _log("LOGIN", "Response Code: ${response.statusCode}");
      _log("LOGIN", "Response Body: ${response.body}");

      final data = json.decode(response.body);

      if (response.statusCode == 200) {
        // 🛠️ تأمين وتوحيد حقل المعرف الفريد للـ Stream
        final Map<String, dynamic> data = json.decode(response.body);
        final String resolvedUid = data['uid'] ?? data['id'] ?? '';
        data['uid'] = resolvedUid;
        data['id'] = resolvedUid;

        currentUser = data;
        final prefs = await SharedPreferences.getInstance();
        await prefs.setString(_userKey, json.encode(data));
        _log("LOGIN", "✅ Login successful for: $email (UID: $resolvedUid)");
        return {'success': true};
      } else {
        String errorReason = data['error'] ?? 'Login failed';
        String? banReason = data['reason'];

        _logError(
          "LOGIN_FAIL",
          "Status: ${response.statusCode} - Error: $errorReason - Body: ${response.body}",
          tempUserName: "محاولة دخول: $email",
        );

        return {'success': false, 'error': errorReason, 'reason': banReason};
      }
    } on TimeoutException catch (e) {
      _logError(
        "LOGIN_TIMEOUT",
        "Request timed out. Server not responding: $e",
        tempUserName: "محاولة دخول: $email",
      );
      return {
        'success': false,
        'error': 'Connection timeout',
        'details':
            'The server is not responding. Please check your internet connection.',
      };
    } on SocketException catch (e) {
      _logError(
        "LOGIN_SOCKET_ERROR",
        "Network error: ${e.message} - Server: $baseUrl",
        tempUserName: "محاولة دخول: $email",
      );
      return {
        'success': false,
        'error': 'SocketException',
        'details':
            'Cannot reach the server. Check your internet connection or try again later.',
      };
    } catch (e) {
      _logError(
        "LOGIN_EXCEPTION",
        "Unexpected error: ${e.runtimeType} - $e - Server: $baseUrl",
        tempUserName: "محاولة دخول: $email",
      );
      return {
        'success': false,
        'error': 'Connection error',
        'details': 'An unexpected error occurred. Please try again.',
      };
    }
  }

  Future<Map<String, dynamic>> checkDeviceBan() async {
    try {
      final deviceId = await _getDeviceId();
      if (deviceId == null) return {'isBanned': false};

      final response = await http.post(
        Uri.parse('$baseUrl/check_device_ban'),
        headers: {'Content-Type': 'application/json'},
        body: json.encode({'deviceId': deviceId}),
      );

      if (response.statusCode == 200) {
        return json.decode(response.body);
      }
      _logError("CHECK_BAN", "Status: ${response.statusCode}");
    } catch (e) {
      _logError("CHECK_BAN", e.toString());
    }
    return {'isBanned': false};
  }

  Future<bool> banDevice(String deviceId, String reason) async {
    try {
      final response = await http.post(
        Uri.parse('$baseUrl/ban_device'),
        headers: {'Content-Type': 'application/json'},
        body: json.encode({
          'deviceId': deviceId,
          'reason': reason,
          'bannedBy': currentUser?['uid'],
        }),
      );
      if (response.statusCode != 200) _logError("BAN_DEVICE", response.body);
      return response.statusCode == 200;
    } catch (e) {
      _logError("BAN_DEVICE", e.toString());
      return false;
    }
  }

  Future<bool> unbanDevice(String deviceId) async {
    try {
      final response = await http.post(
        Uri.parse('$baseUrl/unban_device'),
        headers: {'Content-Type': 'application/json'},
        body: json.encode({'deviceId': deviceId}),
      );
      if (response.statusCode != 200) _logError("UNBAN_DEVICE", response.body);
      return response.statusCode == 200;
    } catch (e) {
      _logError("UNBAN_DEVICE", e.toString());
      return false;
    }
  }

  Future<bool> tryAutoLogin() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      if (!prefs.containsKey(_userKey)) return false;
      final userDataString = prefs.getString(_userKey);
      if (userDataString != null) {
        currentUser = json.decode(userDataString);
        return true;
      }
      return false;
    } catch (e) {
      _logError("AUTO_LOGIN", e.toString());
      return false;
    }
  }

  Future<void> logout() async {
    try {
      _log("LOGOUT", "Clearing session...");
      stopMonitoring(); // ✅ إيقاف المراقبة عند الخروج
      currentUser = null;
      final prefs = await SharedPreferences.getInstance();
      await prefs.clear();
    } catch (e) {
      _logError("LOGOUT", e.toString());
    }
  }

  // ===========================================================================
  // 1. Users
  // ===========================================================================

  Stream<List<dynamic>> streamUsers() =>
      _createSmartStream(fetcher: fetchUsers, cacheKey: 'CACHE_USERS');

  Future<List<dynamic>> fetchUsers() async {
    try {
      final response = await http.get(Uri.parse('$baseUrl/users'));
      if (response.statusCode == 200) {
        return List<dynamic>.from(json.decode(response.body));
      }
      _logError("FETCH_USERS", "Status: ${response.statusCode}");
      return [];
    } catch (e) {
      _logError("FETCH_USERS", e.toString());
      return [];
    }
  }

  Future<Map<String, dynamic>?> fetchUser(
    String uid, {
    bool isBackgroundCheck = false,
  }) async {
    try {
      final response = await http
          .get(Uri.parse('$baseUrl/users/$uid'))
          .timeout(const Duration(seconds: 10));

      if (response.statusCode == 200) {
        return json.decode(response.body);
      }
      if (!isBackgroundCheck) {
        _logError(
          "FETCH_USER",
          "Failed for $uid: ${response.statusCode} - ${response.body}",
        );
      }
      return null;
    } catch (e) {
      if (!isBackgroundCheck) {
        _logError("FETCH_USER", e);
      }
      return null;
    }
  }

  Future<bool> updateUser(Map<String, dynamic> userData) async {
    try {
      // التأكد من وجود الـ uid في البيانات المرسلة
      if (!userData.containsKey('uid') && !userData.containsKey('id')) {
        _logError("UPDATE_USER", "Missing UID in userData");
        return false;
      }

      final dataToSend = Map<String, dynamic>.from(userData);

      // تجهيز بيانات الطلب (المالك/الآدمن)
      final requester = Map<String, dynamic>.from(currentUser ?? {});
      requester['uid'] = requester['uid'] ?? requester['id'];

      // دمج البيانات
      dataToSend['requester'] = requester;
      // التأكد من أن الـ uid موجود في الطبقة الأولى من الـ JSON كما يتوقع السيرفر
      dataToSend['uid'] = userData['uid'] ?? userData['id'];

      final response = await http.post(
        Uri.parse('$baseUrl/users'),
        headers: {'Content-Type': 'application/json'},
        body: json.encode(dataToSend),
      );

      if (response.statusCode != 200) {
        _logError(
          "UPDATE_USER",
          "Server returned ${response.statusCode}: ${response.body}",
        );
        return false;
      }

      return true;
    } catch (e) {
      _logError("UPDATE_USER", e.toString());
      return false;
    }
  }

  Future<bool> deleteUser(String uid) async {
    try {
      final response = await http.delete(Uri.parse('$baseUrl/users/$uid'));
      if (response.statusCode != 200) _logError("DELETE_USER", response.body);
      return response.statusCode == 200;
    } catch (e) {
      _logError("DELETE_USER", e.toString());
      return false;
    }
  }

  // --- 🆕 جلب المستخدمين حسب التبعية (Affiliation) ---
  Future<List<dynamic>> getUsersByAffiliation(String affiliation) async {
    try {
      final response = await http.get(
        Uri.parse('$baseUrl/users/by-affiliation/$affiliation'),
        headers: {'Content-Type': 'application/json'},
      );
      if (response.statusCode == 200) {
        return json.decode(response.body) as List<dynamic>;
      }
      _logError("GET_USERS_BY_AFFILIATION", response.body);
      return [];
    } catch (e) {
      _logError("GET_USERS_BY_AFFILIATION", e.toString());
      return [];
    }
  }

  // --- 🆕 جلب المستخدمين حسب التبعية والدور ---
  Future<List<dynamic>> getUsersByAffiliationAndRole(
    String affiliation,
    String role,
  ) async {
    try {
      final response = await http.get(
        Uri.parse('$baseUrl/users/by-affiliation-and-role/$affiliation/$role'),
        headers: {'Content-Type': 'application/json'},
      );
      if (response.statusCode == 200) {
        return json.decode(response.body) as List<dynamic>;
      }
      _logError("GET_USERS_BY_AFFILIATION_AND_ROLE", response.body);
      return [];
    } catch (e) {
      _logError("GET_USERS_BY_AFFILIATION_AND_ROLE", e.toString());
      return [];
    }
  }

  // --- 🆕 جلب جميع المستخدمين مع فلترة اختيارية ---
  Future<List<dynamic>> getUsersFiltered({
    String? role,
    String? affiliation,
  }) async {
    try {
      String url = '$baseUrl/users';
      final params = <String, String>{};

      if (role != null) params['role'] = role;
      if (affiliation != null) params['affiliation'] = affiliation;

      if (params.isNotEmpty) {
        final queryString = params.entries
            .map((e) => '${e.key}=${Uri.encodeComponent(e.value)}')
            .join('&');
        url = '$url?$queryString';
      }

      final response = await http.get(
        Uri.parse(url),
        headers: {'Content-Type': 'application/json'},
      );

      if (response.statusCode == 200) {
        return json.decode(response.body) as List<dynamic>;
      }
      _logError("GET_USERS_FILTERED", response.body);
      return [];
    } catch (e) {
      _logError("GET_USERS_FILTERED", e.toString());
      return [];
    }
  }

  // ===========================================================================
  // 2. Equipment
  // ===========================================================================

  Stream<List<dynamic>> streamEquipment() =>
      _createSmartStream(fetcher: fetchEquipment, cacheKey: 'CACHE_EQUIPMENT');

  Future<List<dynamic>> fetchEquipment() async {
    try {
      final response = await http.get(
        Uri.parse('$baseUrl/equipment'), // تأكد أن baseUrl ينتهي بـ /api
      );

      if (response.statusCode == 200) {
        return json.decode(response.body);
      } else {
        throw Exception('فشل في جلب بيانات المعدات: ${response.statusCode}');
      }
    } catch (e) {
      print("FETCH_EQUIPMENT_ERROR: $e");
      throw Exception('تعذر الاتصال بالخادم لجلب المعدات');
    }
  }

  // ===========================================================================
  // 👑 مسار الأونر الشامل (Owner)
  // ===========================================================================

  /// جلب ملخص النظام الشامل (للمالك)
  Future<Map<String, dynamic>> fetchOwnerSummary() async {
    try {
      final response = await http.get(
        Uri.parse('$baseUrl/owner/system-summary'),
      );
      if (response.statusCode == 200) {
        return json.decode(response.body);
      }
      _logError("FETCH_OWNER_SUMMARY", "Status: ${response.statusCode}");
      return {};
    } catch (e) {
      _logError("FETCH_OWNER_SUMMARY", e.toString());
      return {};
    }
  }

  Future<bool> updateEquipment(String id, Map<String, dynamic> updates) async {
    try {
      final payload = _withRequester(updates);
      final response = await http.put(
        Uri.parse('$baseUrl/equipment/$id'),
        headers: {'Content-Type': 'application/json'},
        body: json.encode(payload),
      );
      if (response.statusCode != 200) {
        _logError("UPDATE_EQUIPMENT", response.body);
      }
      return response.statusCode == 200;
    } catch (e) {
      _logError("UPDATE_EQUIPMENT", e.toString());
      return false;
    }
  }

  Future<bool> addEquipment(Map<String, dynamic> data) async {
    try {
      final payload = Map<String, dynamic>.from(data);
      if (data['createdAt'] != null) {
        payload['createdAt'] = DateTime.now().toIso8601String();
      }
      final response = await http.post(
        Uri.parse('$baseUrl/equipment'),
        headers: {'Content-Type': 'application/json'},
        body: json.encode(_withRequester(payload)),
      );
      if (response.statusCode != 200) _logError("ADD_EQUIPMENT", response.body);
      return response.statusCode == 200;
    } catch (e) {
      _logError("ADD_EQUIPMENT", e.toString());
      return false;
    }
  }

  Future<bool> addEquipmentLog(Map<String, dynamic> data) async {
    try {
      final payload = Map<String, dynamic>.from(data);
      payload['checkOutTime'] = _normalizeDateValue(payload['checkOutTime']);
      payload['checkInTime'] = _normalizeDateValue(payload['checkInTime']);
      final response = await http.post(
        Uri.parse('$baseUrl/equipment_log'),
        headers: {'Content-Type': 'application/json'},
        body: json.encode(_withRequester(payload)),
      );
      if (response.statusCode != 200) _logError("ADD_EQUIP_LOG", response.body);
      return response.statusCode == 200;
    } catch (e) {
      _logError("ADD_EQUIP_LOG", e.toString());
      return false;
    }
  }

  Future<List<dynamic>> fetchEquipmentLogs(String id) async {
    try {
      final response = await http.get(
        Uri.parse('$baseUrl/equipment_log?equipmentId=$id'),
      );
      if (response.statusCode == 200) {
        return List<dynamic>.from(json.decode(response.body));
      }
      _logError("FETCH_EQUIP_LOGS", "Status: ${response.statusCode}");
      return [];
    } catch (e) {
      _logError("FETCH_EQUIP_LOGS", e.toString());
      return [];
    }
  }

  Future<bool> deleteEquipment(String id) async {
    try {
      final response = await http.delete(
        Uri.parse('$baseUrl/equipment/$id'),
        headers: {'Content-Type': 'application/json'},
        body: json.encode({'requester': _buildRequesterPayload()}),
      );
      if (response.statusCode != 200) {
        _logError("DELETE_EQUIPMENT", response.body);
      }
      return response.statusCode == 200;
    } catch (e) {
      _logError("DELETE_EQUIPMENT", e.toString());
      return false;
    }
  }

  Future<bool> deleteEquipmentLog(String id) async {
    try {
      final response = await http.delete(
        Uri.parse('$baseUrl/equipment_log/$id'),
        headers: {'Content-Type': 'application/json'},
        body: json.encode({'requester': _buildRequesterPayload()}),
      );
      if (response.statusCode != 200) {
        _logError("DELETE_EQUIP_LOG", response.body);
      }
      return response.statusCode == 200;
    } catch (e) {
      _logError("DELETE_EQUIP_LOG", e.toString());
      return false;
    }
  }

  // ===========================================================================
  // 3. Inventory
  // ===========================================================================

  Stream<List<dynamic>> streamInventory() =>
      _createSmartStream(fetcher: fetchInventory, cacheKey: 'CACHE_INVENTORY');

  Future<List<dynamic>> fetchInventory() async {
    try {
      final response = await http.get(Uri.parse('$baseUrl/inventory'));
      if (response.statusCode == 200) {
        return List<dynamic>.from(json.decode(response.body));
      }
      _logError("FETCH_INVENTORY", "Status: ${response.statusCode}");
      return [];
    } catch (e) {
      _logError("FETCH_INVENTORY", e.toString());
      return [];
    }
  }

  Future<bool> updateInventoryItem(
    String id,
    Map<String, dynamic> updates,
  ) async {
    try {
      final payload = _withRequester(updates);
      final response = await http.put(
        Uri.parse('$baseUrl/inventory/$id'),
        headers: {'Content-Type': 'application/json'},
        body: json.encode(payload),
      );
      if (response.statusCode != 200) {
        _logError("UPDATE_INVENTORY", response.body);
      }
      return response.statusCode == 200;
    } catch (e) {
      _logError("UPDATE_INVENTORY", e.toString());
      return false;
    }
  }

  Future<bool> addInventoryItem(Map<String, dynamic> data) async {
    try {
      final payload = Map<String, dynamic>.from(data);
      if (data['createdAt'] != null) {
        payload['createdAt'] = DateTime.now().toIso8601String();
      }
      final response = await http.post(
        Uri.parse('$baseUrl/inventory'),
        headers: {'Content-Type': 'application/json'},
        body: json.encode(_withRequester(payload)),
      );
      if (response.statusCode != 200) _logError("ADD_INVENTORY", response.body);
      return response.statusCode == 200;
    } catch (e) {
      _logError("ADD_INVENTORY", e.toString());
      return false;
    }
  }

  Future<bool> addInventoryLog(Map<String, dynamic> data) async {
    try {
      final payload = Map<String, dynamic>.from(data);
      payload['date'] = _normalizeDateValue(payload['date']);
      final response = await http.post(
        Uri.parse('$baseUrl/inventory_log'),
        headers: {'Content-Type': 'application/json'},
        body: json.encode(_withRequester(payload)),
      );
      if (response.statusCode != 200) _logError("ADD_INV_LOG", response.body);
      return response.statusCode == 200;
    } catch (e) {
      _logError("ADD_INV_LOG", e.toString());
      return false;
    }
  }

  Future<List<dynamic>> fetchInventoryLogs(String id) async {
    try {
      final response = await http.get(
        Uri.parse('$baseUrl/inventory_log?itemId=$id'),
      );
      if (response.statusCode == 200) {
        return List<dynamic>.from(json.decode(response.body));
      }
      _logError("FETCH_INV_LOGS", "Status: ${response.statusCode}");
      return [];
    } catch (e) {
      _logError("FETCH_INV_LOGS", e.toString());
      return [];
    }
  }

  Future<bool> deleteInventoryItem(String id) async {
    try {
      final response = await http.delete(
        Uri.parse('$baseUrl/inventory/$id'),
        headers: {'Content-Type': 'application/json'},
        body: json.encode({'requester': _buildRequesterPayload()}),
      );
      if (response.statusCode != 200) {
        _logError("DELETE_INVENTORY", response.body);
      }
      return response.statusCode == 200;
    } catch (e) {
      _logError("DELETE_INVENTORY", e.toString());
      return false;
    }
  }

  // ===========================================================================
  // 4. Trainings
  // ===========================================================================

  Stream<List<dynamic>> streamTrainings() =>
      _createSmartStream(fetcher: fetchTrainings, cacheKey: 'CACHE_TRAININGS');

  Future<List<dynamic>> fetchTrainings() async {
    try {
      final response = await http.get(Uri.parse('$baseUrl/trainings'));
      if (response.statusCode == 200) {
        final trainings = _sortTrainingsList(
          List<dynamic>.from(json.decode(response.body)),
        );
        _log(
          "FETCH_TRAININGS",
          "Loaded ${trainings.length} trainings: ${trainings.map((t) => '${t['title'] ?? t['id']}[L${t['level'] ?? '-'}|O${t['order'] ?? '-'}]').join(' | ')}",
        );
        return trainings;
      }
      _logError("FETCH_TRAININGS", "Status: ${response.statusCode}");
      return [];
    } catch (e) {
      _logError("FETCH_TRAININGS", e.toString());
      return [];
    }
  }

  Future<String?> addTraining(Map<String, dynamic> data) async {
    try {
      final response = await http.post(
        Uri.parse('$baseUrl/trainings'),
        headers: {'Content-Type': 'application/json'},
        body: json.encode(data),
      );
      if (response.statusCode == 200) {
        await _invalidateTrainingsCache();
        return json.decode(response.body)['id'];
      }
      _logError("ADD_TRAINING", response.body);
      return null;
    } catch (e) {
      _logError("ADD_TRAINING", e.toString());
      return null;
    }
  }

  Future<bool> updateTraining(String id, Map<String, dynamic> data) async {
    try {
      final response = await http.put(
        Uri.parse('$baseUrl/trainings/$id'),
        headers: {'Content-Type': 'application/json'},
        body: json.encode(data),
      );
      if (response.statusCode != 200) {
        _logError("UPDATE_TRAINING", response.body);
      }
      if (response.statusCode == 200) {
        await _invalidateTrainingsCache();
      }
      return response.statusCode == 200;
    } catch (e) {
      _logError("UPDATE_TRAINING", e.toString());
      return false;
    }
  }

  Future<bool> deleteTraining(String id) async {
    try {
      final response = await http.delete(Uri.parse('$baseUrl/trainings/$id'));
      if (response.statusCode != 200) {
        _logError("DELETE_TRAINING", response.body);
      }
      if (response.statusCode == 200) {
        await _invalidateTrainingsCache();
      }
      return response.statusCode == 200;
    } catch (e) {
      _logError("DELETE_TRAINING", e.toString());
      return false;
    }
  }

  Future<bool> updateTrainingOrders(List<dynamic> trainings) async {
    try {
      _log(
        "UPDATE_TRAINING_ORDER",
        "Sending ${trainings.length} reordered trainings: ${trainings.map((t) => '${t['id']}=>${t['order']}').join(', ')}",
      );
      final payload = {
        'trainings': trainings
            .map(
              (training) => {'id': training['id'], 'order': training['order']},
            )
            .toList(),
      };

      final response = await http.post(
        Uri.parse('$baseUrl/trainings/reorder'),
        headers: {'Content-Type': 'application/json'},
        body: json.encode(payload),
      );

      if (response.statusCode != 200) {
        _logError("UPDATE_TRAINING_ORDER", response.body);
        return false;
      }

      final decoded = json.decode(response.body) as Map<String, dynamic>;
      final returnedTrainings = (decoded['trainings'] as List<dynamic>? ?? []);
      _log(
        "UPDATE_TRAINING_ORDER",
        "Server persisted ${returnedTrainings.length} trainings: ${returnedTrainings.map((t) => '${t['id']}=>${t['order']}').join(', ')}",
      );

      await _invalidateTrainingsCache();
      _log(
        "UPDATE_TRAINING_ORDER",
        "Trainings cache invalidated after reorder",
      );
      return true;
    } catch (e) {
      _logError("UPDATE_TRAINING_ORDER", e.toString());
      return false;
    }
  }

  Future<bool> updateTrainingStepOrders(
    String trainingId,
    List<dynamic> steps,
  ) async {
    try {
      _log(
        "UPDATE_STEP_ORDER",
        "Sending ${steps.length} reordered steps for training $trainingId: ${steps.map((step) => '${step['id']}=>${step['order']}').join(', ')}",
      );

      final payload = {
        'steps': steps
            .map((step) => {'id': step['id'], 'order': step['order']})
            .toList(),
      };

      final response = await http.post(
        Uri.parse('$baseUrl/trainings/$trainingId/steps/reorder'),
        headers: {'Content-Type': 'application/json'},
        body: json.encode(payload),
      );

      if (response.statusCode != 200) {
        _logError("UPDATE_STEP_ORDER", response.body);
        return false;
      }

      await _invalidateStepsCache(trainingId);
      _log(
        "UPDATE_STEP_ORDER",
        "Steps cache invalidated after reorder for training $trainingId",
      );
      return true;
    } catch (e) {
      _logError("UPDATE_STEP_ORDER", e.toString());
      return false;
    }
  }

  Future<List<dynamic>> fetchSteps(String trainingId) async {
    try {
      final response = await http.get(
        Uri.parse('$baseUrl/trainings/$trainingId/steps'),
      );
      if (response.statusCode == 200) {
        return List<dynamic>.from(json.decode(response.body));
      }
      _logError("FETCH_STEPS", "Status: ${response.statusCode}");
      return [];
    } catch (e) {
      _logError("FETCH_STEPS", e.toString());
      return [];
    }
  }

  // جلب خطوات تدريب محدد (بالكاش) ليدعم العرض بدون إنترنت
  Future<List<dynamic>> getTrainingSteps(
    String trainingId, {
    bool forceRefresh = false,
  }) {
    return fetchWithCache(
      cacheKey: 'CACHE_STEPS_$trainingId',
      fetcher: () => fetchSteps(trainingId),
      forceRefresh: forceRefresh,
    );
  }

  // --- ⚡ محرك الكاش الجديد (Future-based) لتوفير القراءات ---
  Future<List<dynamic>> fetchWithCache({
    required String cacheKey,
    required Future<List<dynamic>> Function() fetcher,
    bool forceRefresh = false, // لتحديد ما إذا كان المستخدم سحب الشاشة للتحديث
  }) async {
    // 1. إذا لم يكن هناك طلب تحديث إجباري، نبحث في الكاش أولاً
    if (!forceRefresh) {
      // البحث في الذاكرة العشوائية السريعة
      final cachedInMemory = _memoryCache[cacheKey];
      if (cachedInMemory != null && !cachedInMemory.isExpired) {
        return cachedInMemory.data;
      }

      // البحث في الذاكرة التخزينية (القرص)
      final cachedDisk = await _loadFromDisk(cacheKey);
      if (cachedDisk.isNotEmpty) {
        // رفعها للذاكرة السريعة للمرات القادمة
        _memoryCache[cacheKey] = CachedData(
          cachedDisk,
          DateTime.now().add(_cacheTTL),
        );
        return cachedDisk;
      }
    }

    // 2. إذا كان الكاش فارغاً، أو منتهي الصلاحية، أو المستخدم طلب تحديث إجباري -> نكلم السيرفر
    try {
      final data =
          await fetcher(); // استدعاء دالة الجلب الأصلية (مثل fetchTrainings)
      if (data.isNotEmpty) {
        // حفظ البيانات الجديدة في الكاش
        _saveToDisk(cacheKey, data);
        _memoryCache[cacheKey] = CachedData(
          data,
          DateTime.now().add(_cacheTTL),
        );
      }
      return data;
    } catch (e) {
      // 3. في حالة فشل الإنترنت، نعيد آخر نسخة محفوظة في الجهاز (إن وجدت)
      return await _loadFromDisk(cacheKey);
    }
  }

  // --- 🚀 دوال الجلب الجديدة للاستخدام في الواجهات ---

  // جلب التدريبات
  Future<List<dynamic>> getTrainings({bool forceRefresh = false}) {
    return fetchWithCache(
      cacheKey: 'CACHE_TRAININGS',
      fetcher: fetchTrainings,
      forceRefresh: forceRefresh,
    ).then(_sortTrainingsList);
  }

  // جلب المعدات
  Future<List<dynamic>> getEquipment({bool forceRefresh = false}) {
    return fetchWithCache(
      cacheKey: 'CACHE_EQUIPMENT',
      fetcher: fetchEquipment,
      forceRefresh: forceRefresh,
    );
  }

  // جلب المستخدمين (بالكاش)
  Future<List<dynamic>> getUsers({bool forceRefresh = false}) {
    return fetchWithCache(
      cacheKey: 'CACHE_USERS_FUTURE',
      fetcher: fetchUsers,
      forceRefresh: forceRefresh,
    );
  }

  // جلب المخزون (بالكاش)
  Future<List<dynamic>> getInventory({bool forceRefresh = false}) {
    return fetchWithCache(
      cacheKey: 'CACHE_INVENTORY_FUTURE',
      fetcher: fetchInventory,
      forceRefresh: forceRefresh,
    );
  }

  // جلب المسابقات (بالكاش)
  Future<List<dynamic>> getCompetitions({bool forceRefresh = false}) {
    return fetchWithCache(
      cacheKey: 'CACHE_COMPETITIONS_FUTURE',
      fetcher: fetchCompetitions,
      forceRefresh: forceRefresh,
    );
  }

  // جلب النتائج (بالكاش) - يدعم traineeUid اختياري
  Future<List<dynamic>> getResults({
    String? traineeUid,
    bool forceRefresh = false,
  }) {
    final cacheKey = traineeUid != null
        ? 'CACHE_RESULTS_$traineeUid'
        : 'CACHE_RESULTS_ALL';

    return fetchWithCache(
      cacheKey: cacheKey,
      fetcher: () => fetchResults(traineeUid: traineeUid),
      forceRefresh: forceRefresh,
    );
  }

  // جلب الملاحظات اليومية (بالكاش) - يدعم traineeUid اختياري
  Future<List<dynamic>> getDailyNotes({
    String? traineeUid,
    bool forceRefresh = false,
  }) {
    final cacheKey = traineeUid != null
        ? 'CACHE_DAILY_NOTES_$traineeUid'
        : 'CACHE_DAILY_NOTES_ALL';

    return fetchWithCache(
      cacheKey: cacheKey,
      fetcher: () => fetchDailyNotes(traineeUid: traineeUid),
      forceRefresh: forceRefresh,
    );
  }

  // دالة طلب التحليل المجمع من السيرفر
  Future<Map<String, dynamic>> analyzeBulkNotes(
    Map<String, List<String>> traineesNotes,
  ) async {
    try {
      final user = currentUser;
      final response = await http.post(
        Uri.parse('$baseUrl/analyze_bulk_notes'),
        headers: {'Content-Type': 'application/json'},
        body: json.encode({
          'traineesNotes': traineesNotes,
          'requester': {'email': user?['email']},
        }),
      );
      if (response.statusCode == 200) {
        return json.decode(response.body)['summaries'] ?? {};
      }
      return {};
    } catch (e) {
      return {};
    }
  }

  Stream<List<dynamic>> streamSteps(String tid) => _createSmartStream(
    fetcher: () => fetchSteps(tid),
    cacheKey: 'CACHE_STEPS_$tid',
    emitEmptyResults: true,
  );

  Future<bool> addTrainingStep(String tid, Map<String, dynamic> data) async {
    try {
      final response = await http.post(
        Uri.parse('$baseUrl/trainings/$tid/steps'),
        headers: {'Content-Type': 'application/json'},
        body: json.encode(data),
      );
      if (response.statusCode != 200) {
        _logError("ADD_STEP", response.body);
        return false;
      }

      await _invalidateStepsCache(tid);
      return true;
    } catch (e) {
      _logError("ADD_STEP", e.toString());
      return false;
    }
  }

  Future<bool> updateTrainingStep(
    String tid,
    String sid,
    Map<String, dynamic> data,
  ) async {
    try {
      final response = await http.put(
        Uri.parse('$baseUrl/trainings/$tid/steps/$sid'),
        headers: {'Content-Type': 'application/json'},
        body: json.encode(data),
      );
      if (response.statusCode != 200) {
        _logError("UPDATE_STEP", response.body);
        return false;
      }

      await _invalidateStepsCache(tid);
      return true;
    } catch (e) {
      _logError("UPDATE_STEP", e.toString());
      return false;
    }
  }

  Future<bool> deleteTrainingStep(String tid, String sid) async {
    try {
      final response = await http.delete(
        Uri.parse('$baseUrl/trainings/$tid/steps/$sid'),
      );
      if (response.statusCode != 200) {
        _logError("DELETE_STEP", response.body);
        return false;
      }

      await _invalidateStepsCache(tid);
      return true;
    } catch (e) {
      _logError("DELETE_STEP", e.toString());
      return false;
    }
  }

  // ===========================================================================
  // 5. Results & Notes
  // ===========================================================================

  Future<List<dynamic>> fetchResults({String? traineeUid}) async {
    try {
      String url = '$baseUrl/results';
      if (traineeUid != null) url += '?traineeUid=$traineeUid';
      final response = await http.get(Uri.parse(url));
      if (response.statusCode == 200) {
        return List<dynamic>.from(json.decode(response.body));
      }
      _logError("FETCH_RESULTS", "Status: ${response.statusCode}");
      return [];
    } catch (e) {
      _logError("FETCH_RESULTS", e.toString());
      return [];
    }
  }

  Future<bool> addResult(Map<String, dynamic> data) async {
    try {
      final response = await http.post(
        Uri.parse('$baseUrl/results'),
        headers: {'Content-Type': 'application/json'},
        body: json.encode(data),
      );
      if (response.statusCode != 200) {
        _logError("ADD_RESULT", response.body);
        return false;
      }

      await _invalidateResultsCache(traineeUid: data['traineeUid']?.toString());
      return true;
    } catch (e) {
      _logError("ADD_RESULT", e.toString());
      return false;
    }
  }

  Future<OfflineSubmitStatus> submitResultWithOfflineFallback(
    Map<String, dynamic> data,
  ) async {
    final payload = Map<String, dynamic>.from(data);
    payload['clientMutationId'] ??= createClientMutationId('result');

    final saved = await addResult(payload);
    if (saved) {
      return OfflineSubmitStatus.synced;
    }

    final connectivity = await testServerConnectivity();
    if (connectivity['success'] == true) {
      return OfflineSubmitStatus.failed;
    }

    await OfflineOutboxService.instance.enqueue(
      type: OfflineMutationType.addResult,
      payload: payload,
    );
    return OfflineSubmitStatus.queued;
  }

  Future<List<dynamic>> fetchDailyNotes({String? traineeUid}) async {
    try {
      String url = '$baseUrl/daily_notes';
      if (traineeUid != null) url += '?traineeUid=$traineeUid';
      final response = await http.get(Uri.parse(url));
      if (response.statusCode == 200) {
        return List<dynamic>.from(json.decode(response.body));
      }
      _logError("FETCH_NOTES", "Status: ${response.statusCode}");
      return [];
    } catch (e) {
      _logError("FETCH_NOTES", e.toString());
      return [];
    }
  }

  Future<bool> addDailyNote(Map<String, dynamic> data) async {
    try {
      if (data['date'] != null && data['date'] is DateTime) {
        data['date'] = (data['date'] as DateTime).toIso8601String();
      }
      final response = await http.post(
        Uri.parse('$baseUrl/daily_notes'),
        headers: {'Content-Type': 'application/json'},
        body: json.encode(data),
      );
      if (response.statusCode != 200) {
        _logError("ADD_NOTE", response.body);
        return false;
      }

      await _invalidateDailyNotesCache(
        traineeUid: data['traineeUid']?.toString(),
      );
      return true;
    } catch (e) {
      _logError("ADD_NOTE", e.toString());
      return false;
    }
  }

  Future<OfflineSubmitStatus> submitDailyNoteWithOfflineFallback(
    Map<String, dynamic> data,
  ) async {
    final payload = Map<String, dynamic>.from(data);
    payload['clientMutationId'] ??= createClientMutationId('daily_note');

    final saved = await addDailyNote(payload);
    if (saved) {
      return OfflineSubmitStatus.synced;
    }

    final connectivity = await testServerConnectivity();
    if (connectivity['success'] == true) {
      return OfflineSubmitStatus.failed;
    }

    await OfflineOutboxService.instance.enqueue(
      type: OfflineMutationType.addDailyNote,
      payload: payload,
    );
    return OfflineSubmitStatus.queued;
  }

  Future<bool> updateDailyNote(String id, Map<String, dynamic> data) async {
    try {
      if (data['date'] != null && data['date'] is DateTime) {
        data['date'] = (data['date'] as DateTime).toIso8601String();
      }
      final response = await http.put(
        Uri.parse('$baseUrl/daily_notes/$id'),
        headers: {'Content-Type': 'application/json'},
        body: json.encode(data),
      );
      if (response.statusCode != 200) {
        _logError("UPDATE_NOTE", response.body);
        return false;
      }

      await _invalidateDailyNotesCache(
        traineeUid: data['traineeUid']?.toString(),
      );
      return true;
    } catch (e) {
      _logError("UPDATE_NOTE", e.toString());
      return false;
    }
  }

  Future<bool> deleteDailyNote(String id, {String? traineeUid}) async {
    try {
      final response = await http.delete(Uri.parse('$baseUrl/daily_notes/$id'));
      if (response.statusCode != 200) {
        _logError("DELETE_NOTE", response.body);
        return false;
      }

      await _invalidateDailyNotesCache(traineeUid: traineeUid);
      return true;
    } catch (e) {
      _logError("DELETE_NOTE", e.toString());
      return false;
    }
  }

  // ===========================================================================
  // 6. Competitions
  // ===========================================================================

  Stream<List<dynamic>> streamCompetitions() => _createSmartStream(
    fetcher: fetchCompetitions,
    cacheKey: 'CACHE_COMPETITIONS',
  );

  Future<List<dynamic>> fetchCompetitions() async {
    try {
      final response = await http.get(Uri.parse('$baseUrl/competitions'));
      if (response.statusCode == 200) {
        return List<dynamic>.from(json.decode(response.body));
      }
      _logError("FETCH_COMPETITIONS", "Status: ${response.statusCode}");
      return [];
    } catch (e) {
      _logError("FETCH_COMPETITIONS", e.toString());
      return [];
    }
  }

  Future<bool> addCompetition(Map<String, dynamic> data) async {
    try {
      final response = await http.post(
        Uri.parse('$baseUrl/competitions'),
        headers: {'Content-Type': 'application/json'},
        body: json.encode(data),
      );
      if (response.statusCode != 200) {
        _logError("ADD_COMPETITION", response.body);
      }
      return true;
    } catch (e) {
      _logError("ADD_COMPETITION", e.toString());
      return false;
    }
  }

  Future<bool> updateCompetition(String id, Map<String, dynamic> data) async {
    try {
      final response = await http.put(
        Uri.parse('$baseUrl/competitions/$id'),
        headers: {'Content-Type': 'application/json'},
        body: json.encode(data),
      );
      if (response.statusCode != 200) {
        _logError("UPDATE_COMPETITION", response.body);
      }
      return true;
    } catch (e) {
      _logError("UPDATE_COMPETITION", e.toString());
      return false;
    }
  }

  Future<bool> deleteCompetition(String id) async {
    try {
      final response = await http.delete(
        Uri.parse('$baseUrl/competitions/$id'),
      );
      if (response.statusCode != 200) {
        _logError("DELETE_COMPETITION", response.body);
      }
      return true;
    } catch (e) {
      _logError("DELETE_COMPETITION", e.toString());
      return false;
    }
  }

  Stream<List<dynamic>> streamCompetitionEntries(String id) =>
      _createSmartStream(
        fetcher: () => fetchCompetitionEntries(id),
        cacheKey: 'CACHE_COMP_ENTRIES_$id',
      );

  Future<List<dynamic>> fetchCompetitionEntries(String id) async {
    try {
      final response = await http.get(
        Uri.parse('$baseUrl/competition_entries?competitionId=$id'),
      );
      if (response.statusCode == 200) {
        return List<dynamic>.from(json.decode(response.body));
      }
      _logError("FETCH_COMP_ENTRIES", "Status: ${response.statusCode}");
      return [];
    } catch (e) {
      _logError("FETCH_COMP_ENTRIES", e.toString());
      return [];
    }
  }

  Future<List<dynamic>> fetchCompetitionEntriesForTrainee(
    String traineeUid,
  ) async {
    try {
      final response = await http.get(
        Uri.parse(
          '$baseUrl/competition_entries?traineeUid=${Uri.encodeQueryComponent(traineeUid)}',
        ),
      );
      if (response.statusCode == 200) {
        return List<dynamic>.from(json.decode(response.body));
      }
      _logError("FETCH_TRAINEE_COMP_ENTRIES", "Status: ${response.statusCode}");
      return [];
    } catch (e) {
      _logError("FETCH_TRAINEE_COMP_ENTRIES", e.toString());
      return [];
    }
  }

  Future<List<dynamic>> getCompetitionEntriesForTrainee({
    required String traineeUid,
    bool forceRefresh = false,
  }) {
    return fetchWithCache(
      cacheKey: 'CACHE_COMP_ENTRIES_TRAINEE_$traineeUid',
      fetcher: () => fetchCompetitionEntriesForTrainee(traineeUid),
      forceRefresh: forceRefresh,
    );
  }

  Future<bool> addCompetitionEntry(Map<String, dynamic> data) async {
    try {
      final response = await http.post(
        Uri.parse('$baseUrl/competition_entries'),
        headers: {'Content-Type': 'application/json'},
        body: json.encode(data),
      );
      if (response.statusCode != 200) {
        _logError("ADD_COMP_ENTRY", response.body);
        return false;
      }

      await _invalidateCompetitionEntriesCache(
        competitionId: data['competitionId']?.toString(),
        traineeUid: data['traineeUid']?.toString(),
      );
      return true;
    } catch (e) {
      _logError("ADD_COMP_ENTRY", e.toString());
      return false;
    }
  }

  Future<OfflineSubmitStatus> submitCompetitionEntryWithOfflineFallback(
    Map<String, dynamic> data,
  ) async {
    final payload = Map<String, dynamic>.from(data);
    payload['clientMutationId'] ??= createClientMutationId('competition_entry');

    final saved = await addCompetitionEntry(payload);
    if (saved) {
      return OfflineSubmitStatus.synced;
    }

    final connectivity = await testServerConnectivity();
    if (connectivity['success'] == true) {
      return OfflineSubmitStatus.failed;
    }

    await OfflineOutboxService.instance.enqueue(
      type: OfflineMutationType.addCompetitionEntry,
      payload: payload,
    );
    return OfflineSubmitStatus.queued;
  }

  // ===========================================================================
  // 7. Schedule
  // ===========================================================================

  Stream<List<dynamic>> streamSchedule({required String traineeId}) =>
      _createSmartStream(
        fetcher: () => fetchSchedule(traineeId),
        cacheKey: 'CACHE_SCHEDULE_$traineeId',
      );

  Future<List<dynamic>> fetchSchedule(String id) async {
    try {
      final response = await http.get(
        Uri.parse('$baseUrl/schedule?traineeId=$id'),
      );
      if (response.statusCode == 200) {
        return List<dynamic>.from(json.decode(response.body));
      }
      _logError("FETCH_SCHEDULE", "Status: ${response.statusCode}");
      return [];
    } catch (e) {
      _logError("FETCH_SCHEDULE", e.toString());
      return [];
    }
  }

  Future<bool> addScheduleEvent(Map<String, dynamic> data) async {
    try {
      if (data['startTime'] != null) {
        data['startTime'] = data['startTime'].toIso8601String();
      }
      if (data['endTime'] != null) {
        data['endTime'] = data['endTime'].toIso8601String();
      }
      final response = await http.post(
        Uri.parse('$baseUrl/schedule'),
        headers: {'Content-Type': 'application/json'},
        body: json.encode(data),
      );
      if (response.statusCode != 200) _logError("ADD_SCHEDULE", response.body);
      return true;
    } catch (e) {
      _logError("ADD_SCHEDULE", e.toString());
      return false;
    }
  }

  // ===========================================================================
  // 8. Favorites & Progress
  // ===========================================================================

  Stream<List<dynamic>> streamUserFavorites(String id) => _createSmartStream(
    fetcher: () => fetchUserFavorites(id),
    cacheKey: 'CACHE_FAVS_$id',
  );

  Future<List<dynamic>> fetchUserFavorites(String id) async {
    try {
      final res = await http.get(
        Uri.parse('$baseUrl/user_favorites?trainerId=$id'),
      );
      if (res.statusCode == 200) {
        return List<dynamic>.from(json.decode(res.body));
      }
      _logError("FETCH_FAVS", "Status: ${res.statusCode}");
      return [];
    } catch (e) {
      _logError("FETCH_FAVS", e.toString());
      return [];
    }
  }

  Future<bool> toggleTrainingFavorite(
    String trainerId,
    String trainingId,
    bool isFavorite, {
    String? docId,
  }) async {
    try {
      http.Response response;
      if (isFavorite && docId != null) {
        response = await http.delete(
          Uri.parse('$baseUrl/user_favorites/$docId'),
        );
      } else {
        response = await http.post(
          Uri.parse('$baseUrl/user_favorites'),
          headers: {'Content-Type': 'application/json'},
          body: json.encode({'trainerId': trainerId, 'trainingId': trainingId}),
        );
      }
      if (response.statusCode != 200) _logError("TOGGLE_FAV", response.body);
      return true;
    } catch (e) {
      _logError("TOGGLE_FAV", e.toString());
      return false;
    }
  }

  Stream<List<dynamic>> streamUserFavoriteCompetitions(String id) =>
      _createSmartStream(
        fetcher: () => fetchUserFavoriteCompetitions(id),
        cacheKey: 'CACHE_FAV_COMPS_$id',
      );

  Future<List<dynamic>> fetchUserFavoriteCompetitions(String id) async {
    try {
      final res = await http.get(
        Uri.parse('$baseUrl/user_favorite_competitions?trainerId=$id'),
      );
      if (res.statusCode == 200) {
        return List<dynamic>.from(json.decode(res.body));
      }
      _logError("FETCH_FAV_COMPS", "Status: ${res.statusCode}");
      return [];
    } catch (e) {
      _logError("FETCH_FAV_COMPS", e.toString());
      return [];
    }
  }

  Stream<List<dynamic>> streamStepProgress(String uid, String tid) =>
      _createSmartStream(
        fetcher: () => fetchStepProgress(uid, tid),
        cacheKey: 'CACHE_STEP_${uid}_$tid',
      );

  Future<List<dynamic>> fetchStepProgress(String uid, String tid) async {
    try {
      final res = await http.get(
        Uri.parse('$baseUrl/step_progress?userId=$uid&trainingId=$tid'),
      );
      if (res.statusCode == 200) {
        return List<dynamic>.from(json.decode(res.body));
      }
      _logError("FETCH_PROGRESS", "Status: ${res.statusCode}");
      return [];
    } catch (e) {
      _logError("FETCH_PROGRESS", e.toString());
      return [];
    }
  }

  Future<bool> setStepProgress(
    String uid,
    String tid,
    String sid,
    bool isCompleted,
  ) async {
    try {
      final cacheKey = 'CACHE_STEP_${uid}_$tid';
      http.Response response;
      if (isCompleted) {
        response = await http.post(
          Uri.parse('$baseUrl/step_progress'),
          headers: {'Content-Type': 'application/json'},
          body: json.encode({
            'userId': uid,
            'trainingId': tid,
            'stepId': sid,
            'completedAt': DateTime.now().toIso8601String(),
          }),
        );
      } else {
        response = await http.delete(
          Uri.parse('$baseUrl/step_progress'),
          headers: {'Content-Type': 'application/json'},
          body: json.encode({'userId': uid, 'trainingId': tid, 'stepId': sid}),
        );
      }
      if (response.statusCode != 200) {
        _logError("SET_PROGRESS", response.body);
        return false;
      }

      await _invalidateCacheKey(cacheKey);
      _log(
        "SET_PROGRESS",
        "Updated step progress uid=$uid tid=$tid sid=$sid completed=$isCompleted and invalidated $cacheKey",
      );
      return true;
    } catch (e) {
      _logError("SET_PROGRESS", e.toString());
      return false;
    }
  }

  // ===========================================================================
  // 9. Org, Config & AI
  // ===========================================================================

  Future<List<dynamic>> fetchOrgNodes() async {
    try {
      final res = await http.get(Uri.parse('$baseUrl/org_nodes'));
      if (res.statusCode == 200) {
        return List<dynamic>.from(json.decode(res.body));
      }
      _logError("FETCH_ORG", "Status: ${res.statusCode}");
      return [];
    } catch (e) {
      _logError("FETCH_ORG", e.toString());
      return [];
    }
  }

  Future<bool> addOrgNode(Map<String, dynamic> data) async {
    try {
      final response = await http.post(
        Uri.parse('$baseUrl/org_nodes'),
        headers: {'Content-Type': 'application/json'},
        body: json.encode(data),
      );
      if (response.statusCode != 200) _logError("ADD_ORG", response.body);
      return true;
    } catch (e) {
      _logError("ADD_ORG", e.toString());
      return false;
    }
  }

  Future<bool> updateOrgNode(String id, Map<String, dynamic> data) async {
    try {
      final response = await http.put(
        Uri.parse('$baseUrl/org_nodes/$id'),
        headers: {'Content-Type': 'application/json'},
        body: json.encode(data),
      );
      if (response.statusCode != 200) _logError("UPDATE_ORG", response.body);
      return true;
    } catch (e) {
      _logError("UPDATE_ORG", e.toString());
      return false;
    }
  }

  Future<bool> deleteOrgNode(String id) async {
    try {
      final response = await http.delete(Uri.parse('$baseUrl/org_nodes/$id'));
      if (response.statusCode != 200) _logError("DELETE_ORG", response.body);
      return true;
    } catch (e) {
      _logError("DELETE_ORG", e.toString());
      return false;
    }
  }

  // ✅ تم التعديل لجلب البيانات فوراً ثم التكرار كل 60 ثانية
  Stream<Map<String, dynamic>> streamAppConfig() {
    late StreamController<Map<String, dynamic>> controller;
    Timer? timer;

    controller = StreamController<Map<String, dynamic>>.broadcast(
      onListen: () async {
        // 1. جلب البيانات فوراً عند الاستماع
        controller.add(await fetchAppConfig());

        // 2. تشغيل المؤقت لتحديث البيانات كل 60 ثانية من server.js
        timer = Timer.periodic(const Duration(seconds: 60), (_) async {
          controller.add(await fetchAppConfig());
        });
      },
      onCancel: () {
        timer?.cancel();
      },
    );

    return controller.stream;
  }

  Map<String, dynamic> _getDefaultConfig() {
    return {
      'isEnabled': true,
      'minVersion': '1.0.0',
      'latestVersion': '1.0.2',
      'updateRequired': false,
      'updateUrl': '',
      'updateMessage': 'تحديث جديد متاح',
    };
  }

  // قراءة الإعدادات من server.js الذي يقرأ من Firebase ويقوم بالمقارنات
  Future<Map<String, dynamic>> fetchAppConfig() async {
    try {
      print('🌐 [FETCH_CONFIG] Requesting: $baseUrl/app_config');
      final response = await http.get(Uri.parse('$baseUrl/app_config'));

      if (response.statusCode == 200) {
        final config = Map<String, dynamic>.from(json.decode(response.body));
        print('✅ [FETCH_CONFIG] Success: $config');
        return config;
      }

      print('⚠️ [FETCH_CONFIG] Failed with status: ${response.statusCode}');
      _logError("FETCH_CONFIG", "Status: ${response.statusCode}");
      final defaultConfig = _getDefaultConfig();
      print('🔄 [FETCH_CONFIG] Using default config: $defaultConfig');
      return defaultConfig;
    } catch (e) {
      print('❌ [FETCH_CONFIG] Error: $e');
      _logError("FETCH_CONFIG", e.toString());
      final defaultConfig = _getDefaultConfig();
      print(
        '🔄 [FETCH_CONFIG] Using default config due to error: $defaultConfig',
      );
      return defaultConfig;
    }
  }

  Future<String> analyzeNotes(List<String> notes) async {
    try {
      final user = currentUser;
      final response = await http.post(
        Uri.parse('$baseUrl/analyze_notes'),
        headers: {'Content-Type': 'application/json'},
        body: json.encode({
          'notes': notes,
          'requester': {'email': user?['email']},
        }),
      );

      if (response.statusCode == 200) {
        final data = json.decode(response.body);
        return data['summary'] ?? 'لا يوجد رد من الذكاء الاصطناعي.';
      }
      _logError("AI_ANALYZE", "Status: ${response.statusCode}");
      return 'فشل التحليل (خطأ ${response.statusCode})';
    } catch (e) {
      _logError("AI_ANALYZE", e.toString());
      return 'حدث خطأ في الاتصال بالسيرفر.';
    }
  }

  Future<Map<String, dynamic>> aiAdminQuery({
    required String question,
    required Map<String, bool> scope,
    String mode = 'general',
    int limit = 50, // ⚡ حد افتراضي 50 بدلاً من 200 لتقليل الاستهلاك
    String editId = '', // ID للتعديل
    String trainingId = '', // ID للتدريب عند التعامل مع الخطوات
  }) async {
    try {
      // ⚡ تحقق من وجود نفس الاستعلام في الذاكرة المؤقتة
      final cacheKey = 'AI_QUERY_${question}_${mode}_${scope.toString()}';
      final cached = _memoryCache[cacheKey];
      if (cached != null && !cached.isExpired) {
        return {
          'success': true,
          'answer': (cached.data.isNotEmpty ? cached.data[0] : ''),
          'cached': true,
        };
      }

      final user = currentUser;
      final response = await http.post(
        Uri.parse('$baseUrl/ai_admin_query'),
        headers: {'Content-Type': 'application/json'},
        body: json.encode({
          'question': question,
          'mode': mode,
          'scope': scope,
          'limit': limit, // ⚡ إرسال الحد للسيرفر
          'editId': editId, // إرسال ID للتعديل
          'trainingId': trainingId, // إرسال ID للتدريب
          'requester': {
            'uid': user?['uid'] ?? user?['id'],
            'role': user?['role'],
            'email': user?['email'],
          },
        }),
      );

      if (response.statusCode == 200) {
        final data = json.decode(response.body) as Map<String, dynamic>;
        final answer = data['answer']?.toString() ?? '';

        // ⚡ حفظ النتيجة في الذاكرة المؤقتة لمدة 10 دقائق
        _memoryCache[cacheKey] = CachedData([
          answer,
        ], DateTime.now().add(const Duration(minutes: 10)));

        // 💾 حفظ تلقائياً في السجل المحلي
        final historyItem = AiQueryHistory(
          id: DateTime.now().millisecondsSinceEpoch.toString(),
          question: question,
          answer: answer,
          mode: mode,
          scope: scope,
          timestamp: DateTime.now(),
          userName: user?['displayName'] ?? user?['email'] ?? 'Unknown',
          dataLimit: limit,
        );
        await saveAiQueryToHistory(historyItem);

        return {'success': true, 'answer': answer};
      }

      _logError(
        "AI_ADMIN",
        "Status: ${response.statusCode} - ${response.body}",
      );
      return {
        'success': false,
        'error': 'فشل الطلب (خطأ ${response.statusCode})',
      };
    } catch (e) {
      _logError("AI_ADMIN", e.toString());
      return {'success': false, 'error': 'تعذر الاتصال بالسيرفر.'};
    }
  }

  Future<bool> updateAppConfig(Map<String, dynamic> data) async {
    try {
      // إرسال البيانات إلى server.js ليقوم بالحفظ والتحقق من Firebase
      final response = await http.post(
        Uri.parse('$baseUrl/app_config'),
        headers: {'Content-Type': 'application/json'},
        body: json.encode(data),
      );

      if (response.statusCode == 200) {
        return true;
      }

      _logError(
        "UPDATE_CONFIG",
        "Status: ${response.statusCode} - ${response.body}",
      );
      return false;
    } catch (e) {
      _logError("UPDATE_CONFIG", e.toString());
      return false;
    }
  }

  // ===========================================================================
  // 10. System Errors Fetching (خاص بالمدير)
  // ===========================================================================

  Stream<List<dynamic>> streamSystemErrors() =>
      _createSmartStream(fetcher: fetchSystemErrors, cacheKey: 'CACHE_ERRORS');

  Future<List<dynamic>> fetchSystemErrors() async {
    try {
      final response = await http.get(Uri.parse('$baseUrl/system_errors'));
      if (response.statusCode == 200) {
        return List<dynamic>.from(json.decode(response.body));
      }
      return [];
    } catch (e) {
      // لا نسجل خطأ جلب الأخطاء لتجنب الدوران اللانهائي
      print("Error fetching logs: $e");
      return [];
    }
  }

  Future<void> deleteErrorLog(String id) async {
    try {
      await http.delete(Uri.parse('$baseUrl/system_errors/$id'));
    } catch (e) {
      print("Error deleting log: $e");
    }
  }

  // ===========================================================================
  // 11. Core Engine (Smart Stream & Disk Cache)
  // ===========================================================================

  Stream<List<dynamic>> _createSmartStream({
    required Future<List<dynamic>> Function() fetcher,
    required String cacheKey,
    bool emitEmptyResults = false,
  }) {
    late StreamController<List<dynamic>> controller;
    Timer? timer;

    void tick() async {
      if (controller.isClosed) return;

      // ⚡ تحقق من الذاكرة المؤقتة أولاً قبل الطلب من السيرفر
      final cachedInMemory = _memoryCache[cacheKey];
      if (cachedInMemory != null && !cachedInMemory.isExpired) {
        // البيانات موجودة في الذاكرة وصالحة، لا حاجة للطلب
        if (!controller.isClosed) {
          controller.add(cachedInMemory.data);
        }
        return;
      }

      try {
        final data = await fetcher();
        if (!controller.isClosed && (emitEmptyResults || data.isNotEmpty)) {
          controller.add(data);
          _saveToDisk(cacheKey, data);
          // ⚡ حفظ في الذاكرة المؤقتة مع وقت انتهاء الصلاحية
          _memoryCache[cacheKey] = CachedData(
            data,
            DateTime.now().add(_cacheTTL),
          );
        }
      } catch (e) {
        // Errors are logged inside fetchers now
      }
    }

    void start() async {
      // تحقق من memory cache أولاً
      final cachedInMemory = _memoryCache[cacheKey];
      if (cachedInMemory != null && !cachedInMemory.isExpired) {
        if (!controller.isClosed) {
          controller.add(cachedInMemory.data);
        }
      } else {
        // جلب من disk cache
        final cachedData = await _loadFromDisk(cacheKey);
        if (cachedData.isNotEmpty && !controller.isClosed) {
          controller.add(cachedData);
          // حفظ في memory أيضاً
          _memoryCache[cacheKey] = CachedData(
            cachedData,
            DateTime.now().add(_cacheTTL),
          );
        }
      }
      tick();
      timer = Timer.periodic(pollingInterval, (_) => tick());
    }

    void stop() {
      timer?.cancel();
    }

    controller = StreamController<List<dynamic>>(
      onListen: start,
      onCancel: stop,
    );

    return controller.stream.asBroadcastStream();
  }

  Future<void> _saveToDisk(String key, List<dynamic> data) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(key, json.encode(data));
    } catch (e) {
      print("Cache Save Error ($key): $e");
    }
  }

  Map<String, dynamic> _buildRequesterPayload() {
    final requester = Map<String, dynamic>.from(currentUser ?? {});
    requester['uid'] = requester['uid'] ?? requester['id'];
    return requester;
  }

  Map<String, dynamic> _withRequester(Map<String, dynamic> data) {
    final payload = Map<String, dynamic>.from(data);
    payload['requester'] = _buildRequesterPayload();
    return payload;
  }

  String? _normalizeDateValue(dynamic value) {
    if (value == null) return null;
    if (value is DateTime) return value.toIso8601String();
    if (value is String) return value;
    return value.toString();
  }

  Future<List<dynamic>> _loadFromDisk(String key) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      if (prefs.containsKey(key)) {
        final String? dataString = prefs.getString(key);
        if (dataString != null) {
          return List<dynamic>.from(json.decode(dataString));
        }
      }
    } catch (e) {
      print("Cache Load Error ($key): $e");
    }
    return [];
  }

  /// ⚡ تنظيف الذاكرة المؤقتة من البيانات المنتهية الصلاحية
  void cleanExpiredCache() {
    _memoryCache.removeWhere((key, value) => value.isExpired);
  }

  /// ⚡ مسح كل الذاكرة المؤقتة (للإدمنز فقط أو عند الحاجة)
  /// ⚡ مسح كل الذاكرة المؤقتة (للإدمنز فقط أو عند الحاجة)
  Future<void> clearAllCache() async {
    _memoryCache.clear();
    final prefs = await SharedPreferences.getInstance();
    final keys = prefs.getKeys().where((k) => k.startsWith('CACHE_')).toList();
    for (final key in keys) {
      await prefs.remove(key);
    }
    _log("CACHE_SYSTEM", "تم مسح جميع بيانات الكاش بنجاح");
  }

  // ===========================================================================
  // 12. نظام حفظ سجل استعلامات الذكاء الاصطناعي محلياً
  // ===========================================================================

  static const String _aiHistoryKey = 'AI_QUERY_HISTORY';
  static const int _maxHistoryItems = 100; // الحد الأقصى للسجلات المحفوظة

  /// حفظ استعلام جديد في السجل المحلي
  Future<bool> saveAiQueryToHistory(AiQueryHistory query) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final List<AiQueryHistory> history = await getAiQueryHistory();

      // إضافة الاستعلام الجديد في البداية
      history.insert(0, query);

      // الاحتفاظ بآخر _maxHistoryItems فقط
      if (history.length > _maxHistoryItems) {
        history.removeRange(_maxHistoryItems, history.length);
      }

      // تحويل إلى JSON وحفظ
      final jsonList = history.map((q) => q.toJson()).toList();
      await prefs.setString(_aiHistoryKey, json.encode(jsonList));

      final preview = query.question.length > 30
          ? '${query.question.substring(0, 30)}...'
          : query.question;
      _log("AI_HISTORY", "Saved query: $preview");
      return true;
    } catch (e) {
      _logError("AI_HISTORY_SAVE", e.toString());
      return false;
    }
  }

  /// جلب جميع السجلات المحفوظة
  Future<List<AiQueryHistory>> getAiQueryHistory() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final String? data = prefs.getString(_aiHistoryKey);

      if (data == null || data.isEmpty) {
        return [];
      }

      final List<dynamic> jsonList = json.decode(data);
      return jsonList.map((json) => AiQueryHistory.fromJson(json)).toList();
    } catch (e) {
      _logError("AI_HISTORY_GET", e.toString());
      return [];
    }
  }

  /// البحث في السجل بكلمة مفتاحية
  Future<List<AiQueryHistory>> searchAiQueryHistory(String keyword) async {
    try {
      final List<AiQueryHistory> allHistory = await getAiQueryHistory();
      final lowerKeyword = keyword.toLowerCase();

      return allHistory.where((query) {
        return query.question.toLowerCase().contains(lowerKeyword) ||
            query.answer.toLowerCase().contains(lowerKeyword) ||
            query.getModeLabel().toLowerCase().contains(lowerKeyword);
      }).toList();
    } catch (e) {
      _logError("AI_HISTORY_SEARCH", e.toString());
      return [];
    }
  }

  /// حذف استعلام محدد من السجل
  Future<bool> deleteAiQueryFromHistory(String queryId) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final List<AiQueryHistory> history = await getAiQueryHistory();

      // إزالة الاستعلام المطلوب
      history.removeWhere((q) => q.id == queryId);

      // حفظ القائمة المحدثة
      final jsonList = history.map((q) => q.toJson()).toList();
      await prefs.setString(_aiHistoryKey, json.encode(jsonList));

      _log("AI_HISTORY", "Deleted query: $queryId");
      return true;
    } catch (e) {
      _logError("AI_HISTORY_DELETE", e.toString());
      return false;
    }
  }

  /// مسح جميع السجلات
  Future<bool> clearAiQueryHistory() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.remove(_aiHistoryKey);
      _log("AI_HISTORY", "Cleared all history");
      return true;
    } catch (e) {
      _logError("AI_HISTORY_CLEAR", e.toString());
      return false;
    }
  }

  // ===========================================================================
  // 🏆 مسارات نظام الاختبارات والمسابقات (Quizzes System)
  // ===========================================================================

  /// 1. جلب الاختبارات المتاحة (مع فلترة اختيارية حسب المستوى)
  Future<List<dynamic>> fetchQuizzes({int? level}) async {
    try {
      // إذا تم تمرير مستوى، سيجلب اختبارات هذا المستوى فقط، وإلا سيجلب الجميع
      final String url = level != null
          ? '$baseUrl/quizzes?level=$level'
          : '$baseUrl/quizzes';
      final response = await http.get(Uri.parse(url));

      if (response.statusCode == 200) {
        return json.decode(response.body);
      } else {
        throw Exception('فشل في جلب الاختبارات: ${response.statusCode}');
      }
    } catch (e) {
      _log("FETCH_QUIZZES_ERROR", e.toString());
      throw Exception('تعذر الاتصال بالخادم لجلب الاختبارات');
    }
  }

  /// 2. إضافة اختبار جديد (خاص بلوحة المدير)
  Future<Map<String, dynamic>> addQuiz({
    required String title,
    required String description,
    required int level,
    required String type,
    required List<Map<String, dynamic>> questions,
  }) async {
    try {
      final response = await http.post(
        Uri.parse('$baseUrl/quizzes'),
        headers: {'Content-Type': 'application/json'},
        body: json.encode({
          'title': title,
          'description': description,
          'level': level,
          'type': type,
          'questions': questions,
          'requester': ApiService
              .currentUser, // تمرير بيانات المدير للتحقق من الصلاحيات الأمنية
        }),
      );

      if (response.statusCode == 200) {
        return json.decode(response.body);
      } else {
        throw Exception('فشل في إضافة الاختبار: ${response.body}');
      }
    } catch (e) {
      _log("ADD_QUIZ_ERROR", e.toString());
      throw Exception('تعذر الاتصال بالخادم لإضافة الاختبار');
    }
  }

  // حذف اختبار
  Future<void> deleteQuiz(String quizId) async {
    final response = await http.delete(Uri.parse('$baseUrl/quizzes/$quizId'));
    if (response.statusCode != 200) throw Exception('فشل حذف الاختبار');
  }

  // تحديث اختبار
  Future<void> updateQuiz(String quizId, Map<String, dynamic> data) async {
    final response = await http.put(
      Uri.parse('$baseUrl/quizzes/$quizId'),
      headers: {"Content-Type": "application/json"},
      body: json.encode(data),
    );
    if (response.statusCode != 200) throw Exception('فشل تحديث الاختبار');
  }

  // تغيير صلاحية رؤية صفحة "تقدمي"
  Future<void> toggleProgressAccess(String uid, bool canView) async {
    final response = await http.post(
      Uri.parse('$baseUrl/users/toggle-progress-access'),
      headers: {"Content-Type": "application/json"},
      body: json.encode({'uid': uid, 'canView': canView}),
    );
    if (response.statusCode != 200) {
      throw Exception('فشل تحديث الصلاحية');
    }
  }

  // تغيير صلاحية رؤية سجل "المسابقات"
  // تغيير صلاحية رؤية سجل "المسابقات"
  Future<void> toggleCompetitionsAccess(String uid, bool canView) async {
    print("📡 إرسال الطلب إلى: $baseUrl/users/toggle-competitions-access");
    final response = await http.post(
      Uri.parse('$baseUrl/users/toggle-competitions-access'),
      headers: {"Content-Type": "application/json"},
      body: json.encode({'uid': uid, 'canView': canView}),
    );

    if (response.statusCode != 200) {
      // 👈 هذا السطر سيكشف لنا السر في شاشة الـ Log
      print(
        "❌ السيرفر رفض الطلب. الكود: ${response.statusCode}, السبب: ${response.body}",
      );
      throw Exception('فشل تحديث تصريح المسابقات');
    } else {
      print("✅ تم قبول الطلب وتحديث المسابقات في السيرفر!");
    }
  }

  // جلب قائمة المتدربين للإدارة
  Future<List<dynamic>> fetchAllTrainees() async {
    final response = await http.get(Uri.parse('$baseUrl/users/trainees'));
    if (response.statusCode == 200) {
      return json.decode(response.body);
    } else {
      throw Exception('فشل جلب قائمة المتدربين');
    }
  }

  /// تصفير نقاط قائمة النخبة (بدء موسم جديد)
  Future<bool> resetLeaderboard() async {
    try {
      final response = await http.post(
        Uri.parse('$baseUrl/admin/leaderboard/reset'),
        headers: {"Content-Type": "application/json"},
      );
      return response.statusCode == 200;
    } catch (e) {
      print("RESET_LEADERBOARD_ERROR: $e");
      return false;
    }
  }

  // تغيير صلاحية الدخول للقسم المتقدم
  Future<void> toggleAdvancedAccess(String uid, bool hasAccess) async {
    final response = await http.post(
      Uri.parse('$baseUrl/users/toggle-advanced-access'),
      headers: {"Content-Type": "application/json"},
      body: json.encode({'uid': uid, 'hasAccess': hasAccess}),
    );
    if (response.statusCode != 200) throw Exception('فشل تحديث الصلاحية');
  }

  // جلب بيانات المتدرب للتحقق من صلاحية "تقدمي"
  Future<Map<String, dynamic>> fetchUserData(String uid) async {
    final response = await http.get(Uri.parse('$baseUrl/users/$uid'));
    if (response.statusCode == 200) {
      final data = json.decode(response.body);
      // التحقق مما إذا كان المستخدم موجوداً فعلاً في قاعدة البيانات
      if (data.containsKey('error') && data['error'] == 'NF') {
        throw Exception('المتدرب غير مسجل في النظام');
      }
      return data;
    } else {
      throw Exception('فشل الاتصال بالسيرفر: ${response.statusCode}');
    }
  }

  /// إرسال استعلام ذكي مخصص للإدارة (مثل توليد الاختبارات والتحليلات الاستراتيجية)
  /// إرسال استعلام ذكي مخصص للإدارة
  Future<Map<String, dynamic>> sendAiAdminQuery({
    required String question,
    required String mode,
    required Map<String, bool> scope,
  }) async {
    try {
      final user = ApiService.currentUser;
      final String uid = user?['uid'] ?? user?['id'] ?? '';

      final response = await http.post(
        Uri.parse('$baseUrl/ai_admin_query'),
        headers: {'Content-Type': 'application/json'},
        body: json.encode({
          'question': question,
          'mode': mode,
          'scope': scope,
          'requester': {'uid': uid, 'role': user?['role'] ?? 'admin'},
        }),
      );

      if (response.statusCode == 200) {
        return json.decode(response.body);
      } else {
        Map<String, dynamic> errorBody = {};
        try {
          errorBody = json.decode(response.body);
        } catch (_) {}

        // 🚀 التعديل هنا: استخراج التفاصيل الدقيقة للخطأ من السيرفر
        final String errorMsg = errorBody['error'] ?? 'خطأ غير معروف';
        final String details = errorBody['details'] ?? 'بدون تفاصيل إضافية';
        throw Exception('$errorMsg | التفاصيل: $details');
      }
    } catch (e) {
      _log("SEND_AI_ADMIN_QUERY_ERROR", e.toString());
      throw Exception(e.toString()); // عرض الخطأ كاملاً في الواجهة
    }
  }

  /// طلب تقييم ذكي لإجابة نصية مقالية من السيرفر
  /// طلب تقييم ذكي لإجابة نصية مقالية من السيرفر
  Future<Map<String, dynamic>> getAiGradingForText({
    required String questionText,
    required String traineeAnswer,
    required int maxPoints,
  }) async {
    try {
      // 1️⃣ حماية استباقية: منع إرسال الطلب إذا كانت إجابة المتدرب فارغة
      if (traineeAnswer.trim().isEmpty) {
        throw Exception(
          "لا يمكن للذكاء الاصطناعي تقييم سؤال لم يكتب المتدرب إجابة عليه!",
        );
      }

      final user = ApiService.currentUser;
      final response = await http.post(
        Uri.parse('$baseUrl/admin/quizzes/ai-grade-text'),
        headers: {'Content-Type': 'application/json'},
        body: json.encode({
          'questionText': questionText,
          'traineeAnswer': traineeAnswer,
          'maxPoints': maxPoints,
          'requester': {
            'uid': user?['uid'] ?? user?['id'] ?? '',
            'role': user?['role'] ?? 'admin',
          },
        }),
      );

      // 2️⃣ معالجة الرد الآمنة
      if (response.statusCode == 200) {
        return json.decode(response.body);
      } else {
        // حماية من تعطل التطبيق إذا أرسل السيرفر صفحة خطأ HTML بدلاً من JSON
        try {
          final errorData = json.decode(response.body);
          throw Exception(
            errorData['error'] ?? 'فشل السيرفر في جلب التقييم الذكي',
          );
        } catch (_) {
          throw Exception(
            'المسار غير موجود في السيرفر! تأكد من إعادة تشغيل (node server.js)',
          );
        }
      }
    } catch (e) {
      // تنظيف رسالة الخطأ لتظهر بشكل أنيق للمدير
      throw Exception(e.toString().replaceAll("Exception: ", ""));
    }
  }

  // تغيير صلاحية رؤية "الاختبارات النظرية"
  Future<void> toggleQuizzesPermission(String uid, bool canView) async {
    final response = await http.post(
      Uri.parse('$baseUrl/users/toggle-quizzes-permission'),
      headers: {"Content-Type": "application/json"},
      body: json.encode({'uid': uid, 'canView': canView}),
    );
    if (response.statusCode != 200) {
      throw Exception('فشل تحديث صلاحية الاختبارات');
    }
  }

  /// 3. تقديم إجابات المتدرب للاختبار وحسابها
  Future<Map<String, dynamic>> submitQuizResults({
    required String quizId,
    required String traineeUid,
    required List<dynamic> answers,
  }) async {
    final response = await http.post(
      Uri.parse('$baseUrl/quizzes/submit'),
      headers: {"Content-Type": "application/json"}, // ضروري جداً
      body: json.encode({
        'quizId': quizId,
        'traineeUid': traineeUid,
        'answers': answers,
      }),
    );

    if (response.statusCode == 200) {
      return json.decode(response.body);
    } else {
      throw Exception('فشل إرسال النتيجة: ${response.body}');
    }
  }

  /// 4. جلب لوحة الصدارة (Leaderboard) لنتائج الاختبارات
  Future<List<dynamic>> fetchQuizLeaderboard() async {
    try {
      final response = await http.get(
        Uri.parse('$baseUrl/quizzes/leaderboard'),
      );

      if (response.statusCode == 200) {
        return json.decode(response.body);
      } else {
        throw Exception('فشل في جلب لوحة الصدارة: ${response.statusCode}');
      }
    } catch (e) {
      _log("FETCH_QUIZ_LEADERBOARD_ERROR", e.toString());
      throw Exception('تعذر الاتصال بالخادم لجلب لوحة الصدارة');
    }
  }

  /// 5. جلب نتائج الاختبارات السابقة لمتدرب معين
  Future<List<dynamic>> fetchTraineeQuizResults(String traineeUid) async {
    try {
      final response = await http.get(
        Uri.parse('$baseUrl/quizzes/results/$traineeUid'),
      );

      if (response.statusCode == 200) {
        return json.decode(response.body);
      } else {
        throw Exception('فشل في جلب نتائج المتدرب: ${response.statusCode}');
      }
    } catch (e) {
      _log("FETCH_TRAINEE_QUIZ_RESULTS_ERROR", e.toString());
      throw Exception('تعذر الاتصال بالخادم لجلب النتائج');
    }
  }

  /// جلب جميع نتائج الاختبارات لكل المتدربين (للمدير)
  Future<List<dynamic>> fetchAllQuizResults() async {
    try {
      final response = await http.get(
        Uri.parse('$baseUrl/admin/quizzes/all-results'),
      );

      if (response.statusCode == 200) {
        return json.decode(response.body);
      } else {
        throw Exception('فشل في جلب النتائج الشاملة: ${response.statusCode}');
      }
    } catch (e) {
      _log("FETCH_ALL_RESULTS_ERROR", e.toString());
      throw Exception('تعذر الاتصال بالخادم لجلب سجل النتائج');
    }
  }

  /// الحصول على إحصائيات السجل
  Future<Map<String, dynamic>> getAiHistoryStats() async {
    try {
      final List<AiQueryHistory> history = await getAiQueryHistory();

      // حساب الإحصائيات
      final Map<String, int> modeCount = {};
      for (var query in history) {
        modeCount[query.mode] = (modeCount[query.mode] ?? 0) + 1;
      }

      return {
        'total': history.length,
        'byMode': modeCount,
        'oldest': history.isEmpty
            ? null
            : history.last.timestamp.toIso8601String(),
        'newest': history.isEmpty
            ? null
            : history.first.timestamp.toIso8601String(),
      };
    } catch (e) {
      _logError("AI_HISTORY_STATS", e.toString());
      return {'total': 0};
    }
  }

  // ===========================================================================
  // 8. Daily Tasks (نظام الواجبات اليومية)
  // ===========================================================================

  Stream<List<dynamic>> streamTasks() =>
      _createSmartStream(fetcher: fetchTasks, cacheKey: 'CACHE_TASKS');

  Future<List<dynamic>> fetchTasks() async {
    try {
      final response = await http.get(Uri.parse('$baseUrl/tasks'));
      if (response.statusCode == 200) {
        return List<dynamic>.from(json.decode(response.body));
      }
      _logError("FETCH_TASKS", "Status: ${response.statusCode}");
      return [];
    } catch (e) {
      _logError("FETCH_TASKS", e.toString());
      return [];
    }
  }

  Future<bool> addTask(Map<String, dynamic> data) async {
    try {
      final requesterUid = currentUser?['uid'] ?? currentUser?['id'];
      final response = await http.post(
        Uri.parse('$baseUrl/tasks'),
        headers: {'Content-Type': 'application/json'},
        body: json.encode({
          ...data,
          'requester': {
            'uid': requesterUid,
            'role': currentUser?['role'] ?? '',
          },
          'createdByName':
              currentUser?['displayName'] ?? currentUser?['email'] ?? '',
        }),
      );
      if (response.statusCode != 200) {
        _logError("ADD_TASK", response.body);
        return false;
      }
      await _invalidateCacheKey('CACHE_TASKS');
      return true;
    } catch (e) {
      _logError("ADD_TASK", e.toString());
      return false;
    }
  }

  Future<bool> updateTask(String id, Map<String, dynamic> data) async {
    try {
      final requesterUid = currentUser?['uid'] ?? currentUser?['id'];
      final response = await http.put(
        Uri.parse('$baseUrl/tasks/$id'),
        headers: {'Content-Type': 'application/json'},
        body: json.encode({
          ...data,
          'requester': {
            'uid': requesterUid,
            'role': currentUser?['role'] ?? '',
          },
        }),
      );
      if (response.statusCode != 200) {
        _logError("UPDATE_TASK", response.body);
        return false;
      }
      await _invalidateCacheKey('CACHE_TASKS');
      return true;
    } catch (e) {
      _logError("UPDATE_TASK", e.toString());
      return false;
    }
  }

  Future<bool> deleteTask(String id) async {
    try {
      final requesterUid = currentUser?['uid'] ?? currentUser?['id'];
      final response = await http.delete(
        Uri.parse('$baseUrl/tasks/$id?requesterUid=$requesterUid'),
      );
      if (response.statusCode != 200) {
        _logError("DELETE_TASK", response.body);
        return false;
      }
      await _invalidateCacheKey('CACHE_TASKS');
      return true;
    } catch (e) {
      _logError("DELETE_TASK", e.toString());
      return false;
    }
  }

  Future<Map<String, dynamic>> fetchTasksOverview() async {
    try {
      final response = await http.get(Uri.parse('$baseUrl/tasks/overview'));
      if (response.statusCode == 200) {
        return Map<String, dynamic>.from(json.decode(response.body));
      }
      _logError("FETCH_TASKS_OVERVIEW", "Status: ${response.statusCode}");
      return {};
    } catch (e) {
      _logError("FETCH_TASKS_OVERVIEW", e.toString());
      return {};
    }
  }

  // واجبات مستخدم معيّن اليوم (السيرفر يُنشئ سجلات التقدم تلقائياً عند الحاجة)
  Stream<List<dynamic>> streamMyTasks(String uid) => _createSmartStream(
    fetcher: () => fetchMyTasks(uid),
    cacheKey: 'CACHE_MY_TASKS_$uid',
    emitEmptyResults: true,
  );

  Future<List<dynamic>> fetchMyTasks(String uid) async {
    try {
      final response = await http.get(
        Uri.parse('$baseUrl/tasks/my-tasks/$uid'),
      );
      if (response.statusCode == 200) {
        return List<dynamic>.from(json.decode(response.body));
      }
      _logError("FETCH_MY_TASKS", "Status: ${response.statusCode}");
      return [];
    } catch (e) {
      _logError("FETCH_MY_TASKS", e.toString());
      return [];
    }
  }

  // كل تقدم المستخدمين لواجب معيّن (لوحة المتابعة عند الأونر/الأدمن)
  Stream<List<dynamic>> streamTaskProgressForTask(String taskId) =>
      _createSmartStream(
        fetcher: () => fetchTaskProgressForTask(taskId),
        cacheKey: 'CACHE_TASK_PROGRESS_$taskId',
        emitEmptyResults: true,
      );

  Future<List<dynamic>> fetchTaskProgressForTask(String taskId) async {
    try {
      final response = await http.get(
        Uri.parse('$baseUrl/tasks/$taskId/progress'),
      );
      if (response.statusCode == 200) {
        return List<dynamic>.from(json.decode(response.body));
      }
      _logError("FETCH_TASK_PROGRESS", "Status: ${response.statusCode}");
      return [];
    } catch (e) {
      _logError("FETCH_TASK_PROGRESS", e.toString());
      return [];
    }
  }

  // تاريخ واجبات مستخدم معيّن (لكل المهام، لتقرير أو ملف شخصي)
  Future<List<dynamic>> fetchUserTaskHistory(String uid) async {
    try {
      final response = await http.get(
        Uri.parse('$baseUrl/task_progress/user/$uid'),
      );
      if (response.statusCode == 200) {
        return List<dynamic>.from(json.decode(response.body));
      }
      _logError("FETCH_USER_TASK_HISTORY", "Status: ${response.statusCode}");
      return [];
    } catch (e) {
      _logError("FETCH_USER_TASK_HISTORY", e.toString());
      return [];
    }
  }

  // السجل الزمني الكامل لتحديثات تقدم معيّن (مع الصور والملاحظات)
  Future<List<dynamic>> fetchTaskProgressUpdates(String progressId) async {
    try {
      final response = await http.get(
        Uri.parse('$baseUrl/task_progress/$progressId/updates'),
      );
      if (response.statusCode == 200) {
        return List<dynamic>.from(json.decode(response.body));
      }
      _logError(
        "FETCH_TASK_PROGRESS_UPDATES",
        "Status: ${response.statusCode}",
      );
      return [];
    } catch (e) {
      _logError("FETCH_TASK_PROGRESS_UPDATES", e.toString());
      return [];
    }
  }

  /// إرسال تحديث تقدم مباشرة (data يجب أن تحتوي 'progressId')
  Future<bool> submitTaskProgressUpdate(Map<String, dynamic> data) async {
    try {
      final progressId = data['progressId'];
      final requesterUid = currentUser?['uid'] ?? currentUser?['id'];
      final response = await http.post(
        Uri.parse('$baseUrl/task_progress/$progressId/update'),
        headers: {'Content-Type': 'application/json'},
        body: json.encode({
          ...data,
          'requester': {'uid': requesterUid},
        }),
      );
      if (response.statusCode != 200) {
        _logError("SUBMIT_TASK_PROGRESS", response.body);
        return false;
      }
      if (requesterUid != null) {
        await _invalidateCacheKey('CACHE_MY_TASKS_$requesterUid');
      }
      return true;
    } catch (e) {
      _logError("SUBMIT_TASK_PROGRESS", e.toString());
      return false;
    }
  }

  /// إرسال تحديث تقدم مع دعم العمل بدون اتصال (يُحفظ محلياً ويُزامن تلقائياً لاحقاً)
  Future<OfflineSubmitStatus> submitTaskProgressUpdateWithOfflineFallback(
    Map<String, dynamic> data,
  ) async {
    final payload = Map<String, dynamic>.from(data);
    payload['clientMutationId'] ??= createClientMutationId(
      'task_progress_update',
    );

    final saved = await submitTaskProgressUpdate(payload);
    if (saved) {
      return OfflineSubmitStatus.synced;
    }

    final connectivity = await testServerConnectivity();
    if (connectivity['success'] == true) {
      return OfflineSubmitStatus.failed;
    }

    await OfflineOutboxService.instance.enqueue(
      type: OfflineMutationType.addTaskProgressUpdate,
      payload: payload,
    );
    return OfflineSubmitStatus.queued;
  }


  // ===========================================================================
  // 13. Daily Schedule
  // ===========================================================================
  Future<List<dynamic>> fetchDailySchedule({String? date, bool forceRefresh = false}) async {
    final user = currentUser;
    final targetDate = date ?? DateTime.now().toIso8601String().split('T')[0];
    return fetchWithCache(
      cacheKey: 'CACHE_SCHEDULE_$targetDate',
      forceRefresh: forceRefresh,
      fetcher: () async {
        final qParams = {
          'date': targetDate, 'role': user?['role'] ?? 'trainee',
          'level': (user?['level'] ?? '1').toString(),
          'affiliation': user?['affiliation'] ?? '',
          'uid': user?['uid'] ?? user?['id'] ?? '',
        };
        final uri = Uri.parse('$baseUrl/daily_schedule').replace(queryParameters: qParams);
        final response = await http.get(uri).timeout(const Duration(seconds: 10));
        if (response.statusCode == 200) return List<dynamic>.from(json.decode(response.body));
        return [];
      },
    );
  }

  Future<bool> addDailyScheduleItem(Map<String, dynamic> data) async {
    try {
      final response = await http.post(
        Uri.parse('$baseUrl/daily_schedule'),
        headers: {'Content-Type': 'application/json'},
        body: json.encode(_withRequester(data)),
      );
      if (response.statusCode == 200) {
        await _invalidateCacheKey('CACHE_SCHEDULE_${data['date']}');
        return true;
      }
      return false;
    } catch (e) { return false; }
  }

  Future<bool> deleteDailyScheduleItem(String id, String date) async {
    try {
      final response = await http.delete(Uri.parse('$baseUrl/daily_schedule/$id'));
      if (response.statusCode == 200) {
        await _invalidateCacheKey('CACHE_SCHEDULE_$date');
        return true;
      }
      return false;
    } catch (e) { return false; }
  }

  Future<bool> updateDailyScheduleItem(String id, Map<String, dynamic> data) async {
    try {
      final response = await http.put(
        Uri.parse('$baseUrl/daily_schedule/$id'),
        headers: {'Content-Type': 'application/json'},
        body: json.encode(_withRequester(data)),
      );
      if (response.statusCode == 200) {
        await _invalidateCacheKey('CACHE_SCHEDULE_${data['date']}');
        return true;
      }
      return false;
    } catch (e) {
      return false;
    }
  }

  // ==========================================
  // دوال الخدمات الميدانية (نظافة + رباط)
  // ==========================================
  Future<List<Map<String, dynamic>>> fetchDutiesSchedule({String? date, String? weekStart}) async {
    try {
      final user = ApiService.currentUser;
      final uri = Uri.parse('$baseUrl/field_services/duties').replace(queryParameters: {
        if (date != null) 'date': date,
        if (weekStart != null) 'weekStart': weekStart,
        'role': (user?['role'] ?? '').toString(),
        'userName': (user?['displayName'] ?? '').toString(),
      });
      final res = await http.get(uri);
      if (res.statusCode == 200) {
        final List<dynamic> decoded = json.decode(res.body);
        return decoded.map((e) => Map<String, dynamic>.from(e as Map)).toList();
      }
      return [];
    } catch (e) {
      return [];
    }
  }

  Future<bool> saveDutyScheduleDay(Map<String, dynamic> data) async {
    try {
      final res = await http.post(
        Uri.parse('$baseUrl/field_services/duties'),
        headers: {'Content-Type': 'application/json'},
        body: json.encode(_withRequester(data)),
      );
      return res.statusCode == 200;
    } catch (e) {
      return false;
    }
  }

  Future<List<Map<String, dynamic>>> fetchGuardsSchedule({String? date}) async {
    try {
      final user = ApiService.currentUser;
      final uri = Uri.parse('$baseUrl/field_services/guards').replace(queryParameters: {
        if (date != null) 'date': date,
        'role': (user?['role'] ?? '').toString(),
        'userName': (user?['displayName'] ?? '').toString(),
      });
      final res = await http.get(uri);
      if (res.statusCode == 200) {
        final List<dynamic> decoded = json.decode(res.body);
        return decoded.map((e) => Map<String, dynamic>.from(e as Map)).toList();
      }
      return [];
    } catch (e) {
      return [];
    }
  }

  Future<bool> saveGuardScheduleDay(Map<String, dynamic> data) async {
    try {
      final res = await http.post(
        Uri.parse('$baseUrl/field_services/guards'),
        headers: {'Content-Type': 'application/json'},
        body: json.encode(_withRequester(data)),
      );
      return res.statusCode == 200;
    } catch (e) {
      return false;
    }
  }
}
