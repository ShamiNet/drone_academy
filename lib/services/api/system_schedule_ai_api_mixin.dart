import 'dart:async';
import 'dart:convert';
import 'package:drone_academy/models/ai_query_history.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';
import 'api_client_base.dart';

mixin SystemScheduleAiApiMixin on ApiClientBase {
  Stream<Map<String, dynamic>> streamAppConfig() {
    late StreamController<Map<String, dynamic>> controller;
    Timer? timer;
    controller = StreamController<Map<String, dynamic>>.broadcast(
      onListen: () async {
        controller.add(await fetchAppConfig());
        timer = Timer.periodic(const Duration(seconds: 60), (_) async {
          controller.add(await fetchAppConfig());
        });
      },
      onCancel: () => timer?.cancel(),
    );
    return controller.stream;
  }

  Future<Map<String, dynamic>> aiAdminQuery({
    required String question,
    required Map<String, bool> scope,
    String mode = 'general',
    int limit = 50,
    String editId = '',
    String trainingId = '',
  }) async {
    try {
      final user = currentSessionUser;
      final response = await http.post(
        buildUri('/ai_admin_query'),
        headers: authHeaders,
        body: jsonEncode({
          'question': question,
          'mode': mode,
          'scope': scope,
          'limit': limit,
          'editId': editId,
          'trainingId': trainingId,
          'requester': {
            'uid': user?['uid'] ?? user?['id'],
            'role': user?['role'],
            'email': user?['email'],
          },
        }),
      );
      if (response.statusCode == 200) {
        final data = jsonDecode(response.body) as Map<String, dynamic>;
        final answer = data['answer']?.toString() ?? '';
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
      return {'success': false, 'error': 'فشل الطلب (${response.statusCode})'};
    } catch (e) {
      logApiError("AI_ADMIN", e.toString());
      return {'success': false, 'error': 'تعذر الاتصال بالسيرفر.'};
    }
  }

  Future<Map<String, dynamic>> getAiHistoryStats() async {
    try {
      final List<AiQueryHistory> history = await getAiQueryHistory();
      final Map<String, int> modeCount = {};
      for (var query in history) {
        modeCount[query.mode] = (modeCount[query.mode] ?? 0) + 1;
      }
      return {
        'total': history.length,
        'byMode': modeCount,
        'oldest': history.isEmpty ? null : history.last.timestamp.toIso8601String(),
        'newest': history.isEmpty ? null : history.first.timestamp.toIso8601String(),
      };
    } catch (e) {
      logApiError("AI_HISTORY_STATS", e.toString());
      return {'total': 0};
    }
  }
  // ===========================================================================
  // Schedule (الجداول والمواعيد)
  // ===========================================================================

  Stream<List<dynamic>> streamSchedule({required String traineeId}) =>
      createSmartStream(
        fetcher: () => fetchSchedule(traineeId),
        cacheKey: 'CACHE_SCHEDULE_$traineeId',
      );

  Future<List<dynamic>> fetchSchedule(String id) async {
    try {
      final response = await http.get(
        buildUri('/schedule', {'traineeId': id}),
        headers: authHeaders,
      );
      if (response.statusCode == 200) {
        return List<dynamic>.from(json.decode(response.body));
      }
      logApiError("FETCH_SCHEDULE", "Status: ${response.statusCode}");
      return [];
    } catch (e) {
      logApiError("FETCH_SCHEDULE", e.toString());
      return [];
    }
  }

  Future<bool> addScheduleEvent(Map<String, dynamic> data) async {
    try {
      final payload = Map<String, dynamic>.from(data);
      if (payload['startTime'] != null && payload['startTime'] is DateTime) {
        payload['startTime'] = (payload['startTime'] as DateTime).toIso8601String();
      }
      if (payload['endTime'] != null && payload['endTime'] is DateTime) {
        payload['endTime'] = (payload['endTime'] as DateTime).toIso8601String();
      }
      final response = await http.post(
        buildUri('/schedule'),
        headers: authHeaders,
        body: json.encode(payload),
      );
      if (response.statusCode != 200) logApiError("ADD_SCHEDULE", response.body);
      return response.statusCode == 200;
    } catch (e) {
      logApiError("ADD_SCHEDULE", e.toString());
      return false;
    }
  }

  Future<List<dynamic>> fetchDailySchedule({String? date, bool forceRefresh = false}) async {
    final user = currentSessionUser;
    final targetDate = date ?? DateTime.now().toIso8601String().split('T')[0];
    return fetchWithCache(
      cacheKey: 'CACHE_SCHEDULE_$targetDate',
      forceRefresh: forceRefresh,
      fetcher: () async {
        final qParams = {
          'date': targetDate,
          'role': user?['role'] ?? 'trainee',
          'level': (user?['level'] ?? '1').toString(),
          'affiliation': user?['affiliation'] ?? '',
          'uid': user?['uid'] ?? user?['id'] ?? '',
        };
        final uri = buildUri('/daily_schedule', qParams);
        final response = await http.get(uri, headers: authHeaders).timeout(const Duration(seconds: 10));
        if (response.statusCode == 200) return List<dynamic>.from(json.decode(response.body));
        return [];
      },
    );
  }

  Future<bool> addDailyScheduleItem(Map<String, dynamic> data) async {
    try {
      final response = await http.post(
        buildUri('/daily_schedule'),
        headers: authHeaders,
        body: json.encode(withRequester(data)),
      );
      if (response.statusCode == 200) {
        await invalidateCacheKey('CACHE_SCHEDULE_${data['date']}');
        return true;
      }
      return false;
    } catch (e) {
      return false;
    }
  }

  Future<bool> deleteDailyScheduleItem(String id, String date) async {
    try {
      final response = await http.delete(buildUri('/daily_schedule/$id'), headers: authHeaders);
      if (response.statusCode == 200) {
        await invalidateCacheKey('CACHE_SCHEDULE_$date');
        return true;
      }
      return false;
    } catch (e) {
      return false;
    }
  }

  Future<bool> updateDailyScheduleItem(String id, Map<String, dynamic> data) async {
    try {
      final response = await http.put(
        buildUri('/daily_schedule/$id'),
        headers: authHeaders,
        body: json.encode(withRequester(data)),
      );
      if (response.statusCode == 200) {
        await invalidateCacheKey('CACHE_SCHEDULE_${data['date']}');
        return true;
      }
      return false;
    } catch (e) {
      return false;
    }
  }

  // ===========================================================================
  // Field Services (الخدمات الميدانية: نظافة + رباط)
  // ===========================================================================

  Future<List<Map<String, dynamic>>> fetchDutiesSchedule({String? date, String? weekStart}) async {
    try {
      final user = currentSessionUser;
      final qParams = <String, dynamic>{
        if (date != null) 'date': date,
        if (weekStart != null) 'weekStart': weekStart,
        'role': (user?['role'] ?? '').toString(),
        'userName': (user?['displayName'] ?? '').toString(),
      };
      final uri = buildUri('/field_services/duties', qParams);
      final res = await http.get(uri, headers: authHeaders);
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
        buildUri('/field_services/duties'),
        headers: authHeaders,
        body: json.encode(withRequester(data)),
      );
      return res.statusCode == 200;
    } catch (e) {
      return false;
    }
  }

  Future<List<Map<String, dynamic>>> fetchGuardsSchedule({String? date}) async {
    try {
      final user = currentSessionUser;
      final qParams = <String, dynamic>{
        if (date != null) 'date': date,
        'role': (user?['role'] ?? '').toString(),
        'userName': (user?['displayName'] ?? '').toString(),
      };
      final uri = buildUri('/field_services/guards', qParams);
      final res = await http.get(uri, headers: authHeaders);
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
        buildUri('/field_services/guards'),
        headers: authHeaders,
        body: json.encode(withRequester(data)),
      );
      return res.statusCode == 200;
    } catch (e) {
      return false;
    }
  }

  // ===========================================================================
  // App Config & Org Nodes (إعدادات التطبيق وهيكل المؤسسة)
  // ===========================================================================

  Future<List<dynamic>> fetchOrgNodes() async {
    try {
      final res = await http.get(buildUri('/org_nodes'), headers: authHeaders);
      if (res.statusCode == 200) {
        return List<dynamic>.from(json.decode(res.body));
      }
      logApiError("FETCH_ORG", "Status: ${res.statusCode}");
      return [];
    } catch (e) {
      logApiError("FETCH_ORG", e.toString());
      return [];
    }
  }

  Future<bool> addOrgNode(Map<String, dynamic> data) async {
    try {
      final response = await http.post(
        buildUri('/org_nodes'),
        headers: authHeaders,
        body: json.encode(data),
      );
      if (response.statusCode != 200) logApiError("ADD_ORG", response.body);
      return response.statusCode == 200;
    } catch (e) {
      logApiError("ADD_ORG", e.toString());
      return false;
    }
  }

  Future<bool> updateOrgNode(String id, Map<String, dynamic> data) async {
    try {
      final response = await http.put(
        buildUri('/org_nodes/$id'),
        headers: authHeaders,
        body: json.encode(data),
      );
      if (response.statusCode != 200) logApiError("UPDATE_ORG", response.body);
      return response.statusCode == 200;
    } catch (e) {
      logApiError("UPDATE_ORG", e.toString());
      return false;
    }
  }

  Future<bool> deleteOrgNode(String id) async {
    try {
      final response = await http.delete(buildUri('/org_nodes/$id'), headers: authHeaders);
      if (response.statusCode != 200) logApiError("DELETE_ORG", response.body);
      return response.statusCode == 200;
    } catch (e) {
      logApiError("DELETE_ORG", e.toString());
      return false;
    }
  }

  Future<Map<String, dynamic>> fetchAppConfig() async {
    try {
      final response = await http.get(buildUri('/app_config'), headers: authHeaders);
      if (response.statusCode == 200) {
        return Map<String, dynamic>.from(json.decode(response.body));
      }
      return getDefaultAppConfig();
    } catch (e) {
      logApiError("FETCH_CONFIG", e.toString());
      return getDefaultAppConfig();
    }
  }

  Future<bool> updateAppConfig(Map<String, dynamic> data) async {
    try {
      final response = await http.post(
        buildUri('/app_config'),
        headers: authHeaders,
        body: json.encode(data),
      );
      return response.statusCode == 200;
    } catch (e) {
      logApiError("UPDATE_CONFIG", e.toString());
      return false;
    }
  }

  Map<String, dynamic> getDefaultAppConfig() {
    return {
      'isEnabled': true,
      'isMaintenance': false,
      'secondsPerQuestion': 10,
      'questionCount': 10,
      'targetCategory': 'all',
      'enableCombo': true,
      'pointsPerQuestion': 100,
    };
  }

  // ===========================================================================
  // AI Query & Analysis (الذكاء الاصطناعي والتحليلات)
  // ===========================================================================

  Future<String> analyzeNotes(List<String> notes) async {
    try {
      final user = currentSessionUser;
      final response = await http.post(
        buildUri('/analyze_notes'),
        headers: authHeaders,
        body: json.encode({
          'notes': notes,
          'requester': {'email': user?['email']},
        }),
      );
      if (response.statusCode == 200) {
        final data = json.decode(response.body);
        return data['summary'] ?? 'لا يوجد رد من الذكاء الاصطناعي.';
      }
      return 'فشل التحليل (خطأ ${response.statusCode})';
    } catch (e) {
      logApiError("AI_ANALYZE", e.toString());
      return 'حدث خطأ في الاتصال بالسيرفر.';
    }
  }

  Future<Map<String, dynamic>> analyzeBulkNotes(
    Map<String, List<String>> traineesNotes,
  ) async {
    try {
      final user = currentSessionUser;
      final response = await http.post(
        buildUri('/analyze_bulk_notes'),
        headers: authHeaders,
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

  Future<Map<String, dynamic>> sendAiAdminQuery({
    required String question,
    required String mode,
    required Map<String, bool> scope,
  }) async {
    try {
      final user = currentSessionUser;
      final String uid = user?['uid'] ?? user?['id'] ?? '';
      final response = await http.post(
        buildUri('/ai_admin_query'),
        headers: authHeaders,
        body: json.encode({
          'question': question,
          'mode': mode,
          'scope': scope,
          'requester': {'uid': uid, 'role': user?['role'] ?? 'admin'},
        }),
      );
      if (response.statusCode == 200) {
        return json.decode(response.body);
      }
      throw Exception('فشل الطلب: ${response.body}');
    } catch (e) {
      logApiError("SEND_AI_ADMIN_QUERY", e.toString());
      throw Exception(e.toString());
    }
  }

  Future<Map<String, dynamic>> getAiGradingForText({
    required String questionText,
    required String traineeAnswer,
    required int maxPoints,
  }) async {
    if (traineeAnswer.trim().isEmpty) {
      throw Exception("لا يمكن للذكاء الاصطناعي تقييم سؤال لم يكتب المتدرب إجابة عليه!");
    }
    final user = currentSessionUser;
    final response = await http.post(
      buildUri('/admin/quizzes/ai-grade-text'),
      headers: authHeaders,
      body: json.encode({
        'questionText': questionText,
        'traineeAnswer': traineeAnswer,
        'maxPoints': maxPoints,
        'requester': {'uid': user?['uid'] ?? user?['id'] ?? '', 'role': user?['role'] ?? 'admin'},
      }),
    );
    if (response.statusCode == 200) {
      return json.decode(response.body);
    }
    throw Exception('فشل السيرفر في جلب التقييم الذكي');
  }

  // ===========================================================================
  // AI History (سجل استعلامات الذكاء الاصطناعي المحلي)
  // ===========================================================================

  static const String _aiHistoryKey = 'AI_QUERY_HISTORY';
  static const int _maxHistoryItems = 100;

  Future<bool> saveAiQueryToHistory(AiQueryHistory query) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final List<AiQueryHistory> history = await getAiQueryHistory();
      history.insert(0, query);
      if (history.length > _maxHistoryItems) {
        history.removeRange(_maxHistoryItems, history.length);
      }
      final jsonList = history.map((q) => q.toJson()).toList();
      await prefs.setString(_aiHistoryKey, json.encode(jsonList));
      return true;
    } catch (e) {
      logApiError("AI_HISTORY_SAVE", e.toString());
      return false;
    }
  }

  Future<List<AiQueryHistory>> getAiQueryHistory() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final String? data = prefs.getString(_aiHistoryKey);
      if (data == null || data.isEmpty) return [];
      final List<dynamic> jsonList = json.decode(data);
      return jsonList.map((j) => AiQueryHistory.fromJson(j)).toList();
    } catch (e) {
      logApiError("AI_HISTORY_GET", e.toString());
      return [];
    }
  }

  Future<List<AiQueryHistory>> searchAiQueryHistory(String keyword) async {
    try {
      final List<AiQueryHistory> all = await getAiQueryHistory();
      final lower = keyword.toLowerCase();
      return all.where((q) =>
          q.question.toLowerCase().contains(lower) ||
          q.answer.toLowerCase().contains(lower) ||
          q.getModeLabel().toLowerCase().contains(lower)).toList();
    } catch (e) {
      return [];
    }
  }

  Future<bool> deleteAiQueryFromHistory(String queryId) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final List<AiQueryHistory> history = await getAiQueryHistory();
      history.removeWhere((q) => q.id == queryId);
      final jsonList = history.map((q) => q.toJson()).toList();
      await prefs.setString(_aiHistoryKey, json.encode(jsonList));
      return true;
    } catch (e) {
      return false;
    }
  }

  Future<bool> clearAiQueryHistory() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.remove(_aiHistoryKey);
      return true;
    } catch (e) {
      return false;
    }
  }

  // ===========================================================================
  // System Errors (سجلات أخطاء النظام)
  // ===========================================================================

  Stream<List<dynamic>> streamSystemErrors() =>
      createSmartStream(fetcher: fetchSystemErrors, cacheKey: 'CACHE_ERRORS');

  Future<List<dynamic>> fetchSystemErrors() async {
    try {
      final response = await http.get(buildUri('/system_errors'), headers: authHeaders);
      if (response.statusCode == 200) {
        return List<dynamic>.from(json.decode(response.body));
      }
      return [];
    } catch (e) {
      return [];
    }
  }

  Future<void> deleteErrorLog(String id) async {
    try {
      await http.delete(buildUri('/system_errors/$id'), headers: authHeaders);
    } catch (_) {}
  }

  Future<void> deleteAllErrorLogs() async {
    try {
      final response = await http.delete(buildUri('/system_errors_all'), headers: authHeaders);
      if (response.statusCode != 200) {
        throw Exception('فشل في حذف السجلات: ${response.statusCode}');
      }
    } catch (e) {
      throw Exception('خطأ أثناء محاولة الحذف: $e');
    }
  }
}