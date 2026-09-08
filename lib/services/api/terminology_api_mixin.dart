import 'dart:convert';
import 'package:http/http.dart' as http;
import 'api_client_base.dart';

mixin TerminologyApiMixin on ApiClientBase {
  // جلب المصطلحات التكتيكية
  Future<List<dynamic>> getTerminology({
    String category = 'all',
    bool forceRefresh = false,
  }) async {
    try {
      String url = '$baseUrl/terminology';
      if (category != null && category.isNotEmpty && category != 'all') {
        url += '?category=$category';
      }
      final response = await http
          .get(Uri.parse(url), headers: authHeaders)
          .timeout(const Duration(seconds: 10));
      if (response.statusCode == 200) {
        return jsonDecode(response.body) as List<dynamic>;
      }
      return [];
    } catch (_) {
      return [];
    }
  }

  // اسم بديل متوافق مع الاستدعاءات
  Future<List<dynamic>> fetchTerminology({String? category}) async {
    return getTerminology(category: category ?? 'all');
  }

  // إرسال نتيجة التحدي
  Future<bool> submitChallengeResult(Map<String, dynamic> challengeData) async {
    try {
      final response = await http
          .post(
            Uri.parse('$baseUrl/terminology/challenge/submit'),
            headers: {'Content-Type': 'application/json', ...authHeaders},
            body: jsonEncode(challengeData),
          )
          .timeout(const Duration(seconds: 12));
      return response.statusCode == 200;
    } catch (_) {
      return false;
    }
  }

  // جلب لوحة الصدارة للجولة النشطة
  Future<List<dynamic>> fetchChallengeLeaderboard() async {
    try {
      final response = await http
          .get(Uri.parse('$baseUrl/terminology/challenge/leaderboard'), headers: authHeaders)
          .timeout(const Duration(seconds: 10));
      if (response.statusCode == 200) {
        return jsonDecode(response.body) as List<dynamic>;
      }
      return [];
    } catch (_) {
      return [];
    }
  }

  // جلب كافة تقارير التحدي (المالك)
  Future<List<dynamic>> fetchOwnerAllChallenges() async {
    try {
      final response = await http
          .get(Uri.parse('$baseUrl/admin/terminology/challenges/all'), headers: authHeaders)
          .timeout(const Duration(seconds: 12));
      if (response.statusCode == 200) {
        return jsonDecode(response.body) as List<dynamic>;
      }
      return [];
    } catch (_) {
      return [];
    }
  }

  // جلب إعدادات التحدي
  Future<Map<String, dynamic>> fetchChallengeConfig() async {
    try {
      final response = await http
          .get(Uri.parse('$baseUrl/terminology/challenge/config'), headers: authHeaders)
          .timeout(const Duration(seconds: 8));
      if (response.statusCode == 200) {
        return jsonDecode(response.body) as Map<String, dynamic>;
      }
      return {};
    } catch (_) {
      return {};
    }
  }

  // تحديث إعدادات التحدي
  Future<bool> updateChallengeConfig(Map<String, dynamic> config) async {
    try {
      final response = await http
          .post(
            Uri.parse('$baseUrl/terminology/challenge/config'),
            headers: {'Content-Type': 'application/json', ...authHeaders},
            body: jsonEncode(config),
          )
          .timeout(const Duration(seconds: 10));
      return response.statusCode == 200;
    } catch (_) {
      return false;
    }
  }

  // تصفير لوحة الصدارة
  Future<bool> resetChallengeLeaderboard() async {
    try {
      final response = await http
          .post(Uri.parse('$baseUrl/terminology/challenge/reset-leaderboard'), headers: authHeaders)
          .timeout(const Duration(seconds: 10));
      return response.statusCode == 200;
    } catch (_) {
      return false;
    }
  }

  // حذف نتيجة فردية
  Future<bool> deleteTerminologyChallenge(String id) async {
    try {
      final response = await http
          .delete(Uri.parse('$baseUrl/admin/terminology/challenge/$id'), headers: authHeaders)
          .timeout(const Duration(seconds: 8));
      return response.statusCode == 200;
    } catch (_) {
      return false;
    }
  }

  // الجلسة الحالية
  Future<Map<String, dynamic>?> getCurrentChallengeSession() async {
    try {
      final response = await http
          .get(Uri.parse('$baseUrl/terminology/session/current'), headers: authHeaders)
          .timeout(const Duration(seconds: 10));
      if (response.statusCode == 200) {
        return jsonDecode(response.body) as Map<String, dynamic>;
      }
      return null;
    } catch (_) {
      return null;
    }
  }

  // بدء جلسة جديدة (أرشفة السابقة)
  Future<bool> startNewChallengeSession([String? sessionName]) async {
    try {
      final response = await http
          .post(
            Uri.parse('$baseUrl/terminology/session/start'),
            headers: {'Content-Type': 'application/json', ...authHeaders},
            body: jsonEncode({'sessionName': sessionName ?? ''}),
          )
          .timeout(const Duration(seconds: 12));
      return response.statusCode == 200;
    } catch (_) {
      return false;
    }
  }

  // إقفال الجلسة الحالية
  Future<bool> closeChallengeSession() async {
    try {
      final response = await http
          .post(Uri.parse('$baseUrl/terminology/session/close'), headers: authHeaders)
          .timeout(const Duration(seconds: 10));
      return response.statusCode == 200;
    } catch (_) {
      return false;
    }
  }

  // تفريغ الأرشيف
  Future<bool> clearArchivedChallenges() async {
    try {
      final response = await http
          .post(Uri.parse('$baseUrl/admin/terminology/challenges/clear-archive'), headers: authHeaders)
          .timeout(const Duration(seconds: 15));
      return response.statusCode == 200;
    } catch (_) {
      return false;
    }
  }

  // تفريغ سجلات الجلسة الحالية
  Future<bool> clearCurrentSessionChallenges() async {
    try {
      final response = await http
          .post(Uri.parse('$baseUrl/terminology/challenges/clear-current'), headers: authHeaders)
          .timeout(const Duration(seconds: 12));
      return response.statusCode == 200;
    } catch (_) {
      return false;
    }
  }

  // سجل تحديات المتدرب الفردي
  Future<List<dynamic>> getTraineeChallengeHistory({
    String? traineeUid,
    bool forceRefresh = false,
  }) async {
    final uid = traineeUid ?? '';
    if (uid.isEmpty) return [];
    try {
      final response = await http
          .get(Uri.parse('$baseUrl/terminology/challenges/user/$uid'), headers: authHeaders)
          .timeout(const Duration(seconds: 10));
      if (response.statusCode == 200) {
        return jsonDecode(response.body) as List<dynamic>;
      }
      return [];
    } catch (_) {
      return [];
    }
  }
}