import 'dart:async';
import 'dart:convert';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:drone_academy/models/ai_query_history.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'api_client_base.dart';

mixin SystemScheduleAiApiMixin on ApiClientBase {
  FirebaseFirestore get _firestore => firestore;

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
          rethrow;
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

  Future<Map<String, dynamic>> _executeAi({
    required String question,
    required String mode,
    Map<String, bool> scope = const {},
    int limit = 50,
    String editId = '',
    String trainingId = '',
    int? maxPoints,
    int credential = 0,
  }) async {
    if (question.trim().isEmpty) throw StateError('اكتب السؤال أولًا.');
    final response = await invokeAcademyAi({
      'question': question.trim(),
      'mode': mode,
      'scope': scope,
      'limit': limit,
      'editId': editId,
      'trainingId': trainingId,
      'maxPoints': ?maxPoints,
      'credential': credential,
    });
    final uid = response['sessionUid']?.toString();
    if (uid != null && uid.isNotEmpty) {
      final key = 'ACADEMY_AI_HISTORY_V2_$uid';
      final history = await _readAiHistory(key);
      history.insert(
        0,
        AiQueryHistory(
          id: DateTime.now().microsecondsSinceEpoch.toString(),
          question: question,
          answer: response['answer'].toString(),
          mode: mode,
          scope: Map.of(scope),
          timestamp: DateTime.now(),
          userName: currentSessionUser?['displayName']?.toString() ?? 'المالك',
          dataLimit: limit,
        ),
      );
      try {
        await (await SharedPreferences.getInstance()).setString(
          key,
          jsonEncode(
            history.take(_maxHistoryItems).map((e) => e.toJson()).toList(),
          ),
        );
      } catch (_) {
        /* A local history failure must not discard a valid response. */
      }
    }
    return response;
  }

  Future<String> analyzeNotes(List<String> notes) async {
    if (notes.isEmpty) return 'لا توجد ملاحظات لتحليلها.';
    final result = await _executeAi(
      question:
          'لخص الملاحظات التعليمية التالية، وحدد التقدم ونقاط التحسين دون اختلاق معلومات:\n${jsonEncode(notes)}',
      mode: 'notes',
    );
    return result['answer'] as String;
  }

  Future<Map<String, dynamic>> analyzeBulkNotes(
    Map<String, List<String>> notes,
  ) async {
    if (notes.isEmpty) return {};
    return _executeAi(
      question:
          'حلل هذه الملاحظات حسب المتدرب مع توضيح حدود البيانات:\n${jsonEncode(notes)}',
      mode: 'bulk_notes',
    );
  }

  Future<Map<String, dynamic>> sendAiAdminQuery({
    required String question,
    required String mode,
    required Map<String, bool> scope,
  }) => _executeAi(question: question, mode: mode, scope: scope);
  Future<Map<String, dynamic>> getAiGradingForText({
    required String questionText,
    required String traineeAnswer,
    required int maxPoints,
  }) => _executeAi(
    question: jsonEncode({'question': questionText, 'answer': traineeAnswer}),
    mode: 'grade',
    maxPoints: maxPoints,
  );
  Future<Map<String, dynamic>> aiAdminQuery({
    required String question,
    required Map<String, bool> scope,
    String mode = 'general',
    int limit = 50,
    String editId = '',
    String trainingId = '',
    int credential = 0,
  }) => _executeAi(
    question: question,
    mode: mode,
    scope: scope,
    limit: limit,
    editId: editId,
    trainingId: trainingId,
    credential: credential,
  );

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

  String? get _aiHistoryKey {
    final uid = currentSessionUser?['uid'] ?? currentSessionUser?['id'];
    return uid is String && uid.isNotEmpty
        ? 'ACADEMY_AI_HISTORY_V2_$uid'
        : null;
  }

  static const int _maxHistoryItems = 50;

  Future<List<AiQueryHistory>> _readAiHistory(String key) async {
    try {
      final raw = (await SharedPreferences.getInstance()).getString(key);
      if (raw == null) return [];
      final data = jsonDecode(raw) as List;
      return data
          .take(_maxHistoryItems)
          .map((e) => AiQueryHistory.fromJson(Map<String, dynamic>.from(e)))
          .toList();
    } catch (_) {
      return [];
    }
  }

  Future<bool> saveAiQueryToHistory(AiQueryHistory query) async {
    final key = _aiHistoryKey;
    if (key == null) return false;
    try {
      final history = await _readAiHistory(key);
      history.insert(0, query);
      return await (await SharedPreferences.getInstance()).setString(
        key,
        jsonEncode(
          history.take(_maxHistoryItems).map((e) => e.toJson()).toList(),
        ),
      );
    } catch (_) {
      return false;
    }
  }

  Future<List<AiQueryHistory>> getAiQueryHistory() async {
    final key = _aiHistoryKey;
    return key == null ? [] : _readAiHistory(key);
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
      final key = _aiHistoryKey;
      if (key == null) return false;
      final prefs = await SharedPreferences.getInstance();
      final List<AiQueryHistory> history = await _readAiHistory(key);
      history.removeWhere((q) => q.id == queryId);
      final jsonList = history.map((q) => q.toJson()).toList();
      await prefs.setString(key, json.encode(jsonList));
      return true;
    } catch (e) {
      return false;
    }
  }

  Future<bool> clearAiQueryHistory() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final key = _aiHistoryKey;
      if (key == null) return false;
      await prefs.remove(key);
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
      rethrow;
    }
  }

  Future<void> deleteErrorLog(String id) async {
    await _firestore.collection('system_errors').doc(id).delete();
  }

  Future<void> deleteAllErrorLogs() async {
    try {
      final page = _firestore
          .collection('system_errors')
          .orderBy(FieldPath.documentId)
          .limit(100);
      String? lastId;
      while (true) {
        final query = lastId == null ? page : page.startAfter([lastId]);
        final snapshot = await query.get(
          const GetOptions(source: Source.server),
        );
        if (snapshot.docs.isEmpty) return;

        final batch = _firestore.batch();
        for (final doc in snapshot.docs) {
          batch.delete(doc.reference);
        }
        await batch.commit();
        lastId = snapshot.docs.last.id;
        if (snapshot.docs.length < 100) return;
      }
    } catch (e) {
      throw Exception('خطأ أثناء حذف السجلات: $e');
    }
  }
}
