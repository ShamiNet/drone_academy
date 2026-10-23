import 'package:cloud_firestore/cloud_firestore.dart';
import '../offline_outbox_service.dart';
import 'api_client_base.dart';

mixin TrainingsApiMixin on ApiClientBase {
  final FirebaseFirestore _firestore = FirebaseFirestore.instance;

  // جلب خطوات مسار تدريبي محدد
  Future<List<dynamic>> fetchSteps(String trainingId) async {
    try {
      final snapshot = await _firestore
          .collection('trainings')
          .doc(trainingId)
          .collection('steps')
          .orderBy('order')
          .get();

      return snapshot.docs.map((doc) {
        final data = Map<String, dynamic>.from(doc.data());
        data['id'] = doc.id;
        return data;
      }).toList();
    } catch (e) {
      logApiError("FETCH_STEPS_FIRESTORE", e.toString());
      return [];
    }
  }

  Stream<List<dynamic>> streamSteps(String tid) {
    return _firestore
        .collection('trainings')
        .doc(tid)
        .collection('steps')
        .orderBy('order')
        .snapshots()
        .map((snapshot) {
          return snapshot.docs.map((doc) {
            final data = Map<String, dynamic>.from(doc.data());
            data['id'] = doc.id;
            return data;
          }).toList();
        });
  }

  // إضافة تدريب جديد
  Future<String?> addTraining(Map<String, dynamic> data) async {
    try {
      final docRef = await _firestore.collection('trainings').add({
        ...data,
        'createdAt': FieldValue.serverTimestamp(),
        'updatedAt': FieldValue.serverTimestamp(),
      });
      await invalidateCacheKey('CACHE_TRAININGS');
      return docRef.id;
    } catch (e) {
      logApiError("ADD_TRAINING_FIRESTORE", e.toString());
      return null;
    }
  }

  // تحديث تدريب
  Future<bool> updateTraining(String id, Map<String, dynamic> data) async {
    try {
      await _firestore.collection('trainings').doc(id).set({
        ...data,
        'updatedAt': FieldValue.serverTimestamp(),
      }, SetOptions(merge: true));
      await invalidateCacheKey('CACHE_TRAININGS');
      return true;
    } catch (e) {
      logApiError("UPDATE_TRAINING_FIRESTORE", e.toString());
      return false;
    }
  }

  // إعادة ترتيب خطوات التدريب
  Future<bool> updateTrainingStepOrders(
    String trainingId,
    List<dynamic> steps,
  ) async {
    try {
      final batch = _firestore.batch();
      for (var s in steps) {
        final stepId = s['id']?.toString() ?? '';
        if (stepId.isNotEmpty) {
          final docRef = _firestore
              .collection('trainings')
              .doc(trainingId)
              .collection('steps')
              .doc(stepId);
          batch.update(docRef, {'order': s['order']});
        }
      }
      await batch.commit();
      await invalidateCacheKey('CACHE_STEPS_$trainingId');
      return true;
    } catch (e) {
      logApiError("REORDER_STEPS_FIRESTORE", e.toString());
      return false;
    }
  }

  // إضافة خطوة تدريب
  Future<bool> addTrainingStep(String tid, Map<String, dynamic> data) async {
    try {
      await _firestore.collection('trainings').doc(tid).collection('steps').add(
        {...data, 'createdAt': FieldValue.serverTimestamp()},
      );
      await invalidateCacheKey('CACHE_STEPS_$tid');
      return true;
    } catch (e) {
      logApiError("ADD_STEP_FIRESTORE", e.toString());
      return false;
    }
  }

  // تحديث خطوة تدريب
  Future<bool> updateTrainingStep(
    String tid,
    String sid,
    Map<String, dynamic> data,
  ) async {
    try {
      await _firestore
          .collection('trainings')
          .doc(tid)
          .collection('steps')
          .doc(sid)
          .set(data, SetOptions(merge: true));
      await invalidateCacheKey('CACHE_STEPS_$tid');
      return true;
    } catch (e) {
      logApiError("UPDATE_STEP_FIRESTORE", e.toString());
      return false;
    }
  }

  // حذف خطوة تدريب
  Future<bool> deleteTrainingStep(String tid, String sid) async {
    try {
      await _firestore
          .collection('trainings')
          .doc(tid)
          .collection('steps')
          .doc(sid)
          .delete();
      await invalidateCacheKey('CACHE_STEPS_$tid');
      return true;
    } catch (e) {
      logApiError("DELETE_STEP_FIRESTORE", e.toString());
      return false;
    }
  }

  // بث تقدم الخطوات للمتدرب
  Stream<List<dynamic>> streamStepProgress(String uid, String tid) {
    return _firestore
        .collection('step_progress')
        .where('userId', isEqualTo: uid)
        .where('trainingId', isEqualTo: tid)
        .snapshots()
        .map((snapshot) {
          return snapshot.docs.map((doc) {
            final data = Map<String, dynamic>.from(doc.data());
            data['id'] = doc.id;
            return data;
          }).toList();
        });
  }

  Future<List<dynamic>> fetchStepProgress(String uid, String tid) async {
    try {
      final snapshot = await _firestore
          .collection('step_progress')
          .where('userId', isEqualTo: uid)
          .where('trainingId', isEqualTo: tid)
          .get();

      return snapshot.docs.map((doc) {
        final data = Map<String, dynamic>.from(doc.data());
        data['id'] = doc.id;
        return data;
      }).toList();
    } catch (e) {
      logApiError("FETCH_STEP_PROGRESS_FIRESTORE", e.toString());
      return [];
    }
  }

  // الملاحظات اليومية
  Future<List<dynamic>> fetchDailyNotes({String? traineeUid}) async {
    try {
      Query query = _firestore.collection('daily_notes');
      if (traineeUid != null && traineeUid.isNotEmpty) {
        query = query.where('traineeUid', isEqualTo: traineeUid);
      }
      final snapshot = await query.get();
      return snapshot.docs.map((doc) {
        final data = Map<String, dynamic>.from(doc.data() as Map);
        data['id'] = doc.id;
        return data;
      }).toList();
    } catch (e) {
      logApiError("FETCH_DAILY_NOTES_FIRESTORE", e.toString());
      return [];
    }
  }

  // إضافة نتيجة تقييم مباشرة
  Future<bool> addResult(Map<String, dynamic> data) async {
    try {
      final docId =
          data['id']?.toString() ?? data['clientMutationId']?.toString();
      final docRef = (docId != null && docId.isNotEmpty)
          ? _firestore.collection('results').doc(docId)
          : _firestore.collection('results').doc();

      await docRef.set({
        ...data,
        'createdAt': FieldValue.serverTimestamp(),
      }, SetOptions(merge: true));
      return true;
    } catch (e) {
      logApiError("ADD_RESULT_FIRESTORE", e.toString());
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
      await _firestore.collection('daily_notes').add({
        ...payload,
        'createdAt': FieldValue.serverTimestamp(),
      });
      return true;
    } catch (e) {
      logApiError("ADD_DAILY_NOTE_FIRESTORE", e.toString());
      return false;
    }
  }

  // جلب كافة المناهج والتدريبات
  Future<List<dynamic>> getTrainings({bool forceRefresh = false}) async {
    return fetchWithCache(
      cacheKey: 'CACHE_TRAININGS',
      forceRefresh: forceRefresh,
      fetcher: () async {
        try {
          final snapshot = await _firestore
              .collection('trainings')
              .orderBy('order')
              .get();

          return snapshot.docs.map((doc) {
            final data = Map<String, dynamic>.from(doc.data());
            data['id'] = doc.id;
            return data;
          }).toList();
        } catch (e) {
          logApiError("GET_TRAININGS_FIRESTORE", e.toString());
          return [];
        }
      },
    );
  }

  // بث قائمة التدريبات الحية
  Stream<List<dynamic>> streamTrainings() {
    return _firestore.collection('trainings').orderBy('order').snapshots().map((
      snapshot,
    ) {
      return snapshot.docs.map((doc) {
        final data = Map<String, dynamic>.from(doc.data());
        data['id'] = doc.id;
        return data;
      }).toList();
    });
  }

  // حذف تدريب
  Future<bool> deleteTraining(String id) async {
    try {
      await _firestore.collection('trainings').doc(id).delete();
      await invalidateCacheKey('CACHE_TRAININGS');
      return true;
    } catch (e) {
      logApiError("DELETE_TRAINING_FIRESTORE", e.toString());
      return false;
    }
  }

  // تحديث ترتيب مسارات التدريب
  Future<bool> updateTrainingOrders(List<dynamic> trainings) async {
    try {
      final batch = _firestore.batch();
      for (var t in trainings) {
        final tid = t['id']?.toString() ?? '';
        if (tid.isNotEmpty) {
          final docRef = _firestore.collection('trainings').doc(tid);
          batch.update(docRef, {'order': t['order']});
        }
      }
      await batch.commit();
      await invalidateCacheKey('CACHE_TRAININGS');
      return true;
    } catch (e) {
      logApiError("REORDER_TRAININGS_FIRESTORE", e.toString());
      return false;
    }
  }

  Future<List<dynamic>> getTrainingSteps(String trainingId) async {
    return fetchSteps(trainingId);
  }

  // تعيين تقدم خطوة تدريبية
  Future<bool> setStepProgress(
    String uid,
    String tid,
    String sid,
    bool completed,
  ) async {
    try {
      final query = await _firestore
          .collection('step_progress')
          .where('userId', isEqualTo: uid)
          .where('trainingId', isEqualTo: tid)
          .where('stepId', isEqualTo: sid)
          .get();

      if (completed) {
        if (query.docs.isEmpty) {
          await _firestore.collection('step_progress').add({
            'userId': uid,
            'trainingId': tid,
            'stepId': sid,
            'completedAt': FieldValue.serverTimestamp(),
          });
        }
      } else {
        for (var doc in query.docs) {
          await doc.reference.delete();
        }
      }
      await invalidateCacheKey('CACHE_STEP_${uid}_$tid');
      return true;
    } catch (e) {
      logApiError("SET_STEP_PROGRESS_FIRESTORE", e.toString());
      return false;
    }
  }

  // جلب نتائج التقييم للمتدرب
  Future<List<dynamic>> getResults({String? traineeUid}) async {
    try {
      Query query = _firestore.collection('results');
      if (traineeUid != null && traineeUid.isNotEmpty) {
        query = query.where('traineeUid', isEqualTo: traineeUid);
      }
      final snapshot = await query.get();
      return snapshot.docs.map((doc) {
        final data = Map<String, dynamic>.from(doc.data() as Map);
        data['id'] = doc.id;
        return data;
      }).toList();
    } catch (e) {
      logApiError("GET_RESULTS_FIRESTORE", e.toString());
      return [];
    }
  }

  Future<OfflineSubmitStatus> submitResultWithOfflineFallback(
    Map<String, dynamic> data,
  ) async {
    final payload = Map<String, dynamic>.from(data);
    payload['clientMutationId'] ??= createClientMutationId('result');
    if (await addResult(payload)) return OfflineSubmitStatus.synced;

    await OfflineOutboxService.instance.enqueue(
      type: OfflineMutationType.addResult,
      payload: payload,
    );
    return OfflineSubmitStatus.queued;
  }

  Future<List<dynamic>> getDailyNotes({String? traineeUid}) async {
    return fetchDailyNotes(traineeUid: traineeUid);
  }

  Future<OfflineSubmitStatus> submitDailyNoteWithOfflineFallback(
    Map<String, dynamic> data,
  ) async {
    final payload = Map<String, dynamic>.from(data);
    payload['clientMutationId'] ??= createClientMutationId('daily_note');
    if (payload['date'] != null) {
      payload['date'] = normalizeDateValue(payload['date']);
    }
    if (await addDailyNote(payload)) return OfflineSubmitStatus.synced;

    await OfflineOutboxService.instance.enqueue(
      type: OfflineMutationType.addDailyNote,
      payload: payload,
    );
    return OfflineSubmitStatus.queued;
  }

  Future<bool> deleteDailyNote(String id, {String? traineeUid}) async {
    try {
      await _firestore.collection('daily_notes').doc(id).delete();
      return true;
    } catch (e) {
      logApiError("DELETE_DAILY_NOTE_FIRESTORE", e.toString());
      return false;
    }
  }
}
