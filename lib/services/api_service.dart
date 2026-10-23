import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:device_info_plus/device_info_plus.dart';
import 'package:firebase_messaging/firebase_messaging.dart';

// تصدير الأساس والـ Mixins لضمان عمل كافة الشاشات دون كسر
export 'package:drone_academy/services/api/api_client_base.dart';
import 'package:drone_academy/services/api/api_client_base.dart';
import 'package:drone_academy/services/api/terminology_api_mixin.dart';
import 'package:drone_academy/services/api/auth_users_api_mixin.dart';
import 'package:drone_academy/services/api/trainings_api_mixin.dart';
import 'package:drone_academy/services/api/tasks_competitions_api_mixin.dart';
import 'package:drone_academy/services/api/equipment_inventory_api_mixin.dart';
import 'package:drone_academy/services/api/system_schedule_ai_api_mixin.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:cloud_firestore/cloud_firestore.dart';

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
  final String baseUrl = '';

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
      await _firestore.collection('users').limit(1).get();
      return {
        'success': true,
        'statusCode': 200,
        'mode': 'firestore',
      };
    } catch (e) {
      return {'success': false, 'error': e.toString(), 'mode': 'firestore'};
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

      await FirebaseFirestore.instance.collection('system_errors').add({
        'error': error,
        'stackTrace': stackTrace,
        'userId': user?['uid'] ?? user?['id'] ?? 'Anonymous',
        'userName': name,
        'deviceInfo': Platform.isAndroid ? 'Android' : 'iOS',
        'timestamp': FieldValue.serverTimestamp(),
        'createdAt': DateTime.now().toIso8601String(),
      });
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
  @override
  Future<Map<String, dynamic>> login(String email, String password) async {
    final deviceId = await _getDeviceId();
    String? fcmToken;
    try {
      fcmToken = await FirebaseMessaging.instance.getToken();
    } catch (_) {}

    try {
      // 1. تسجيل الدخول عبر Firebase Auth
      final credential = await FirebaseAuth.instance.signInWithEmailAndPassword(
        email: email.trim(),
        password: password,
      );

      final uid = credential.user?.uid;
      if (uid == null) {
        return {'success': false, 'error': 'تعذر العثور على معرّف الحساب'};
      }

      // 2. جلب الملف التعريفي للمستخدم من مجموعة users في Firestore
      final userDoc = await FirebaseFirestore.instance
          .collection('users')
          .doc(uid)
          .get();

      if (!userDoc.exists) {
        return {
          'success': false,
          'error': 'بيانات المستخدم غير موجودة في قاعدة البيانات',
        };
      }

      final data = Map<String, dynamic>.from(userDoc.data()!);
      data['uid'] = uid;
      data['id'] = uid;

      // 3. التحقق من حالة الحظر
      if (data['isBlocked'] == true) {
        await FirebaseAuth.instance.signOut();
        return {
          'success': false,
          'error': 'تم حظر حسابك من قبل الإدارة',
          'reason': 'blocked',
        };
      }

      // 4. تحديث معرّف الجهاز وتوكن الإشعارات ووقت آخر دخول في Firestore
      final updates = <String, dynamic>{
        if (deviceId != null) 'lastDeviceId': deviceId,
        if (fcmToken != null) 'fcmToken': fcmToken,
        'lastLoginAt': DateTime.now().toIso8601String(),
      };
      await FirebaseFirestore.instance
          .collection('users')
          .doc(uid)
          .update(updates);
      data.addAll(updates);

      // 5. حفظ بيانات الجلسة الحالية محلياً
      currentUser = data;
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(_userKey, json.encode(data));

      return {'success': true};
    } on FirebaseAuthException catch (e) {
      String message = 'فشل تسجيل الدخول';
      if (e.code == 'user-not-found') {
        message = 'الحساب غير مسجل في النظام';
      } else if (e.code == 'wrong-password' || e.code == 'invalid-credential') {
        message = 'كلمة المرور غير صحيحة';
      } else if (e.code == 'invalid-email') {
        message = 'البريد الإلكتروني غير صالح';
      } else if (e.code == 'user-disabled') {
        message = 'تم تعطيل هذا الحساب';
      }
      return {'success': false, 'error': message};
    } catch (e) {
      _logError("FIREBASE_LOGIN_EX", e.toString(), tempUserName: email);
      return {'success': false, 'error': 'حدث خطأ أثناء الاتصال: $e'};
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
      final userCredential = await FirebaseAuth.instance.createUserWithEmailAndPassword(
        email: email.trim(),
        password: password,
      );

      final uid = userCredential.user?.uid;
      if (uid == null) {
        return {'success': false, 'error': 'فشل إنشاء الحساب'};
      }

      final createdUserData = {
        'uid': uid,
        'email': email.trim(),
        'displayName': displayName.trim(),
        'role': role,
        'affiliation': affiliation,
        'photoUrl': '',
        'fcmToken': fcmToken ?? '',
        'deviceId': deviceId,
        'createdAt': FieldValue.serverTimestamp(),
        'permissions': {
          'canViewProgress': true,
          'canViewCompetitions': true,
          'canViewQuizzes': false,
        },
      };

      await _firestore.collection('users').doc(uid).set(createdUserData, SetOptions(merge: true));
      return await login(email, password);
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

      final doc = await _firestore.collection('blocked_devices').doc(deviceId).get();
      if (!doc.exists) return {'isBanned': false};

      final data = doc.data() ?? {};
      return {
        'isBanned': true,
        'reason': data['reason'] ?? 'Violating rules',
      };
    } catch (_) {
      return {'isBanned': false};
    }
  }

  Future<bool> banDevice(String deviceId, String reason) async {
    try {
      await _firestore.collection('blocked_devices').doc(deviceId).set({
        'deviceId': deviceId,
        'reason': reason,
        'bannedAt': FieldValue.serverTimestamp(),
        'bannedBy': currentUser?['uid'] ?? 'system',
      }, SetOptions(merge: true));
      return true;
    } catch (_) {
      return false;
    }
  }

  Future<bool> unbanDevice(String deviceId) async {
    try {
      await _firestore.collection('blocked_devices').doc(deviceId).delete();
      return true;
    } catch (_) {
      return false;
    }
  }

  // ===========================================================================
  // الإشعارات والصلاحيات والاختبارات
  // ===========================================================================
  // ===========================================================================
  // الإشعارات والصلاحيات والاختبارات المباشرة عبر Firestore
  // ===========================================================================
  final FirebaseFirestore _firestore = FirebaseFirestore.instance;

  Future<bool> sendBroadcastNotification(String title, String body) async {
    try {
      await _firestore.collection('notifications').add({
        'title': title,
        'body': body,
        'targetType': 'all',
        'createdAt': FieldValue.serverTimestamp(),
      });
      return true;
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
      await _firestore.collection('notifications').add({
        'title': title,
        'body': body,
        'targetType': targetType,
        'targetValue': targetValue,
        'priority': priority,
        'categoryType': categoryType,
        'actionRoute': actionRoute,
        'createdAt': FieldValue.serverTimestamp(),
      });
      return {'success': true};
    } catch (_) {
      return {'success': false};
    }
  }

  Future<Map<String, dynamic>> updateBulkPermissions({
    required String targetType,
    String? targetValue,
    required bool includeAdmins,
    required Map<String, bool> permissions,
  }) async {
    try {
      Query query = _firestore.collection('users');
      if (targetType == 'role' && targetValue != null) {
        query = query.where('role', isEqualTo: targetValue);
      } else if (targetType == 'affiliation' && targetValue != null) {
        query = query.where('affiliation', isEqualTo: targetValue);
      }

      final snapshot = await query.get();
      final batch = _firestore.batch();

      for (var doc in snapshot.docs) {
        final data = doc.data() as Map<String, dynamic>;
        if (!includeAdmins &&
            (data['role'] == 'admin' || data['role'] == 'owner')) {
          continue;
        }
        batch.update(doc.reference, {'permissions': permissions});
      }

      await batch.commit();
      await invalidateCacheKey('CACHE_USERS');
      return {'success': true, 'updatedCount': snapshot.docs.length};
    } catch (e) {
      throw Exception('فشل تحديث الصلاحيات: $e');
    }
  }

  Future<void> submitEvaluation(Map<String, dynamic> evaluationData) async {
    final payload = Map<String, dynamic>.from(evaluationData);
    payload['clientMutationId'] ??= createClientMutationId('evaluation');
    await addResult(payload);
  }

  Future<List<dynamic>> fetchQuizzes({int? level}) async {
    try {
      Query query = _firestore.collection('quizzes');
      if (level != null) {
        query = query.where('level', isEqualTo: level);
      }
      final snapshot = await query.get();
      return snapshot.docs.map((doc) {
        final data = Map<String, dynamic>.from(doc.data() as Map);
        data['id'] = doc.id;
        return data;
      }).toList();
    } catch (e) {
      throw Exception('فشل جلب الاختبارات: $e');
    }
  }

  Future<Map<String, dynamic>> addQuiz({
    required String title,
    required String description,
    required int level,
    required String type,
    required List<Map<String, dynamic>> questions,
  }) async {
    try {
      final docRef = await _firestore.collection('quizzes').add({
        'title': title,
        'description': description,
        'level': level,
        'type': type,
        'questions': questions,
        'createdAt': FieldValue.serverTimestamp(),
      });
      return {'success': true, 'id': docRef.id};
    } catch (e) {
      throw Exception('فشل إضافة الاختبار: $e');
    }
  }

  Future<void> deleteQuiz(String quizId) async {
    try {
      await _firestore.collection('quizzes').doc(quizId).delete();
    } catch (e) {
      throw Exception('فشل حذف الاختبار: $e');
    }
  }

  Future<void> updateQuiz(String quizId, Map<String, dynamic> data) async {
    try {
      await _firestore
          .collection('quizzes')
          .doc(quizId)
          .set(data, SetOptions(merge: true));
    } catch (e) {
      throw Exception('فشل تحديث الاختبار: $e');
    }
  }

  Future<void> _setPermissionFlag(
    String uid,
    String permissionKey,
    bool value,
  ) async {
    final ref = _firestore.collection('users').doc(uid);
    final doc = await ref.get();
    final Map<String, dynamic> userData = {
      if (doc.data() != null) ...doc.data()!,
    };
    final Map<String, dynamic> permissions = userData['permissions'] is Map
        ? Map<String, dynamic>.from(userData['permissions'] as Map)
        : <String, dynamic>{};

    permissions[permissionKey] = value;
    userData['permissions'] = permissions;
    userData[permissionKey] = value;

    await ref.set(userData, SetOptions(merge: true));
    await invalidateCacheKey('CACHE_USERS');
  }

  Future<void> toggleProgressAccess(String uid, bool canView) async {
    await _setPermissionFlag(uid, 'canViewProgress', canView);
  }

  Future<void> toggleCompetitionsAccess(String uid, bool canView) async {
    await _setPermissionFlag(uid, 'canViewCompetitions', canView);
  }

  Future<List<dynamic>> fetchAllTrainees() async {
    try {
      final snapshot = await _firestore
          .collection('users')
          .where('role', isEqualTo: 'trainee')
          .get();
      return snapshot.docs.map((doc) {
        final data = Map<String, dynamic>.from(doc.data());
        data['id'] = doc.id;
        data['uid'] = doc.id;
        return data;
      }).toList();
    } catch (e) {
      throw Exception('فشل جلب قائمة المتدربين: $e');
    }
  }

  Future<bool> resetLeaderboard() async {
    try {
      final snapshot = await _firestore.collection('quiz_results').get();
      final batch = _firestore.batch();
      for (var doc in snapshot.docs) {
        batch.delete(doc.reference);
      }
      await batch.commit();
      return true;
    } catch (_) {
      return false;
    }
  }

  Future<void> toggleAdvancedAccess(String uid, bool hasAccess) async {
    await _firestore.collection('users').doc(uid).update({
      'hasAdvancedAccess': hasAccess,
    });
    await invalidateCacheKey('CACHE_USERS');
  }

  Future<void> toggleQuizzesPermission(String uid, bool canView) async {
    await _setPermissionFlag(uid, 'canViewQuizzes', canView);
  }

  Future<Map<String, dynamic>> submitQuizResults({
    required String quizId,
    required String traineeUid,
    required List<dynamic> answers,
  }) async {
    try {
      final docRef = await _firestore.collection('quiz_results').add({
        'quizId': quizId,
        'traineeUid': traineeUid,
        'answers': answers,
        'createdAt': FieldValue.serverTimestamp(),
      });
      return {'success': true, 'id': docRef.id};
    } catch (e) {
      throw Exception('فشل إرسال النتيجة: $e');
    }
  }

  Future<List<dynamic>> fetchQuizLeaderboard() async {
    try {
      final snapshot = await _firestore
          .collection('quiz_results')
          .orderBy('earnedScore', descending: true)
          .limit(50)
          .get();
      return snapshot.docs.map((doc) {
        final data = Map<String, dynamic>.from(doc.data());
        data['id'] = doc.id;
        return data;
      }).toList();
    } catch (e) {
      throw Exception('فشل جلب لوحة الصدارة: $e');
    }
  }

  Future<List<dynamic>> fetchTraineeQuizResults(String traineeUid) async {
    try {
      final snapshot = await _firestore
          .collection('quiz_results')
          .where('traineeUid', isEqualTo: traineeUid)
          .get();
      return snapshot.docs.map((doc) {
        final data = Map<String, dynamic>.from(doc.data());
        data['id'] = doc.id;
        return data;
      }).toList();
    } catch (e) {
      throw Exception('فشل جلب نتائج المتدرب: $e');
    }
  }

  Future<List<dynamic>> fetchAllQuizResults() async {
    try {
      final snapshot = await _firestore.collection('quiz_results').get();
      return snapshot.docs.map((doc) {
        final data = Map<String, dynamic>.from(doc.data());
        data['id'] = doc.id;
        return data;
      }).toList();
    } catch (e) {
      throw Exception('فشل جلب النتائج الشاملة: $e');
    }
  }

  Future<bool> updateQuizResult(
    String resultId,
    int newScore,
    String feedback, {
    Map<String, dynamic>? manualScores,
  }) async {
    try {
      await _firestore.collection('quiz_results').doc(resultId).update({
        "earnedScore": newScore,
        "feedback": feedback,
        if (manualScores != null) "manualScores": manualScores,
      });
      return true;
    } catch (_) {
      return false;
    }
  }

  Future<bool> deleteQuizResult(String resultId) async {
    try {
      await _firestore.collection('quiz_results').doc(resultId).delete();
      return true;
    } catch (_) {
      return false;
    }
  }

  Future<bool> deleteAllQuizResults() async {
    try {
      final snapshot = await _firestore.collection('quiz_results').get();
      final batch = _firestore.batch();
      for (var doc in snapshot.docs) {
        batch.delete(doc.reference);
      }
      await batch.commit();
      return true;
    } catch (_) {
      return false;
    }
  }
}
