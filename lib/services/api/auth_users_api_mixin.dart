import 'dart:convert';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';
import 'api_client_base.dart';

mixin AuthUsersApiMixin on ApiClientBase {
  // جلب المستخدمين المباشر
  Future<List<dynamic>> fetchUsers() async {
    try {
      final response = await http
          .get(Uri.parse('$baseUrl/users'), headers: authHeaders)
          .timeout(const Duration(seconds: 12));
      if (response.statusCode == 200) {
        return jsonDecode(response.body) as List<dynamic>;
      }
      return [];
    } catch (_) {
      return [];
    }
  }

  Stream<List<dynamic>> streamUsers() =>
      createSmartStream(fetcher: fetchUsers, cacheKey: 'CACHE_USERS');
  static const String _userStorageKey = 'CACHED_CURRENT_USER';

  // تسجيل الدخول
  Future<Map<String, dynamic>?> login(String email, String password) async {
    try {
      final response = await http
          .post(
            Uri.parse('$baseUrl/auth/login'),
            headers: authHeaders,
            body: jsonEncode({'email': email.trim(), 'password': password}),
          )
          .timeout(const Duration(seconds: 12));
      if (response.statusCode == 200) {
        final data = jsonDecode(response.body) as Map<String, dynamic>;
        await saveUserToPrefs(data);
        return data;
      }
      return null;
    } catch (_) {
      return null;
    }
  }

  // إنشاء حساب جديد بالتوقيع المطابق للمشروع
  Future<Map<String, dynamic>> signup({
    required String email,
    required String password,
    required String displayName,
    required String role,
    required String affiliation,
  }) async {
    try {
      final response = await http
          .post(
            Uri.parse('$baseUrl/auth/signup'),
            headers: authHeaders,
            body: jsonEncode({
              'email': email.trim(),
              'password': password,
              'displayName': displayName.trim(),
              'role': role,
              'affiliation': affiliation,
            }),
          )
          .timeout(const Duration(seconds: 15));
      if (response.statusCode == 200 || response.statusCode == 201) {
        return jsonDecode(response.body) as Map<String, dynamic>;
      }
      return {'error': 'Failed to signup'};
    } catch (e) {
      return {'error': e.toString()};
    }
  }

  // تسجيل الخروج
  Future<void> logout() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.remove(_userStorageKey);
      await prefs.remove('cached_user_data');
    } catch (_) {}
  }

  // حفظ بيانات المستخدم محلياً
  Future<void> saveUserToPrefs(Map<String, dynamic> user) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(_userStorageKey, jsonEncode(user));
    } catch (_) {}
  }

  // محاولة تسجيل الدخول التلقائي بتوقيع Future<bool>
  Future<bool> tryAutoLogin() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final userStr = prefs.getString(_userStorageKey);
      return userStr != null && userStr.isNotEmpty;
    } catch (_) {
      return false;
    }
  }

  // جلب بيانات مستخدم محدد
  Future<Map<String, dynamic>?> fetchUser(String uid) async {
    if (uid.isEmpty) return null;
    try {
      final response = await http
          .get(Uri.parse('$baseUrl/users/$uid'), headers: authHeaders)
          .timeout(const Duration(seconds: 10));
      if (response.statusCode == 200) {
        return jsonDecode(response.body) as Map<String, dynamic>;
      }
      return null;
    } catch (_) {
      return null;
    }
  }

  // جلب قائمة جميع المستخدمين
  Future<List<dynamic>> getUsers({bool forceRefresh = false}) async {
    try {
      final response = await http
          .get(Uri.parse('$baseUrl/users'), headers: authHeaders)
          .timeout(const Duration(seconds: 12));
      if (response.statusCode == 200) {
        return jsonDecode(response.body) as List<dynamic>;
      }
      return [];
    } catch (_) {
      return [];
    }
  }

  // تحديث بيانات المستخدم (يقبل Map فقط كما في ApiService)
  Future<bool> updateUser(Map<String, dynamic> userData) async {
    try {
      final uid = userData['uid'] ?? userData['id'] ?? '';
      if (uid.isEmpty) return false;
      final response = await http
          .post(
            Uri.parse('$baseUrl/users'),
            headers: authHeaders,
            body: jsonEncode(withRequester({...userData, 'uid': uid})),
          )
          .timeout(const Duration(seconds: 12));
      return response.statusCode == 200;
    } catch (_) {
      return false;
    }
  }

  // حذف مستخدم
  Future<bool> deleteUser(String uid) async {
    if (uid.isEmpty) return false;
    try {
      final response = await http
          .delete(Uri.parse('$baseUrl/users/$uid'), headers: authHeaders)
          .timeout(const Duration(seconds: 10));
      return response.statusCode == 200;
    } catch (_) {
      return false;
    }
  }
}
