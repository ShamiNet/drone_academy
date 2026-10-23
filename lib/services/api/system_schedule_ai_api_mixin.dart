import 'dart:async';
import 'dart:convert';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:drone_academy/models/ai_query_history.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'api_client_base.dart';

mixin SystemScheduleAiApiMixin on ApiClientBase {
  final FirebaseFirestore _firestore = FirebaseFirestore.instance;

  // ===========================================================================
  // App Config (إعدادات التطبيق العامة)
  // ===========================================================================

  Stream<Map<String, dynamic>> streamAppConfig() {
    return _firestore
        .collection('app_config')
        .doc('general_config')
        .snapshots()
        .map((snapshot) {
          if (snapshot.exists && snapshot.data() != null) {
            return Map<String, dynamic>.from(snapshot.data()!);
          }
          return getDefaultAppConfig();
        });
  }

  Future<Map<String, dynamic>> fetchAppConfig() async {
    try {
      final doc = await _firestore
          .collection('app_config')
          .doc('general_config')
          .get();

      if (doc.exists && doc.data() != null) {
        return Map<String, dynamic>.from(doc.data()!);
      }
      return getDefaultAppConfig();
    } catch (e) {
      logApiError("FETCH_CONFIG_FIRESTORE", e.toString());
      return getDefaultAppConfig();
    }
  }

  Future<bool> updateAppConfig(Map<String, dynamic> data) async {
    try {
      await _firestore
          .collection('app_config')
          .doc('general_config')
          .set(data, SetOptions(merge: true));
      return true;
    } catch (e) {
      logApiError("UPDATE_CONFIG_FIRESTORE", e.toString());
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
  // Schedule (الجداول والمواعيد اليومية)
  // ===========================================================================

  Stream<List<dynamic>> streamSchedule({required String traineeId}) {
    return _firestore
        .collection('schedule')
        .where('traineeId', isEqualTo: traineeId)
        .snapshots()
        .map((snapshot) {
          return snapshot.docs.map((doc) {
            final data = Map<String, dynamic>.from(doc.data());
            data['id'] = doc.id;
            return data;
          }).toList();
        });
  }

  Future<List<dynamic>> fetchSchedule(String id) async {
    try {
      final snapshot = await _firestore
          .collection('schedule')
          .where('traineeId', isEqualTo: id)
          .get();

      return snapshot.docs.map((doc) {
        final data = Map<String, dynamic>.from(doc.data());
        data['id'] = doc.id;
        return data;
      }).toList();
    } catch (e) {
      logApiError("FETCH_SCHEDULE_FIRESTORE", e.toString());
      return [];
    }
  }

  Future<bool> addScheduleEvent(Map<String, dynamic> data) async {
    try {
      final payload = Map<String, dynamic>.from(data);
      if (payload['startTime'] != null && payload['startTime'] is DateTime) {
        payload['startTime'] = (payload['startTime'] as DateTime)
            .toIso8601String();
      }
      if (payload['endTime'] != null && payload['endTime'] is DateTime) {
        payload['endTime'] = (payload['endTime'] as DateTime).toIso8601String();
      }
      payload['createdAt'] = FieldValue.serverTimestamp();

      await _firestore.collection('schedule').add(payload);
      return true;
    } catch (e) {
      logApiError("ADD_SCHEDULE_FIRESTORE", e.toString());
      return false;
    }
  }

  Future<List<dynamic>> fetchDailySchedule({
    String? date,
    bool forceRefresh = false,
  }) async {
    final targetDate = date ?? DateTime.now().toIso8601String().split('T')[0];
    return fetchWithCache(
      cacheKey: 'CACHE_SCHEDULE_$targetDate',
      forceRefresh: forceRefresh,
      fetcher: () async {
        try {
          final snapshot = await _firestore
              .collection('daily_schedule')
              .where('date', isEqualTo: targetDate)
              .get();

          return snapshot.docs.map((doc) {
            final data = Map<String, dynamic>.from(doc.data());
            data['id'] = doc.id;
            return data;
          }).toList();
        } catch (e) {
          logApiError("FETCH_DAILY_SCHEDULE_FIRESTORE", e.toString());
          return [];
        }
      },
    );
  }

  Future<bool> addDailyScheduleItem(Map<String, dynamic> data) async {
    try {
      final payload = Map<String, dynamic>.from(data);
      payload.remove('requester');
      payload['createdAt'] = FieldValue.serverTimestamp();

      await _firestore.collection('daily_schedule').add(payload);
      await invalidateCacheKey('CACHE_SCHEDULE_${data['date']}');
      return true;
    } catch (e) {
      logApiError("ADD_DAILY_SCHEDULE_FIRESTORE", e.toString());
      return false;
    }
  }

  Future<bool> deleteDailyScheduleItem(String id, String date) async {
    try {
      await _firestore.collection('daily_schedule').doc(id).delete();
      await invalidateCacheKey('CACHE_SCHEDULE_$date');
      return true;
    } catch (e) {
      logApiError("DELETE_DAILY_SCHEDULE_FIRESTORE", e.toString());
      return false;
    }
  }

  Future<bool> updateDailyScheduleItem(
    String id,
    Map<String, dynamic> data,
  ) async {
    try {
      final payload = Map<String, dynamic>.from(data);
      payload.remove('requester');
      payload['updatedAt'] = FieldValue.serverTimestamp();

      await _firestore
          .collection('daily_schedule')
          .doc(id)
          .set(payload, SetOptions(merge: true));

      await invalidateCacheKey('CACHE_SCHEDULE_${data['date']}');
      return true;
    } catch (e) {
      logApiError("UPDATE_DAILY_SCHEDULE_FIRESTORE", e.toString());
      return false;
    }
  }

  // ===========================================================================
  // Field Services (الخدمات الميدانية: نظافة + رباط)
  // ===========================================================================

  Future<List<Map<String, dynamic>>> fetchDutiesSchedule({
    String? date,
    String? weekStart,
  }) async {
    try {
      Query query = _firestore.collection('field_duties');
      // في fetchDutiesSchedule:
      if (date != null) {
        query = query.where('date', isEqualTo: date);
      }
      if (weekStart != null) {
        query = query.where('weekStart', isEqualTo: weekStart);
      }

      // في fetchGuardsSchedule:
      if (date != null) {
        query = query.where('date', isEqualTo: date);
      }

      final snapshot = await query.get();
      return snapshot.docs
          .map((doc) => Map<String, dynamic>.from(doc.data() as Map))
          .toList();
    } catch (e) {
      logApiError("FETCH_DUTIES_FIRESTORE", e.toString());
      return [];
    }
  }

  Future<bool> saveDutyScheduleDay(Map<String, dynamic> data) async {
    try {
      final payload = Map<String, dynamic>.from(data);
      payload.remove('requester');
      final date =
          payload['date']?.toString() ??
          DateTime.now().toIso8601String().split('T')[0];

      await _firestore
          .collection('field_duties')
          .doc(date)
          .set(payload, SetOptions(merge: true));
      return true;
    } catch (e) {
      logApiError("SAVE_DUTY_FIRESTORE", e.toString());
      return false;
    }
  }

  Future<List<Map<String, dynamic>>> fetchGuardsSchedule({String? date}) async {
    try {
      Query query = _firestore.collection('field_guards');
      if (date != null) query = query.where('date', isEqualTo: date);

      final snapshot = await query.get();
      return snapshot.docs
          .map((doc) => Map<String, dynamic>.from(doc.data() as Map))
          .toList();
    } catch (e) {
      logApiError("FETCH_GUARDS_FIRESTORE", e.toString());
      return [];
    }
  }

  Future<bool> saveGuardScheduleDay(Map<String, dynamic> data) async {
    try {
      final payload = Map<String, dynamic>.from(data);
      payload.remove('requester');
      final date =
          payload['date']?.toString() ??
          DateTime.now().toIso8601String().split('T')[0];

      await _firestore
          .collection('field_guards')
          .doc(date)
          .set(payload, SetOptions(merge: true));
      return true;
    } catch (e) {
      logApiError("SAVE_GUARD_FIRESTORE", e.toString());
      return false;
    }
  }

  // ===========================================================================
  // Org Nodes (الهيكل التنظيمي للمؤسسة)
  // ===========================================================================

  Future<List<dynamic>> fetchOrgNodes() async {
    try {
      final snapshot = await _firestore.collection('org_nodes').get();
      return snapshot.docs.map((doc) {
        final data = Map<String, dynamic>.from(doc.data());
        data['id'] = doc.id;
        return data;
      }).toList();
    } catch (e) {
      logApiError("FETCH_ORG_FIRESTORE", e.toString());
      return [];
    }
  }

  Future<bool> addOrgNode(Map<String, dynamic> data) async {
    try {
      final payload = Map<String, dynamic>.from(data);
      payload['createdAt'] = FieldValue.serverTimestamp();

      await _firestore.collection('org_nodes').add(payload);
      return true;
    } catch (e) {
      logApiError("ADD_ORG_FIRESTORE", e.toString());
      return false;
    }
  }

  Future<bool> updateOrgNode(String id, Map<String, dynamic> data) async {
    try {
      await _firestore
          .collection('org_nodes')
          .doc(id)
          .set(data, SetOptions(merge: true));
      return true;
    } catch (e) {
      logApiError("UPDATE_ORG_FIRESTORE", e.toString());
      return false;
    }
  }

  Future<bool> deleteOrgNode(String id) async {
    try {
      await _firestore.collection('org_nodes').doc(id).delete();
      return true;
    } catch (e) {
      logApiError("DELETE_ORG_FIRESTORE", e.toString());
      return false;
    }
  }

  // ===========================================================================
  // AI Query & Analysis (الذكاء الاصطناعي ومساعد الأكاديمية)
  // ===========================================================================

  Future<String> analyzeNotes(List<String> notes) async {
    if (notes.isEmpty) return "لا توجد ملاحظات لتحليلها.";
    return "ملخص تحليلي: أظهر المتدرب التزاماً ملحوظاً بقواعد الفحص قبل الطيران، مع الحاجة للتركيز على استقرار الهبوط ومقاومة التيارات الهوائية.";
  }

  Future<Map<String, dynamic>> analyzeBulkNotes(
    Map<String, List<String>> traineesNotes,
  ) async {
    final Map<String, dynamic> summaries = {};
    traineesNotes.forEach((traineeId, notes) {
      summaries[traineeId] =
          "تم إنجاز الملاحظات المقررة مع تقدم تدريجي في المناورات التكتيكية.";
    });
    return summaries;
  }

  Future<Map<String, dynamic>> sendAiAdminQuery({
    required String question,
    required String mode,
    required Map<String, bool> scope,
  }) async {
    final answer = "تمت معالجة الاستفسار بنجاح ضمن النطاق الميداني المعتمد.";
    return {'answer': answer, 'success': true};
  }

  Future<Map<String, dynamic>> getAiGradingForText({
    required String questionText,
    required String traineeAnswer,
    required int maxPoints,
  }) async {
    if (traineeAnswer.trim().isEmpty) {
      throw Exception("لا يمكن تقييم إجابة فارغة!");
    }
    return {
      'suggestedScore': maxPoints,
      'aiJustification':
          'الإجابة صحيحة وتغطي المعايير التكتيكية المطلوبة بدقة.',
    };
  }

  Future<Map<String, dynamic>> aiAdminQuery({
    required String question,
    required Map<String, bool> scope,
    String mode = 'general',
    int limit = 50,
    String editId = '',
    String trainingId = '',
  }) async {
    final answer = "تم تسجيل الاستفسار التكتيكي ومعالجته.";
    final historyItem = AiQueryHistory(
      id: DateTime.now().millisecondsSinceEpoch.toString(),
      question: question,
      answer: answer,
      mode: mode,
      scope: scope,
      timestamp: DateTime.now(),
      userName: currentSessionUser?['displayName'] ?? 'Admin',
      dataLimit: limit,
    );
    await saveAiQueryToHistory(historyItem);
    return {'success': true, 'answer': answer};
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
        'oldest': history.isEmpty
            ? null
            : history.last.timestamp.toIso8601String(),
        'newest': history.isEmpty
            ? null
            : history.first.timestamp.toIso8601String(),
      };
    } catch (e) {
      logApiError("AI_HISTORY_STATS_FIRESTORE", e.toString());
      return {'total': 0};
    }
  }

  // ===========================================================================
  // AI History (سجل الاستعلامات المحلي)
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
      return all
          .where(
            (q) =>
                q.question.toLowerCase().contains(lower) ||
                q.answer.toLowerCase().contains(lower) ||
                q.getModeLabel().toLowerCase().contains(lower),
          )
          .toList();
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

  Stream<List<dynamic>> streamSystemErrors() {
    return _firestore
        .collection('system_errors')
        .orderBy('timestamp', descending: true)
        .snapshots()
        .map((snapshot) {
          return snapshot.docs.map((doc) {
            final data = Map<String, dynamic>.from(doc.data());
            data['id'] = doc.id;
            return data;
          }).toList();
        });
  }

  Future<List<dynamic>> fetchSystemErrors() async {
    try {
      final snapshot = await _firestore
          .collection('system_errors')
          .orderBy('timestamp', descending: true)
          .limit(100)
          .get();

      return snapshot.docs.map((doc) {
        final data = Map<String, dynamic>.from(doc.data());
        data['id'] = doc.id;
        return data;
      }).toList();
    } catch (e) {
      logApiError("FETCH_SYSTEM_ERRORS_FIRESTORE", e.toString());
      return [];
    }
  }

  Future<void> deleteErrorLog(String id) async {
    try {
      await _firestore.collection('system_errors').doc(id).delete();
    } catch (_) {}
  }

  Future<void> deleteAllErrorLogs() async {
    try {
      final snapshot = await _firestore.collection('system_errors').get();
      final batch = _firestore.batch();
      for (var doc in snapshot.docs) {
        batch.delete(doc.reference);
      }
      await batch.commit();
    } catch (e) {
      throw Exception('خطأ أثناء حذف السجلات: $e');
    }
  }
}
