import 'dart:convert';
import 'package:http/http.dart' as http;
import '../offline_outbox_service.dart';
import 'api_client_base.dart';

mixin TrainingsApiMixin on ApiClientBase {
  Future<List<dynamic>> fetchSteps(String trainingId) async {
    try {
      final response = await http
          .get(Uri.parse('$baseUrl/trainings/$trainingId/steps'), headers: authHeaders)
          .timeout(const Duration(seconds: 10));
      if (response.statusCode == 200) {
        return jsonDecode(response.body) as List<dynamic>;
      }
      return [];
    } catch (_) {
      return [];
    }
  }

  Stream<List<dynamic>> streamSteps(String tid) => createSmartStream(
        fetcher: () => fetchSteps(tid),
        cacheKey: 'CACHE_STEPS_$tid',
        emitEmptyResults: true,
      );

  Future<String?> addTraining(Map<String, dynamic> data) async {
    try {
      final response = await http.post(
        Uri.parse('$baseUrl/trainings'),
        headers: authHeaders,
        body: jsonEncode(data),
      );
      if (response.statusCode == 200) {
        await invalidateCacheKey('CACHE_TRAININGS');
        return jsonDecode(response.body)['id'];
      }
      return null;
    } catch (_) {
      return null;
    }
  }

  Future<bool> updateTraining(String id, Map<String, dynamic> data) async {
    try {
      final response = await http.put(
        Uri.parse('$baseUrl/trainings/$id'),
        headers: authHeaders,
        body: jsonEncode(data),
      );
      if (response.statusCode == 200) {
        await invalidateCacheKey('CACHE_TRAININGS');
      }
      return response.statusCode == 200;
    } catch (_) {
      return false;
    }
  }

  Future<bool> updateTrainingStepOrders(String trainingId, List<dynamic> steps) async {
    try {
      final payload = {
        'steps': steps.map((s) => {'id': s['id'], 'order': s['order']}).toList(),
      };
      final response = await http.post(
        Uri.parse('$baseUrl/trainings/$trainingId/steps/reorder'),
        headers: authHeaders,
        body: jsonEncode(payload),
      );
      if (response.statusCode == 200) {
        await invalidateCacheKey('CACHE_STEPS_$trainingId');
        return true;
      }
      return false;
    } catch (_) {
      return false;
    }
  }

  Future<bool> addTrainingStep(String tid, Map<String, dynamic> data) async {
    try {
      final response = await http.post(
        Uri.parse('$baseUrl/trainings/$tid/steps'),
        headers: authHeaders,
        body: jsonEncode(data),
      );
      if (response.statusCode == 200) {
        await invalidateCacheKey('CACHE_STEPS_$tid');
        return true;
      }
      return false;
    } catch (_) {
      return false;
    }
  }

  Future<bool> updateTrainingStep(String tid, String sid, Map<String, dynamic> data) async {
    try {
      final response = await http.put(
        Uri.parse('$baseUrl/trainings/$tid/steps/$sid'),
        headers: authHeaders,
        body: jsonEncode(data),
      );
      if (response.statusCode == 200) {
        await invalidateCacheKey('CACHE_STEPS_$tid');
        return true;
      }
      return false;
    } catch (_) {
      return false;
    }
  }

  Future<bool> deleteTrainingStep(String tid, String sid) async {
    try {
      final response = await http.delete(
        Uri.parse('$baseUrl/trainings/$tid/steps/$sid'),
        headers: authHeaders,
      );
      if (response.statusCode == 200) {
        await invalidateCacheKey('CACHE_STEPS_$tid');
        return true;
      }
      return false;
    } catch (_) {
      return false;
    }
  }

  Stream<List<dynamic>> streamStepProgress(String uid, String tid) => createSmartStream(
        fetcher: () => fetchStepProgress(uid, tid),
        cacheKey: 'CACHE_STEP_${uid}_$tid',
      );

  Future<List<dynamic>> fetchStepProgress(String uid, String tid) async {
    try {
      final res = await http.get(
        Uri.parse('$baseUrl/step_progress?userId=$uid&trainingId=$tid'),
        headers: authHeaders,
      );
      if (res.statusCode == 200) {
        return jsonDecode(res.body) as List<dynamic>;
      }
      return [];
    } catch (_) {
      return [];
    }
  }

  Future<List<dynamic>> fetchDailyNotes({String? traineeUid}) async {
    try {
      String url = '$baseUrl/daily_notes';
      if (traineeUid != null && traineeUid.isNotEmpty) {
        url += '?traineeUid=$traineeUid';
      }
      final response = await http.get(Uri.parse(url), headers: authHeaders);
      if (response.statusCode == 200) {
        return jsonDecode(response.body) as List<dynamic>;
      }
      return [];
    } catch (_) {
      return [];
    }
  }
  // إضافة نتيجة مباشرة
  Future<bool> addResult(Map<String, dynamic> data) async {
    try {
      final response = await http
          .post(
            Uri.parse('$baseUrl/results'),
            headers: authHeaders,
            body: jsonEncode(data),
          )
          .timeout(const Duration(seconds: 12));
      return response.statusCode == 200 || response.statusCode == 201;
    } catch (_) {
      return false;
    }
  }

  // إضافة ملاحظة يومية مباشرة
  Future<bool> addDailyNote(Map<String, dynamic> data) async {
    try {
      final payload = Map<String, dynamic>.from(data);
      if (payload['date'] != null && payload['date'] is DateTime) {
        payload['date'] = (payload['date'] as DateTime).toIso8601String();
      }
      final response = await http
          .post(
            Uri.parse('$baseUrl/daily_notes'),
            headers: authHeaders,
            body: jsonEncode(payload),
          )
          .timeout(const Duration(seconds: 12));
      return response.statusCode == 200 || response.statusCode == 201;
    } catch (_) {
      return false;
    }
  }
  // جلب كافة البرامج التدريبية
  Future<List<dynamic>> getTrainings({bool forceRefresh = false}) async {
    try {
      final response = await http
          .get(Uri.parse('$baseUrl/trainings'), headers: authHeaders)
          .timeout(const Duration(seconds: 12));
      if (response.statusCode == 200) {
        return jsonDecode(response.body) as List<dynamic>;
      }
      return [];
    } catch (_) {
      return [];
    }
  }

  // حذف تدريب
  Future<bool> deleteTraining(String id) async {
    try {
      final response = await http
          .delete(Uri.parse('$baseUrl/trainings/$id'), headers: authHeaders)
          .timeout(const Duration(seconds: 10));
      return response.statusCode == 200;
    } catch (_) {
      return false;
    }
  }

  // تحديث ترتيب مسارات التدريب
  Future<bool> updateTrainingOrders(List<dynamic> trainings) async {
    try {
      final response = await http
          .post(
            Uri.parse('$baseUrl/trainings/reorder'),
            headers: authHeaders,
            body: jsonEncode({'trainings': trainings}),
          )
          .timeout(const Duration(seconds: 12));
      return response.statusCode == 200;
    } catch (_) {
      return false;
    }
  }

  // جلب خطوات مسار تدريبي محدد
  Future<List<dynamic>> getTrainingSteps(String trainingId) async {
    try {
      final response = await http
          .get(Uri.parse('$baseUrl/trainings/$trainingId/steps'), headers: authHeaders)
          .timeout(const Duration(seconds: 10));
      if (response.statusCode == 200) {
        return jsonDecode(response.body) as List<dynamic>;
      }
      return [];
    } catch (_) {
      return [];
    }
  }

  // تعيين تقدم خطوة تدريبية بالتوقيع الدقيق المطابق للمشروع
  Future<bool> setStepProgress(String uid, String tid, String sid, bool completed) async {
    try {
      final uri = buildUri('/step_progress');
      final body = jsonEncode({
        'userId': uid,
        'trainingId': tid,
        'stepId': sid,
      });
      final response = await (completed
              ? http.post(uri, headers: authHeaders, body: body)
              : http.delete(uri, headers: authHeaders, body: body))
          .timeout(const Duration(seconds: 10));
      if (response.statusCode == 200) {
        await invalidateCacheKey('CACHE_STEP_${uid}_$tid');
      }
      return response.statusCode == 200;
    } catch (_) {
      return false;
    }
  }

  // جلب نتائج التدريب والاختبارات
  Future<List<dynamic>> getResults({String? traineeUid}) async {
    try {
      String url = '$baseUrl/results';
      if (traineeUid != null && traineeUid.isNotEmpty) {
        url += '?traineeUid=$traineeUid';
      }
      final response = await http
          .get(Uri.parse(url), headers: authHeaders)
          .timeout(const Duration(seconds: 12));
      if (response.statusCode == 200) {
        return jsonDecode(response.body) as List<dynamic>;
      }
      return [];
    } catch (_) {
      return [];
    }
  }

  // حفظ نتيجة تدريب مع دعم وضع عدم الاتصال ونوع OfflineSubmitStatus
  Future<OfflineSubmitStatus> submitResultWithOfflineFallback(Map<String, dynamic> data) async {
    final payload = Map<String, dynamic>.from(data);
    payload['clientMutationId'] ??= createClientMutationId('result');
    if (await addResult(payload)) return OfflineSubmitStatus.synced;
    if ((await testServerConnectivity())['success'] == true) {
      return OfflineSubmitStatus.failed;
    }
    await OfflineOutboxService.instance.enqueue(
      type: OfflineMutationType.addResult,
      payload: payload,
    );
    return OfflineSubmitStatus.queued;
  }

  // جلب الملاحظات اليومية
  Future<List<dynamic>> getDailyNotes({String? traineeUid}) async {
    try {
      String url = '$baseUrl/daily_notes';
      if (traineeUid != null && traineeUid.isNotEmpty) {
        url += '?traineeUid=$traineeUid';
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

  // حفظ ملاحظة يومية مع دعم أوفلاين ونوع OfflineSubmitStatus
  Future<OfflineSubmitStatus> submitDailyNoteWithOfflineFallback(Map<String, dynamic> data) async {
    final payload = Map<String, dynamic>.from(data);
    payload['clientMutationId'] ??= createClientMutationId('daily_note');
    if (payload['date'] != null) {
      payload['date'] = normalizeDateValue(payload['date']);
    }
    if (await addDailyNote(payload)) return OfflineSubmitStatus.synced;
    if ((await testServerConnectivity())['success'] == true) {
      return OfflineSubmitStatus.failed;
    }
    await OfflineOutboxService.instance.enqueue(
      type: OfflineMutationType.addDailyNote,
      payload: payload,
    );
    return OfflineSubmitStatus.queued;
  }

  // حذف ملاحظة يومية
  Future<bool> deleteDailyNote(String id, {String? traineeUid}) async {
    try {
      final response = await http
          .delete(Uri.parse('$baseUrl/daily_notes/$id'), headers: authHeaders)
          .timeout(const Duration(seconds: 10));
      return response.statusCode == 200;
    } catch (_) {
      return false;
    }
  }
}
