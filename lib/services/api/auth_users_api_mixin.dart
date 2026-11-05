import '../firebase_json.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'api_client_base.dart';

mixin AuthUsersApiMixin on ApiClientBase {
  static const String _userStorageKey = 'CACHED_CURRENT_USER';
  FirebaseFirestore get _firestore => firestore;

  // جلب المستخدمين المباشر من Firestore
  Future<List<dynamic>> fetchUsers({bool throwOnError = false}) async {
    try {
      final snapshot = await _firestore.collection('academy_users').get();
      return snapshot.docs.map((doc) {
        final data = Map<String, dynamic>.from(doc.data());
        data['id'] = doc.id;
        data['uid'] = doc.id;
        return data;
      }).toList();
    } catch (e) {
      logApiError("FETCH_USERS_FIRESTORE", e.toString());
      if (throwOnError) rethrow;
      return [];
    }
  }

  Stream<List<dynamic>> streamUsers() {
    return _firestore.collection('academy_users').snapshots().map((snapshot) {
      return snapshot.docs.map((doc) {
        final data = Map<String, dynamic>.from(doc.data());
        data['id'] = doc.id;
        data['uid'] = doc.id;
        return data;
      }).toList();
    });
  }

  // تسجيل الدخول عبر Firebase Auth وجلب الملف الشخصي
  Future<Map<String, dynamic>?> login(String email, String password) async {
    try {
      final credential = await FirebaseAuth.instance.signInWithEmailAndPassword(
        email: email.trim(),
        password: password,
      );

      final uid = credential.user?.uid;
      if (uid == null) return null;

      final doc = await _firestore.collection('academy_users').doc(uid).get();
      if (!doc.exists) return null;

      final data = Map<String, dynamic>.from(doc.data()!);
      data['uid'] = uid;
      data['id'] = uid;

      await saveUserToPrefs(data);
      return data;
    } catch (e) {
      logApiError("AUTH_LOGIN_FIRESTORE", e.toString());
      return null;
    }
  }

  // إنشاء حساب جديد عبر Firebase Auth و Firestore
  Future<Map<String, dynamic>> signup({
    required String email,
    required String password,
    required String displayName,
    required String role,
    required String affiliation,
  }) async {
    try {
      final credential = await FirebaseAuth.instance
          .createUserWithEmailAndPassword(
            email: email.trim(),
            password: password,
          );

      final uid = credential.user?.uid;
      if (uid == null) {
        return {'error': 'فشل إنشاء الحساب عبر Firebase'};
      }

      final userData = {
        'id': uid,
        'uid': uid,
        'email': email.trim(),
        'displayName': displayName.trim(),
        'role': role,
        'affiliation': affiliation,
        'createdAt': DateTime.now().toIso8601String(),
        'isBlocked': false,
        'level': 1,
      };

      await _firestore.collection('academy_users').doc(uid).set(userData);
      await credential.user?.updateDisplayName(displayName.trim());
      await saveUserToPrefs(userData);

      return {'success': true, ...userData};
    } on FirebaseAuthException catch (e) {
      return {'error': e.message ?? 'فشل إنشاء الحساب'};
    } catch (e) {
      return {'error': e.toString()};
    }
  }

  // تسجيل الخروج
  Future<void> logout() async {
    try {
      await FirebaseAuth.instance.signOut();
      final prefs = await SharedPreferences.getInstance();
      await prefs.remove(_userStorageKey);
      await prefs.remove('cached_user_data');
    } catch (_) {}
  }

  // حفظ بيانات المستخدم محلياً
  Future<void> saveUserToPrefs(Map<String, dynamic> user) async {
    final prefs = await SharedPreferences.getInstance();
    final encoded = FirebaseJson.encode(user);
    await prefs.setString(_userStorageKey, encoded);
    await prefs.setString('cached_user_data', encoded);
  }

  // محاولة تسجيل الدخول التلقائي
  Future<bool> tryAutoLogin() async {
    try {
      final currentUser = FirebaseAuth.instance.currentUser;
      if (currentUser != null) {
        final doc = await _firestore
            .collection('academy_users')
            .doc(currentUser.uid)
            .get();
        if (doc.exists && doc.data()?['isBlocked'] != true) {
          final data = Map<String, dynamic>.from(doc.data()!);
          data['uid'] = currentUser.uid;
          data['id'] = currentUser.uid;
          await saveUserToPrefs(data);
          return true;
        }
      }
      final prefs = await SharedPreferences.getInstance();
      final userStr = prefs.getString(_userStorageKey);
      return userStr != null && userStr.isNotEmpty;
    } catch (_) {
      return false;
    }
  }

  // جلب بيانات مستخدم محدد مباشرة من Firestore
  Future<Map<String, dynamic>?> fetchUser(String uid) async {
    if (uid.isEmpty) return null;
    try {
      final doc = await _firestore.collection('academy_users').doc(uid).get();
      if (doc.exists && doc.data() != null) {
        final data = Map<String, dynamic>.from(doc.data()!);
        data['uid'] = uid;
        data['id'] = uid;
        return data;
      }
      return null;
    } catch (e) {
      logApiError("FETCH_USER_FIRESTORE", e.toString());
      return null;
    }
  }

  // جلب قائمة جميع المستخدمين مع دعم الكاش
  Future<List<dynamic>> getUsers({bool forceRefresh = false}) async {
    return fetchWithCache(
      cacheKey: 'CACHE_ACADEMY_USERS_V1',
      forceRefresh: forceRefresh,
      fetcher: () => fetchUsers(throwOnError: true),
    );
  }

  // تحديث بيانات المستخدم في Firestore
  Future<bool> updateUser(Map<String, dynamic> userData) async {
    try {
      final uid = (userData['uid'] ?? userData['id'] ?? '').toString();
      if (uid.isEmpty) return false;

      final dataToUpdate = Map<String, dynamic>.from(userData);
      dataToUpdate.remove('requester');
      dataToUpdate.remove('uid');
      dataToUpdate.remove('id');

      await _firestore
          .collection('academy_users')
          .doc(uid)
          .set(dataToUpdate, SetOptions(merge: true));
      await invalidateCacheKey('CACHE_ACADEMY_USERS_V1');
      return true;
    } catch (e) {
      logApiError("UPDATE_USER_FIRESTORE", e.toString());
      return false;
    }
  }

  // حذف مستخدم
  Future<bool> deleteUser(String uid) async {
    if (uid.isEmpty) return false;
    try {
      await _firestore.collection('academy_users').doc(uid).delete();
      await invalidateCacheKey('CACHE_ACADEMY_USERS_V1');
      return true;
    } catch (e) {
      logApiError("DELETE_USER_FIRESTORE", e.toString());
      return false;
    }
  }
}
