import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';
import 'package:device_info_plus/device_info_plus.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:connectivity_plus/connectivity_plus.dart';

import 'package:drone_academy/services/offline_outbox_service.dart';

// تصدير الأساس والـ Mixins لضمان عمل كافة الشاشات دون كسر
export 'package:drone_academy/services/api/api_client_base.dart';
import 'package:drone_academy/services/api/api_client_base.dart';
import 'package:drone_academy/services/api/terminology_api_mixin.dart';
import 'package:drone_academy/services/api/auth_users_api_mixin.dart';
import 'package:drone_academy/services/api/trainings_api_mixin.dart';
import 'package:drone_academy/services/api/tasks_competitions_api_mixin.dart';
import 'package:drone_academy/services/api/equipment_inventory_api_mixin.dart';
import 'package:drone_academy/services/api/system_schedule_ai_api_mixin.dart';

class CachedData {
  final List<dynamic> data;
  final DateTime expiresAt;
  CachedData(this.data, this.expiresAt);
  bool get isExpired => DateTime.now().isAfter(expiresAt);
}

class ApiService extends ApiClientBase
    with
        TerminologyApiMixin,
        AuthUsersApiMixin,
        TrainingsApiMixin,
        TasksCompetitionsApiMixin,
        EquipmentInventoryApiMixin,
        SystemScheduleAiApiMixin {
  static final ApiService _instance = ApiService._internal();
  factory ApiService() => _instance;
  ApiService._internal();

  @override
  final String baseUrl = 'http://72.60.80.201:3000/api';

  final Duration pollingInterval = const Duration(seconds: 60);
  final Map<String, CachedData> _memoryCache = {};
  final Duration _cacheTTL = const Duration(minutes: 5);

  static Map<String, dynamic>? currentUser;
  static const String _userKey = 'cached_user_data';
  Timer? _statusCheckTimer;

  // ===========================================================================
  // عقود وجسور ApiClientBase
  // ===========================================================================
  @override
  Map<String, dynamic>? get currentSessionUser => currentUser;

  @override
  String createClientMutationId(String prefix) {
    return '${prefix}_${DateTime.now().microsecondsSinceEpoch}';
  }

  @override
  void logApiError(String tag, dynamic error) => _logError(tag, error);

  @override
  Future<void> invalidateCacheKey(String key) async {
    _memoryCache.remove(key);
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(key);
  }

  @override
  Future<void> invalidateCompetitionEntriesCache({
    String? competitionId,
    String? traineeUid,
  }) async {
    if (competitionId != null && competitionId.isNotEmpty) {
      await invalidateCacheKey('CACHE_COMP_ENTRIES_$competitionId');
    }
    if (traineeUid != null && traineeUid.isNotEmpty) {
      await invalidateCacheKey('CACHE_COMP_ENTRIES_TRAINEE_$traineeUid');
    }
  }

  @override
  Map<String, dynamic> buildRequesterPayload() {
    final requester = Map<String, dynamic>.from(currentUser ?? {});
    requester['uid'] = requester['uid'] ?? requester['id'];
    return requester;
  }

  @override
  Map<String, dynamic> withRequester(Map<String, dynamic> data) {
    final payload = Map<String, dynamic>.from(data);
    payload['requester'] = buildRequesterPayload();
    return payload;
  }

  @override
  String? normalizeDateValue(dynamic value) {
    if (value == null) return null;
    if (value is DateTime) return value.toIso8601String();
    if (value is String) return value;
    return value.toString();
  }

  // ===========================================================================
  // محرك الكاش والبث الذكي
  // ===========================================================================
  @override
  Future<List<dynamic>> fetchWithCache({
    required String cacheKey,
    required Future<List<dynamic>> Function() fetcher,
    bool forceRefresh = false,
  }) async {
    if (!forceRefresh) {
      final cachedInMemory = _memoryCache[cacheKey];
      if (cachedInMemory != null && !cachedInMemory.isExpired) {
        return cachedInMemory.data;
      }
      final cachedDisk = await _loadFromDisk(cacheKey);
      if (cachedDisk.isNotEmpty) {
        _memoryCache[cacheKey] = CachedData(
          cachedDisk,
          DateTime.now().add(_cacheTTL),
        );
        return cachedDisk;
      }
    }

    try {
      final data = await fetcher();
      if (data.isNotEmpty) {
        _saveToDisk(cacheKey, data);
        _memoryCache[cacheKey] = CachedData(
          data,
          DateTime.now().add(_cacheTTL),
        );
      }
      return data;
    } catch (_) {
      return await _loadFromDisk(cacheKey);
    }
  }

  @override
  Stream<List<dynamic>> createSmartStream({
    required Future<List<dynamic>> Function() fetcher,
    required String cacheKey,
    bool emitEmptyResults = false,
  }) {
    late StreamController<List<dynamic>> controller;
    Timer? timer;

    void tick() async {
      if (controller.isClosed) return;
      final cached = _memoryCache[cacheKey];
      if (cached != null && !cached.isExpired) {
        if (!controller.isClosed) controller.add(cached.data);
        return;
      }

      try {
        final data = await fetcher();
        if (!controller.isClosed && (emitEmptyResults || data.isNotEmpty)) {
          controller.add(data);
          _saveToDisk(cacheKey, data);
          _memoryCache[cacheKey] = CachedData(
            data,
            DateTime.now().add(_cacheTTL),
          );
        }
      } catch (_) {}
    }

    void start() async {
      final cached = _memoryCache[cacheKey];
      if (cached != null && !cached.isExpired) {
        if (!controller.isClosed) controller.add(cached.data);
      } else {
        final diskData = await _loadFromDisk(cacheKey);
        if (diskData.isNotEmpty && !controller.isClosed) {
          controller.add(diskData);
          _memoryCache[cacheKey] = CachedData(
            diskData,
            DateTime.now().add(_cacheTTL),
          );
        }
      }
      tick();
      timer = Timer.periodic(pollingInterval, (_) => tick());
    }

    controller = StreamController<List<dynamic>>(
      onListen: start,
      onCancel: () => timer?.cancel(),
    );

    return controller.stream.asBroadcastStream();
  }

  Future<void> _saveToDisk(String key, List<dynamic> data) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(key, json.encode(data));
    } catch (_) {}
  }

  Future<List<dynamic>> _loadFromDisk(String key) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final str = prefs.getString(key);
      if (str != null) return List<dynamic>.from(json.decode(str));
    } catch (_) {}
    return [];
  }

  void cleanExpiredCache() {
    _memoryCache.removeWhere((key, value) => value.isExpired);
  }

  Future<void> clearAllCache() async {
    _memoryCache.clear();
    final prefs = await SharedPreferences.getInstance();
    final keys = prefs.getKeys().where((k) => k.startsWith('CACHE_')).toList();
    for (final key in keys) {
      await prefs.remove(key);
    }
  }

  // ===========================================================================
  // فحص الاتصال والتسجيل وحالة الأجهزة
  // ===========================================================================
  @override
  Future<Map<String, dynamic>> testServerConnectivity() async {
    try {
      final response = await http
          .get(Uri.parse('$baseUrl/ping'))
          .timeout(const Duration(seconds: 10));
      return {
        'success': response.statusCode == 200,
        'statusCode': response.statusCode,
      };
    } catch (e) {
      return {'success': false, 'error': e.toString()};
    }
  }

  void _logError(String tag, dynamic error, {String? tempUserName}) {
    final errStr = error.toString();
    final isNet =
        errStr.contains('SocketException') ||
        errStr.contains('TimeoutException') ||
        errStr.contains('ClientException');
    if (isNet) {
      debugPrint("⚠️ [NETWORK][$tag] $errStr");
      return;
    }
    debugPrint("🔴 [ERROR][$tag] $errStr");
    logAppError(
      error: "API Error [$tag]: $errStr",
      stackTrace: StackTrace.current.toString(),
      customUserName: tempUserName,
    );
  }

  Future<void> logAppError({
    required String error,
    required String stackTrace,
    String? customUserName,
  }) async {
    try {
      final user = currentUser;
      final name =
          customUserName ?? user?['displayName'] ?? user?['email'] ?? 'Unknown';
      await http.post(
        Uri.parse('$baseUrl/system_errors'),
        headers: {'Content-Type': 'application/json'},
        body: json.encode({
          'error': error,
          'stackTrace': stackTrace,
          'userId': user?['uid'] ?? user?['id'] ?? 'Anonymous',
          'userName': name,
          'deviceInfo': Platform.isAndroid ? 'Android' : 'iOS',
          'timestamp': DateTime.now().toIso8601String(),
        }),
      );
    } catch (_) {}
  }

  Future<String?> _getDeviceId() async {
    final deviceInfo = DeviceInfoPlugin();
    try {
      if (Platform.isAndroid) return (await deviceInfo.androidInfo).id;
      if (Platform.isIOS) return (await deviceInfo.iosInfo).identifierForVendor;
    } catch (_) {}
    return null;
  }

  void startUserStatusMonitoring(BuildContext context) {
    _statusCheckTimer?.cancel();
    _statusCheckTimer = Timer.periodic(const Duration(seconds: 60), (
      timer,
    ) async {
      final user = currentUser;
      final uid = user?['uid'] ?? user?['id'];
      if (uid == null) return;
      try {
        final freshData = await fetchUser(uid);
        if (freshData != null) {
          if (freshData['isBlocked'] == true) {
            timer.cancel();
            await logout();
            if (context.mounted) {
              Navigator.of(context).pushNamedAndRemoveUntil('/', (r) => false);
              ScaffoldMessenger.of(context).showSnackBar(
                const SnackBar(
                  content: Text(
                    "⛔ تم حظر حسابك من قبل الإدارة. تم تسجيل الخروج.",
                  ),
                  backgroundColor: Colors.red,
                ),
              );
            }
          } else {
            currentUser = freshData;
            final prefs = await SharedPreferences.getInstance();
            await prefs.setString(_userKey, json.encode(freshData));
          }
        }
      } catch (_) {}
    });
  }

  void stopMonitoring() {
    _statusCheckTimer?.cancel();
  }

  // ===========================================================================
  // مصادقة المستخدمين وحظر الأجهزة
  // ===========================================================================
  @override
  Future<Map<String, dynamic>> login(String email, String password) async {
    final deviceId = await _getDeviceId();
    String? fcmToken;
    try {
      fcmToken = await FirebaseMessaging.instance.getToken();
    } catch (_) {}

    try {
      final response = await http
          .post(
            Uri.parse('$baseUrl/login'),
            headers: {'Content-Type': 'application/json'},
            body: json.encode({
              'email': email.trim(),
              'password': password,
              'deviceId': deviceId,
              'fcmToken': fcmToken,
            }),
          )
          .timeout(const Duration(seconds: 15));

      final data = json.decode(response.body);
      if (response.statusCode == 200) {
        final uid = data['uid'] ?? data['id'] ?? '';
        data['uid'] = uid;
        data['id'] = uid;
        currentUser = data;
        final prefs = await SharedPreferences.getInstance();
        await prefs.setString(_userKey, json.encode(data));
        return {'success': true};
      }
      return {
        'success': false,
        'error': data['error'] ?? 'Login failed',
        'reason': data['reason'],
      };
    } catch (e) {
      _logError("LOGIN_EX", e.toString(), tempUserName: email);
      return {'success': false, 'error': 'Connection error'};
    }
  }

  @override
  Future<Map<String, dynamic>> signup({
    required String email,
    required String password,
    required String displayName,
    required String role,
    required String affiliation,
  }) async {
    final deviceId = await _getDeviceId();
    String? fcmToken;
    try {
      fcmToken = await FirebaseMessaging.instance.getToken();
    } catch (_) {}

    try {
      final response = await http.post(
        Uri.parse('$baseUrl/signup'),
        headers: {'Content-Type': 'application/json'},
        body: json.encode({
          'email': email.trim(),
          'password': password,
          'displayName': displayName.trim(),
          'role': role,
          'affiliation': affiliation,
          'deviceId': deviceId,
          'fcmToken': fcmToken,
        }),
      );
      final data = json.decode(response.body);
      if (response.statusCode == 200 && data['success'] == true) {
        return await login(email, password);
      }
      return {
        'success': false,
        'error': data['error'] ?? 'Signup failed',
        'reason': data['reason'],
      };
    } catch (e) {
      _logError("SIGNUP_EX", e.toString());
      return {'success': false, 'error': 'Connection error'};
    }
  }

  @override
  Future<bool> tryAutoLogin() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      if (!prefs.containsKey(_userKey)) return false;
      final str = prefs.getString(_userKey);
      if (str != null) {
        currentUser = json.decode(str);
        return true;
      }
    } catch (_) {}
    return false;
  }

  @override
  @override
  Future<void> logout() async {
    stopMonitoring();
    currentUser = null;
    _memoryCache.clear();

    try {
      final prefs = await SharedPreferences.getInstance();

      // مسح بيانات جلسة المستخدم فقط
      await prefs.remove(_userKey);
      await prefs.remove('cached_user_data');
      await prefs.remove('CACHED_CURRENT_USER');

      // مسح كاش البيانات والمؤقتات الميدانية
      final cacheKeys = prefs
          .getKeys()
          .where((k) => k.startsWith('CACHE_'))
          .toList();
      for (final key in cacheKeys) {
        await prefs.remove(key);
      }

      // ملاحظة: تم الإبقاء عمداً على 'app_language' وتفضيلات الجهاز
    } catch (e) {
      debugPrint("Error during selective logout cleanup: $e");
    }
  }

  Future<Map<String, dynamic>> checkDeviceBan() async {
    try {
      final deviceId = await _getDeviceId();
      if (deviceId == null) return {'isBanned': false};
      final res = await http.post(
        Uri.parse('$baseUrl/check_device_ban'),
        headers: {'Content-Type': 'application/json'},
        body: json.encode({'deviceId': deviceId}),
      );
      if (res.statusCode == 200) return json.decode(res.body);
    } catch (_) {}
    return {'isBanned': false};
  }

  Future<bool> banDevice(String deviceId, String reason) async {
    try {
      final res = await http.post(
        Uri.parse('$baseUrl/ban_device'),
        headers: {'Content-Type': 'application/json'},
        body: json.encode({
          'deviceId': deviceId,
          'reason': reason,
          'bannedBy': currentUser?['uid'],
        }),
      );
      return res.statusCode == 200;
    } catch (_) {
      return false;
    }
  }

  Future<bool> unbanDevice(String deviceId) async {
    try {
      final res = await http.post(
        Uri.parse('$baseUrl/unban_device'),
        headers: {'Content-Type': 'application/json'},
        body: json.encode({'deviceId': deviceId}),
      );
      return res.statusCode == 200;
    } catch (_) {
      return false;
    }
  }

  // ===========================================================================
  // الإشعارات والصلاحيات والاختبارات
  // ===========================================================================
  Future<bool> sendBroadcastNotification(String title, String body) async {
    try {
      final res = await http.post(
        Uri.parse('$baseUrl/notifications/broadcast'),
        headers: {"Content-Type": "application/json"},
        body: jsonEncode({'title': title, 'body': body}),
      );
      return res.statusCode == 200;
    } catch (_) {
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
      if (res.statusCode == 200) return json.decode(res.body);
    } catch (_) {}
    return {'success': false};
  }

  Future<Map<String, dynamic>> updateBulkPermissions({
    required String targetType,
    String? targetValue,
    required bool includeAdmins,
    required Map<String, bool> permissions,
  }) async {
    final response = await http.put(
      Uri.parse('$baseUrl/admin/permissions/bulk'),
      headers: {"Content-Type": "application/json"},
      body: jsonEncode({
        "targetType": targetType,
        "targetValue": targetValue,
        "includeAdmins": includeAdmins,
        "permissions": permissions,
      }),
    );
    if (response.statusCode == 200) return jsonDecode(response.body);
    throw Exception('فشل تحديث الصلاحيات');
  }

  Future<void> submitEvaluation(Map<String, dynamic> evaluationData) async {
    final payload = Map<String, dynamic>.from(evaluationData);
    payload['clientMutationId'] ??= createClientMutationId('evaluation');
    final connectivityResult = await Connectivity().checkConnectivity();
    final bool hasInternet =
        !connectivityResult.contains(ConnectivityResult.none) &&
        connectivityResult.isNotEmpty;

    if (hasInternet) {
      try {
        final res = await http
            .post(
              Uri.parse('$baseUrl/results'),
              body: jsonEncode(payload),
              headers: {"Content-Type": "application/json"},
            )
            .timeout(const Duration(seconds: 10));
        if (res.statusCode == 200) return;
      } catch (_) {}
    }

    await OfflineOutboxService.instance.enqueue(
      type: OfflineMutationType.addResult,
      payload: payload,
    );
  }

  Future<List<dynamic>> fetchQuizzes({int? level}) async {
    final url = level != null
        ? '$baseUrl/quizzes?level=$level'
        : '$baseUrl/quizzes';
    final res = await http.get(Uri.parse(url));
    if (res.statusCode == 200) return json.decode(res.body);
    throw Exception('فشل جلب الاختبارات');
  }

  Future<Map<String, dynamic>> addQuiz({
    required String title,
    required String description,
    required int level,
    required String type,
    required List<Map<String, dynamic>> questions,
  }) async {
    final res = await http.post(
      Uri.parse('$baseUrl/quizzes'),
      headers: {'Content-Type': 'application/json'},
      body: json.encode({
        'title': title,
        'description': description,
        'level': level,
        'type': type,
        'questions': questions,
        'requester': currentUser,
      }),
    );
    if (res.statusCode == 200) return json.decode(res.body);
    throw Exception('فشل إضافة الاختبار');
  }

  Future<void> deleteQuiz(String quizId) async {
    final res = await http.delete(Uri.parse('$baseUrl/quizzes/$quizId'));
    if (res.statusCode != 200) throw Exception('فشل حذف الاختبار');
  }

  Future<void> updateQuiz(String quizId, Map<String, dynamic> data) async {
    final res = await http.put(
      Uri.parse('$baseUrl/quizzes/$quizId'),
      headers: {"Content-Type": "application/json"},
      body: json.encode(data),
    );
    if (res.statusCode != 200) throw Exception('فشل تحديث الاختبار');
  }

  Future<void> toggleProgressAccess(String uid, bool canView) async {
    await http.post(
      Uri.parse('$baseUrl/users/toggle-progress-access'),
      headers: {"Content-Type": "application/json"},
      body: json.encode({'uid': uid, 'canView': canView}),
    );
  }

  Future<void> toggleCompetitionsAccess(String uid, bool canView) async {
    await http.post(
      Uri.parse('$baseUrl/users/toggle-competitions-access'),
      headers: {"Content-Type": "application/json"},
      body: json.encode({'uid': uid, 'canView': canView}),
    );
  }

  Future<List<dynamic>> fetchAllTrainees() async {
    final res = await http.get(buildUri('/users', {'role': 'trainee'}));
    if (res.statusCode == 200) return json.decode(res.body);
    throw Exception('فشل جلب قائمة المتدربين');
  }

  Future<bool> resetLeaderboard() async {
    final res = await http.post(
      Uri.parse('$baseUrl/admin/leaderboard/reset'),
      headers: {"Content-Type": "application/json"},
    );
    return res.statusCode == 200;
  }

  Future<void> toggleAdvancedAccess(String uid, bool hasAccess) async {
    await http.post(
      Uri.parse('$baseUrl/users/toggle-advanced-access'),
      headers: {"Content-Type": "application/json"},
      body: json.encode({'uid': uid, 'hasAccess': hasAccess}),
    );
  }

  Future<void> toggleQuizzesPermission(String uid, bool canView) async {
    await http.post(
      Uri.parse('$baseUrl/users/toggle-quizzes-permission'),
      headers: {"Content-Type": "application/json"},
      body: json.encode({'uid': uid, 'canView': canView}),
    );
  }

  Future<Map<String, dynamic>> submitQuizResults({
    required String quizId,
    required String traineeUid,
    required List<dynamic> answers,
  }) async {
    final res = await http.post(
      Uri.parse('$baseUrl/quizzes/submit'),
      headers: {"Content-Type": "application/json"},
      body: json.encode({
        'quizId': quizId,
        'traineeUid': traineeUid,
        'answers': answers,
      }),
    );
    if (res.statusCode == 200) return json.decode(res.body);
    throw Exception('فشل إرسال النتيجة');
  }

  Future<List<dynamic>> fetchQuizLeaderboard() async {
    final res = await http.get(Uri.parse('$baseUrl/quizzes/leaderboard'));
    if (res.statusCode == 200) return json.decode(res.body);
    throw Exception('فشل جلب لوحة الصدارة');
  }

  Future<List<dynamic>> fetchTraineeQuizResults(String traineeUid) async {
    final res = await http.get(
      Uri.parse('$baseUrl/quizzes/results/$traineeUid'),
    );
    if (res.statusCode == 200) return json.decode(res.body);
    throw Exception('فشل جلب نتائج المتدرب');
  }

  Future<List<dynamic>> fetchAllQuizResults() async {
    final res = await http.get(Uri.parse('$baseUrl/admin/quizzes/all-results'));
    if (res.statusCode == 200) return json.decode(res.body);
    throw Exception('فشل جلب النتائج الشاملة');
  }

  Future<bool> updateQuizResult(
    String resultId,
    int newScore,
    String feedback, {
    Map<String, dynamic>? manualScores,
  }) async {
    final res = await http.put(
      Uri.parse('$baseUrl/admin/quizzes/update-result/$resultId'),
      headers: {"Content-Type": "application/json"},
      body: jsonEncode({
        "earnedScore": newScore,
        "feedback": feedback,
        "manualScores": manualScores ?? {},
      }),
    );
    return res.statusCode == 200;
  }

  Future<bool> deleteQuizResult(String resultId) async {
    final res = await http.delete(
      Uri.parse('$baseUrl/admin/quizzes/result/$resultId'),
    );
    return res.statusCode == 200;
  }

  Future<bool> deleteAllQuizResults() async {
    final res = await http.delete(
      Uri.parse('$baseUrl/admin/quizzes/all-results'),
    );
    return res.statusCode == 200;
  }
}
