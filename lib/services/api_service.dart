import '../models/permission_audience.dart';
import '../utils/app_permissions.dart';
import 'package:flutter/foundation.dart';
import 'offline_evaluation_sync_service.dart';
import 'notification_service.dart';
import 'device_identity.dart';
import 'dart:async';
import 'dart:convert';
import 'firebase_json.dart';
import 'package:cloud_functions/cloud_functions.dart';
import '../utils/admin_access.dart';
import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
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

class SessionRestoreUnavailable implements Exception {
  const SessionRestoreUnavailable();
  @override
  String toString() =>
      'تعذّر التحقق من جلسة الدخول مؤقتًا (SessionRestoreUnavailable).';
}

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

  @visibleForTesting
  ApiService.forTesting({
    required FirebaseAuth auth,
    required FirebaseFirestore firestore,
    DateTime Function()? now,
    Future<Map<String, dynamic>> Function(Map<String, dynamic>)? aiInvoker,
    Future<String?> Function()? deviceIdProvider,
  }) : _authOverride = auth,
       _firestoreOverride = firestore,
       _nowOverride = now,
       _aiInvokerOverride = aiInvoker,
       _deviceIdOverride =
           deviceIdProvider ??
           (() async => 'academy_android_${List.filled(64, 'a').join()}');

  Future<Map<String, dynamic>> Function(Map<String, dynamic>)?
  _aiInvokerOverride;
  @override
  Future<Map<String, dynamic>> invokeAcademyAi(
    Map<String, dynamic> payload,
  ) async {
    final Map<String, dynamic> actor;
    try {
      actor = await AdminAccess.verify(
        ownerOnly: true,
        auth: _auth,
        firestore: firestore,
      ).timeout(const Duration(seconds: 12));
    } on FirebaseException {
      throw StateError(
        'تعذر التحقق من الجلسة. تحقق من الإنترنت وصلاحية الحساب ثم أعد المحاولة.',
      );
    } on TimeoutException {
      throw StateError(
        'انتهت مهلة التحقق من الجلسة. تحقق من الإنترنت ثم أعد المحاولة.',
      );
    }
    final uid = actor['uid'] as String;
    try {
      final override = _aiInvokerOverride;
      final Map<String, dynamic> result;
      if (override != null) {
        result = await override(payload).timeout(const Duration(seconds: 100));
      } else {
        final response =
            await FirebaseFunctions.instanceFor(region: 'us-central1')
                .httpsCallable(
                  'academyai',
                  options: HttpsCallableOptions(
                    timeout: const Duration(seconds: 100),
                  ),
                )
                .call(payload);
        result = Map<String, dynamic>.from(response.data as Map);
      }
      if (_auth.currentUser?.uid != uid) {
        throw StateError('تغيّرت الجلسة؛ تجاهلنا الإجابة لحماية حسابك.');
      }
      if (result['success'] != true ||
          result['answer'] is! String ||
          (result['answer'] as String).trim().isEmpty) {
        throw StateError('لم تصل إجابة صالحة من المساعد. أعد المحاولة.');
      }
      return {...result, 'sessionUid': uid};
    } on FirebaseFunctionsException catch (error) {
      throw StateError(
        error.message ?? 'تعذر الاتصال بالمساعد. تحقق من الشبكة وأعد المحاولة.',
      );
    } on TimeoutException {
      throw StateError('انتهت مهلة الطلب. أعد المحاولة بطلب أقصر.');
    }
  }

  Future<String?> Function()? _deviceIdOverride;
  FirebaseAuth? _authOverride;
  FirebaseFirestore? _firestoreOverride;
  DateTime Function()? _nowOverride;
  FirebaseAuth get _auth => _authOverride ?? FirebaseAuth.instance;
  @override
  FirebaseFirestore get firestore =>
      _firestoreOverride ?? FirebaseFirestore.instance;
  DateTime get _now => (_nowOverride ?? DateTime.now)();

  @override
  final String baseUrl = '';

  final Duration pollingInterval = const Duration(seconds: 60);
  final Map<String, CachedData> _memoryCache = {};
  final Duration _cacheTTL = const Duration(minutes: 5);

  static Map<String, dynamic>? currentUser;
  static const String _userKey = 'cached_user_data';
  StreamSubscription<DocumentSnapshot<Map<String, dynamic>>>?
  _profileSubscription;
  StreamSubscription<DocumentSnapshot<Map<String, dynamic>>>?
  _deviceSubscription;
  Future<bool>? _sessionRestore;
  int _sessionGeneration = 0;
  bool _revokingSession = false;
  void Function(String)? _onSessionRevoked;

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
      if (cachedInMemory != null && cachedInMemory.expiresAt.isAfter(_now)) {
        return cachedInMemory.data;
      }
      final cachedDisk = await _loadCacheRecord(cacheKey);
      if (cachedDisk != null && cachedDisk.expiresAt.isAfter(_now)) {
        _memoryCache[cacheKey] = cachedDisk;
        return cachedDisk.data;
      }
    }

    try {
      final data = await fetcher();
      await _saveToDisk(cacheKey, data);
      _memoryCache[cacheKey] = CachedData(data, _now.add(_cacheTTL));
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
      if (cached != null && cached.expiresAt.isAfter(_now)) {
        if (!controller.isClosed) controller.add(cached.data);
        return;
      }

      try {
        final data = await fetcher();
        if (!controller.isClosed && (emitEmptyResults || data.isNotEmpty)) {
          controller.add(data);
          _saveToDisk(cacheKey, data);
          _memoryCache[cacheKey] = CachedData(data, _now.add(_cacheTTL));
        }
      } catch (_) {}
    }

    void start() async {
      final cached = _memoryCache[cacheKey];
      if (cached != null && cached.expiresAt.isAfter(_now)) {
        if (!controller.isClosed) controller.add(cached.data);
      } else {
        final diskData = await _loadFromDisk(cacheKey);
        if (diskData.isNotEmpty && !controller.isClosed) {
          controller.add(diskData);
          // Show stale disk data, then fetch without extending its expiry.
        }
      }
      tick();
      timer = Timer.periodic(pollingInterval, (_) => tick());
    }

    controller = StreamController<List<dynamic>>(
      onListen: start,
      onCancel: () => timer?.cancel(),
    );

    return controller.stream.asBroadcastStream(
      onCancel: (subscription) => subscription.cancel(),
    );
  }

  Future<void> _saveToDisk(String key, List<dynamic> data) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(
        key,
        FirebaseJson.encode({
          'data': data,
          'expiresAt': _now.add(_cacheTTL).toIso8601String(),
        }),
      );
    } catch (_) {}
  }

  Future<CachedData?> _loadCacheRecord(String key) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString(key);
      if (raw == null) return null;
      final decoded = json.decode(raw);
      // Legacy lists remain available offline, but are always stale.
      if (decoded is List) {
        return CachedData(decoded, DateTime.fromMillisecondsSinceEpoch(0));
      }
      if (decoded is Map && decoded['data'] is List) {
        final expiry = DateTime.tryParse(
          decoded['expiresAt']?.toString() ?? '',
        );
        if (expiry != null) {
          return CachedData(List<dynamic>.from(decoded['data']), expiry);
        }
      }
    } catch (_) {}
    return null;
  }

  Future<List<dynamic>> _loadFromDisk(String key) async {
    return (await _loadCacheRecord(key))?.data ?? [];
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
      await _firestore.collection('academy_users').limit(1).get();
      return {'success': true, 'statusCode': 200, 'mode': 'firestore'};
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
      final nativeUser = _auth.currentUser;
      String? nonEmpty(dynamic value) {
        final text = value?.toString().trim();
        return text == null || text.isEmpty ? null : text;
      }

      final sameIdentity =
          nativeUser == null || (user?['uid'] ?? user?['id']) == nativeUser.uid;
      final name =
          nonEmpty(customUserName) ??
          (sameIdentity ? nonEmpty(user?['displayName']) : null) ??
          nonEmpty(nativeUser?.displayName) ??
          nonEmpty(nativeUser?.email) ??
          (sameIdentity ? nonEmpty(user?['email']) : null) ??
          'قبل تحميل بيانات الحساب';

      await _firestore.collection('system_errors').add({
        'error': error,
        'stackTrace': stackTrace,
        'userId': nativeUser?.uid ?? user?['uid'] ?? user?['id'] ?? 'Anonymous',
        'userName': name,
        'deviceInfo': kIsWeb ? 'Web' : defaultTargetPlatform.name,
        'timestamp': FieldValue.serverTimestamp(),
        'createdAt': DateTime.now().toIso8601String(),
      });
    } catch (_) {}
  }

  Future<String?> _getDeviceId() async {
    try {
      return await (_deviceIdOverride ?? DeviceIdentity.current)();
    } catch (_) {
      return null;
    }
  }

  bool get _nativeOwner =>
      _auth.currentUser?.email?.trim().toLowerCase() == AdminAccess.ownerEmail;

  Future<void> _assertDeviceAllowed(String? id) async {
    if (_nativeOwner) return;
    if (!DeviceIdentity.isScoped(id)) {
      throw const SessionRestoreUnavailable();
    }
    final ban = await _firestore
        .collection('blocked_devices')
        .doc(id)
        .get(const GetOptions(source: Source.server));
    if (ban.exists) {
      throw DeviceAccessDenied(
        ban.data()?['reason']?.toString() ?? 'هذا الجهاز محظور من الأكاديمية.',
      );
    }
  }

  Future<String?> _prepareSessionDevice(
    Map<String, dynamic> profile,
    String uid,
  ) async {
    final id = await _getDeviceId();
    await _assertDeviceAllowed(id);
    if (id != null && profile['lastDeviceId'] != id) {
      await _firestore.collection('academy_users').doc(uid).update({
        'lastDeviceId': id,
      });
    }
    return id;
  }

  void startUserStatusMonitoring(BuildContext context) {
    startSessionProtection(
      onRevoked: (reason) {
        if (!context.mounted) return;
        Navigator.of(context).pushNamedAndRemoveUntil('/', (route) => false);
        ScaffoldMessenger.maybeOf(context)?.showSnackBar(
          SnackBar(content: Text(reason), backgroundColor: Colors.red),
        );
      },
    );
  }

  void startSessionProtection({required void Function(String) onRevoked}) {
    stopMonitoring();
    final uid = _auth.currentUser?.uid;
    if (uid == null || currentUser == null) return;
    final generation = _sessionGeneration;
    _onSessionRevoked = onRevoked;
    _profileSubscription = _firestore
        .collection('academy_users')
        .doc(uid)
        .snapshots()
        .listen(
          (snapshot) async {
            if (generation != _sessionGeneration ||
                _auth.currentUser?.uid != uid) {
              return;
            }
            final data = snapshot.data();
            if (!snapshot.exists) {
              unawaited(revalidateSessionAccess());
              return;
            }
            if (!_nativeOwner && data?['isBlocked'] == true) {
              await _revokeSession(
                uid,
                generation,
                'تم إيقاف وصول حسابك إلى الأكاديمية.',
              );
              return;
            }
            if (data != null && generation == _sessionGeneration) {
              currentUser = FirebaseJson.normalizeMap({
                ...data,
                'uid': uid,
                'id': uid,
                'email': _auth.currentUser?.email ?? '',
              });
            }
          },
          onError: (Object error) {
            if (generation == _sessionGeneration &&
                _auth.currentUser?.uid == uid) {
              unawaited(revalidateSessionAccess());
            }
          },
        );
    unawaited(_watchSessionDevice(uid, generation));
  }

  Future<void> _watchSessionDevice(String uid, int generation) async {
    final id = await _getDeviceId();
    if (generation != _sessionGeneration ||
        _auth.currentUser?.uid != uid ||
        _nativeOwner) {
      return;
    }
    if (!DeviceIdentity.isScoped(id)) {
      // Missing platform identity is not evidence of an administrative ban.
      return;
    }
    _deviceSubscription = _firestore
        .collection('blocked_devices')
        .doc(id)
        .snapshots()
        .listen(
          (snapshot) {
            if (snapshot.exists) {
              unawaited(
                _revokeSession(
                  uid,
                  generation,
                  'تم حظر هذا الجهاز من الأكاديمية.',
                ),
              );
            }
          },
          onError: (Object error) {
            if (generation == _sessionGeneration &&
                _auth.currentUser?.uid == uid) {
              unawaited(revalidateSessionAccess());
            }
          },
        );
  }

  Future<void> _revokeSession(String uid, int generation, String reason) async {
    if (_nativeOwner ||
        _revokingSession ||
        generation != _sessionGeneration ||
        _auth.currentUser?.uid != uid) {
      return;
    }
    _revokingSession = true;
    final notify = _onSessionRevoked;
    try {
      await logout();
    } finally {
      _revokingSession = false;
      notify?.call(reason);
    }
  }

  Future<void> revalidateSessionAccess() async {
    final uid = _auth.currentUser?.uid;
    if (uid == null || currentUser == null || _nativeOwner) return;
    final generation = _sessionGeneration;
    try {
      final snapshot = await _firestore
          .collection('academy_users')
          .doc(uid)
          .get(const GetOptions(source: Source.server));
      if (!snapshot.exists || snapshot.data()?['isBlocked'] == true) {
        await _revokeSession(uid, generation, 'تم حظر الحساب أو إنهاء عضويته.');
        return;
      }
      await _assertDeviceAllowed(await _getDeviceId());
    } on DeviceAccessDenied catch (error) {
      await _revokeSession(uid, generation, error.reason);
    } catch (_) {
      // Existing offline work remains local; server rules authorize every sync.
    }
  }

  void stopMonitoring() {
    _sessionGeneration++;
    _onSessionRevoked = null;
    final profile = _profileSubscription, device = _deviceSubscription;
    _profileSubscription = null;
    _deviceSubscription = null;
    if (profile != null) unawaited(profile.cancel());
    if (device != null) unawaited(device.cancel());
  }

  // ===========================================================================
  // مصادقة المستخدمين وحظر الأجهزة
  // ===========================================================================
  @override
  Future<Map<String, dynamic>> login(String email, String password) async {
    final deviceId = await _getDeviceId();
    String? fcmToken;
    try {
      if (!kIsWeb) fcmToken = await FirebaseMessaging.instance.getToken();
    } catch (_) {}

    try {
      // 1. تسجيل الدخول عبر Firebase Auth
      final credential = await _auth.signInWithEmailAndPassword(
        email: email.trim(),
        password: password,
      );

      final uid = credential.user?.uid;
      if (uid == null) {
        return {'success': false, 'error': 'تعذر العثور على معرّف الحساب'};
      }

      // 2. جلب الملف التعريفي للمستخدم من مجموعة users في Firestore
      final userDoc = await _loadAccountProfile(credential.user!);

      if (!userDoc.exists) {
        await logout();
        return {
          'success': false,
          'error': 'بيانات المستخدم غير موجودة في قاعدة البيانات',
        };
      }

      final data = Map<String, dynamic>.from(userDoc.data()!);
      data['uid'] = uid;
      data['id'] = uid;
      data['email'] = credential.user?.email ?? email.trim();

      // 3. التحقق من حالة الحظر
      if (data['isBlocked'] == true &&
          credential.user?.email?.trim().toLowerCase() !=
              AdminAccess.ownerEmail) {
        await logout();
        return {
          'success': false,
          'error': 'تم حظر حسابك من قبل الإدارة',
          'reason': 'blocked',
        };
      }

      await _prepareSessionDevice(data, uid);

      // 4. تحديث معرّف الجهاز وتوكن الإشعارات ووقت آخر دخول في Firestore
      final updates = <String, dynamic>{
        'lastDeviceId': ?deviceId,
        'fcmToken': ?fcmToken,
        'lastLoginAt': DateTime.now().toIso8601String(),
      };
      await _firestore.collection('academy_users').doc(uid).update(updates);
      data.addAll(updates);

      // 5. حفظ بيانات الجلسة الحالية محلياً
      await saveUserToPrefs(data);
      currentUser = FirebaseJson.normalizeMap(data);
      await NotificationService().syncCurrentSession();
      if (kIsWeb) {
        unawaited(OfflineEvaluationSyncService().syncPendingEvaluations());
      }

      return {'success': true};
    } on DeviceAccessDenied catch (error) {
      await logout();
      return {
        'success': false,
        'error': 'DEVICE_BANNED',
        'reason': error.reason,
      };
    } on FirebaseAuthException catch (e) {
      await logout();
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
      // Signing in may have succeeded before a profile/network request failed.
      // Preserve Firebase's persisted identity so verification can be retried.
      currentUser = null;
      _logError("FIREBASE_LOGIN_EX", e.toString(), tempUserName: email);
      return {'success': false, 'error': 'حدث خطأ أثناء الاتصال: $e'};
    }
  }

  Future<DocumentSnapshot<Map<String, dynamic>>> _loadAccountProfile(
    User user,
  ) async {
    final ref = _firestore.collection('academy_users').doc(user.uid);
    var snapshot = await ref.get(const GetOptions(source: Source.server));
    if (!snapshot.exists &&
        user.email?.trim().toLowerCase() == AdminAccess.ownerEmail &&
        _auth.currentUser?.uid == user.uid) {
      await ref.set({
        'uid': user.uid,
        'email': user.email,
        'displayName': user.displayName ?? 'المالك',
        'role': 'owner',
        'isBlocked': false,
        'createdAt': FieldValue.serverTimestamp(),
      });
      snapshot = await ref.get(const GetOptions(source: Source.server));
    }
    return snapshot;
  }

  Future<String> createManagedUser(Map<String, dynamic> input) async {
    await AdminAccess.verify(auth: _auth, firestore: _firestore);
    final result = await FirebaseFunctions.instance
        .httpsCallable('createnewuser')
        .call(input);
    final data = Map<String, dynamic>.from(result.data as Map);
    if (data['success'] != true || data['uid'] is! String) {
      throw StateError('تعذر التأكد من إنشاء الحساب.');
    }
    await invalidateCacheKey('CACHE_ACADEMY_USERS_V1');
    return data['uid'] as String;
  }

  @override
  Future<Map<String, dynamic>> signup({
    required String email,
    required String password,
    required String displayName,
    required String role,
    required String affiliation,
  }) async {
    if (role != 'trainee') {
      return {
        'success': false,
        'error': 'إنشاء حساب مدرب أو مدير يحتاج تصريحًا من الإدارة.',
      };
    }
    final deviceId = await _getDeviceId();
    String? fcmToken;
    try {
      if (!kIsWeb) fcmToken = await FirebaseMessaging.instance.getToken();
    } catch (_) {}

    try {
      final userCredential = await _auth.createUserWithEmailAndPassword(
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
        'fcmToken': ?fcmToken,
        'deviceId': deviceId,
        'createdAt': FieldValue.serverTimestamp(),
        'permissions': {
          'canViewTrainings': true,
          'canViewProgress': true,
          'canViewCompetitions': true,
          'canViewQuizzes': false,
        },
      };

      await _firestore
          .collection('academy_users')
          .doc(uid)
          .set(createdUserData, SetOptions(merge: true));
      return await login(email, password);
    } catch (e) {
      _logError("SIGNUP_EX", e.toString());
      return {'success': false, 'error': 'Connection error'};
    }
  }

  @override
  Future<Map<String, dynamic>?> fetchUser(String uid) async {
    final data = await super.fetchUser(uid);
    final authUser = _auth.currentUser;
    if (data != null && authUser?.uid == uid) {
      data['email'] = authUser?.email ?? '';
    }
    return data;
  }

  @override
  Future<bool> tryAutoLogin() {
    return _sessionRestore ??= _restoreSession().whenComplete(() {
      _sessionRestore = null;
    });
  }

  Future<bool> _restoreSession() async {
    final generation = _sessionGeneration;
    String? restoringUid;
    bool unchanged() =>
        generation == _sessionGeneration &&
        (restoringUid == null || _auth.currentUser?.uid == restoringUid);

    try {
      final user = kIsWeb
          ? await _auth.authStateChanges().first.timeout(
              const Duration(seconds: 12),
            )
          : _auth.currentUser;
      if (!unchanged()) return false;
      if (user == null) {
        await logout();
        return false;
      }
      restoringUid = user.uid;
      // Refresh both authentication and authorization before restoring a session.
      await user.getIdToken(true).timeout(const Duration(seconds: 15));
      final doc = await _loadAccountProfile(
        user,
      ).timeout(const Duration(seconds: 15));
      if (!unchanged() || _auth.currentUser?.uid != user.uid) return false;
      if (!doc.exists ||
          (doc.data()?['isBlocked'] == true &&
              user.email?.trim().toLowerCase() != AdminAccess.ownerEmail)) {
        await logout();
        return false;
      }
      if (!unchanged() || _auth.currentUser?.uid != user.uid) return false;
      final deviceId = await _prepareSessionDevice(
        doc.data()!,
        user.uid,
      ).timeout(const Duration(seconds: 15));
      if (!unchanged() || _auth.currentUser?.uid != user.uid) return false;
      final data = {
        ...doc.data()!,
        'lastDeviceId': ?deviceId,
        'uid': user.uid,
        'id': user.uid,
        'email': user.email ?? '',
      };
      await saveUserToPrefs(data);
      if (!unchanged()) return false;
      currentUser = FirebaseJson.normalizeMap(data);
      try {
        await NotificationService().syncCurrentSession();
      } catch (_) {
        // Push registration is optional and must not destroy authentication.
      }
      if (kIsWeb) {
        unawaited(OfflineEvaluationSyncService().syncPendingEvaluations());
      }
      return true;
    } on DeviceAccessDenied {
      if (unchanged()) await logout();
      return false;
    } on FirebaseAuthException catch (error) {
      if (!unchanged()) return false;
      if (const {
        'user-disabled',
        'user-not-found',
        'user-token-expired',
        'invalid-user-token',
        'invalid-refresh-token',
      }.contains(error.code)) {
        await logout();
        return false;
      }
      currentUser = null;
      throw const SessionRestoreUnavailable();
    } catch (_) {
      if (!unchanged()) return false;
      currentUser = null;
      // Keep native authentication and stored data on connectivity/service errors.
      // The UI waits for server verification; cached permissions grant no access.
      throw const SessionRestoreUnavailable();
    }
  }

  @override
  Future<void> logout() async {
    stopMonitoring();
    await NotificationService().detachCurrentSession();
    currentUser = null;
    _memoryCache.clear();
    try {
      await _auth.signOut();
    } finally {
      final prefs = await SharedPreferences.getInstance();
      await prefs.remove(_userKey);
      await prefs.remove('CACHED_CURRENT_USER');
      final keys = prefs
          .getKeys()
          .where((k) => k.startsWith('CACHE_'))
          .toList();
      for (final key in keys) {
        await prefs.remove(key);
      }
    }
  }

  Future<Map<String, dynamic>> checkDeviceBan() async {
    try {
      await _assertDeviceAllowed(await _getDeviceId());
      return {'isBanned': false};
    } on DeviceAccessDenied catch (error) {
      return {'isBanned': true, 'reason': error.reason};
    }
  }

  Future<Set<String>> blockedAcademyDeviceIds() async {
    await AdminAccess.verify(
      ownerOnly: true,
      auth: _auth,
      firestore: _firestore,
    );
    final docs = await _firestore
        .collection('blocked_devices')
        .get(const GetOptions(source: Source.server));
    return docs.docs.map((d) => d.id).where(DeviceIdentity.isScoped).toSet();
  }

  Future<void> setUserBlocked(
    String uid,
    bool blocked, {
    String reason = '',
  }) async {
    final actor = await AdminAccess.verify(
      ownerOnly: true,
      auth: _auth,
      firestore: _firestore,
    );
    if (uid.isEmpty || uid == actor['uid']) {
      throw StateError('لا يمكن حظر حسابك الحالي.');
    }
    final ref = _firestore.collection('academy_users').doc(uid);
    final audit = _firestore.collection('academy_block_audit').doc();
    await _firestore.runTransaction((tx) async {
      final target = await tx.get(ref);
      if (!target.exists || AdminAccess.isOwner(target.data())) {
        throw StateError('لا يمكن حظر حساب مالك.');
      }
      if (target.data()?['isBlocked'] == blocked) return;
      tx.set(ref, {
        'isBlocked': blocked,
        'blockedBy': actor['uid'],
        'blockedAt': FieldValue.serverTimestamp(),
        'blockReason': reason.trim(),
      }, SetOptions(merge: true));
      tx.set(audit, {
        'targetUid': uid,
        'action': blocked ? 'block_user' : 'unblock_user',
        'actorUid': actor['uid'],
        'reason': reason.trim(),
        'createdAt': FieldValue.serverTimestamp(),
      });
    });
    await invalidateCacheKey('CACHE_ACADEMY_USERS_V1');
  }

  Future<void> setDeviceBlocked(
    String id,
    bool blocked, {
    String reason = '',
  }) async {
    final actor = await AdminAccess.verify(
      ownerOnly: true,
      auth: _auth,
      firestore: _firestore,
    );
    if (!DeviceIdentity.isScoped(id)) {
      throw ArgumentError(
        'هذا معرّف قديم؛ يلزم دخول الجهاز بالنسخة المحدثة أولًا.',
      );
    }
    final ref = _firestore.collection('blocked_devices').doc(id);
    final audit = _firestore.collection('academy_block_audit').doc();
    await _firestore.runTransaction((tx) async {
      final existing = await tx.get(ref);
      if (existing.exists == blocked) return;
      if (blocked) {
        tx.set(ref, {
          'deviceId': id,
          'reason': reason.trim(),
          'bannedBy': actor['uid'],
          'bannedAt': FieldValue.serverTimestamp(),
          'scope': 'drone-academy',
        });
      } else {
        tx.delete(ref);
      }
      tx.set(audit, {
        'deviceId': id,
        'action': blocked ? 'block_device' : 'unblock_device',
        'actorUid': actor['uid'],
        'reason': reason.trim(),
        'createdAt': FieldValue.serverTimestamp(),
      });
    });
  }

  Future<bool> banDevice(String deviceId, String reason) async {
    try {
      await setDeviceBlocked(deviceId, true, reason: reason);
      return true;
    } catch (_) {
      return false;
    }
  }

  Future<bool> unbanDevice(String deviceId) async {
    try {
      await setDeviceBlocked(deviceId, false);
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
  FirebaseFirestore get _firestore => firestore;

  Future<bool> sendBroadcastNotification(String title, String body) async {
    try {
      await _firestore.collection('notifications').add({
        'title': title,
        'body': body,
        'targetType': 'all',
        'source': 'drone-academy',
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
        'source': 'drone-academy',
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

  Future<List<Map<String, dynamic>>> previewPermissionAudience() async {
    final actor = await AdminAccess.verify(
      ownerOnly: true,
      auth: _auth,
      firestore: _firestore,
    );
    final snapshot = await _firestore
        .collection('academy_users')
        .get(const GetOptions(source: Source.server));
    if (_auth.currentUser?.uid != actor['uid']) {
      throw StateError('تغير الحساب.');
    }
    return [
      for (final doc in snapshot.docs)
        if (doc.id != actor['uid'])
          {...doc.data(), 'uid': doc.id, 'id': doc.id},
    ];
  }

  Future<Map<String, dynamic>> updateBulkPermissions({
    required String targetType,
    String? targetValue,
    required bool includeAdmins,
    required Map<String, bool> permissions,
    List<String>? expectedUserIds,
  }) async {
    if (!{
          'all',
          'role',
          'affiliation',
          'brigade',
          'unit',
        }.contains(targetType) ||
        (targetType != 'all' &&
            (targetValue == null || targetValue.trim().isEmpty))) {
      throw ArgumentError('حدد نطاقًا صالحًا لتحديث الصلاحيات.');
    }
    if (permissions.isEmpty ||
        permissions.keys.any(
          (key) =>
              !AppPermissions.allPermissions.any((item) => item.key == key),
        )) {
      throw ArgumentError('قائمة الصلاحيات غير صالحة.');
    }
    if (targetType == 'unit' &&
        !PermissionAudience.scopes.containsKey(targetValue)) {
      throw ArgumentError('الوحدة المحددة غير صالحة.');
    }
    final actor = await AdminAccess.verify(
      ownerOnly: true,
      auth: _auth,
      firestore: _firestore,
    );
    var updated = 0;
    try {
      Query<Map<String, dynamic>> query = _firestore.collection(
        'academy_users',
      );
      if (targetType == 'role') {
        query = query.where('role', isEqualTo: targetValue);
      } else if (targetType == 'affiliation' || targetType == 'brigade') {
        query = query.where('affiliation', isEqualTo: targetValue);
      }
      final snapshot = await query.get(const GetOptions(source: Source.server));
      final confirmedIds = expectedUserIds?.toSet();
      final targets = snapshot.docs.where((doc) {
        final data = doc.data();
        return doc.id != actor['uid'] &&
            (confirmedIds == null || confirmedIds.contains(doc.id)) &&
            PermissionAudience.eligible(data, includeAdmins: includeAdmins) &&
            (targetType != 'unit' ||
                PermissionAudience.matches(data, targetValue!));
      }).toList();
      for (var offset = 0; offset < targets.length; offset += 100) {
        final verifiedActor = await AdminAccess.verify(
          ownerOnly: true,
          auth: _auth,
          firestore: _firestore,
        );
        if (verifiedActor['uid'] != actor['uid']) {
          throw StateError('تغير حساب المالك. توقفت العملية.');
        }
        final refs = targets
            .skip(offset)
            .take(100)
            .map((d) => d.reference)
            .toList();
        final count = await _firestore.runTransaction<int>((transaction) async {
          final docs = <DocumentSnapshot<Map<String, dynamic>>>[];
          for (final ref in refs) {
            docs.add(await transaction.get(ref));
          }
          var count = 0;
          for (var i = 0; i < docs.length; i++) {
            final data = docs[i].data();
            if (data == null ||
                !PermissionAudience.eligible(
                  data,
                  includeAdmins: includeAdmins,
                )) {
              continue;
            }
            // Recheck the scope if affiliation or role changed during the operation.
            if (targetType == 'role' && data['role'] != targetValue) continue;
            if ((targetType == 'affiliation' || targetType == 'brigade') &&
                data['affiliation'] != targetValue) {
              continue;
            }
            if (targetType == 'unit' &&
                !PermissionAudience.matches(data, targetValue!)) {
              continue;
            }
            if (permissions.entries.every(
              (entry) =>
                  PermissionAudience.enabled(data, entry.key) == entry.value,
            )) {
              continue;
            }
            transaction.set(refs[i], {
              'permissions': PermissionAudience.merge(data, permissions),
              ...permissions,
            }, SetOptions(merge: true));
            count++;
          }
          return count;
        });
        updated += count;
      }
      return {'success': true, 'updatedCount': updated};
    } catch (e) {
      throw Exception('توقف تحديث الصلاحيات بعد $updated مستخدم: $e');
    } finally {
      if (updated > 0) await invalidateCacheKey('CACHE_ACADEMY_USERS_V1');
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
    await AdminAccess.verify(
      ownerOnly: true,
      auth: _auth,
      firestore: _firestore,
    );
    final ref = _firestore.collection('academy_users').doc(uid);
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
    await invalidateCacheKey('CACHE_ACADEMY_USERS_V1');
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
          .collection('academy_users')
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
    await AdminAccess.verify(
      ownerOnly: true,
      auth: _auth,
      firestore: _firestore,
    );
    await _firestore.collection('academy_users').doc(uid).update({
      'hasAdvancedAccess': hasAccess,
    });
    await invalidateCacheKey('CACHE_ACADEMY_USERS_V1');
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
        "manualScores": ?manualScores,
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
