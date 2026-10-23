import 'package:cloud_firestore/cloud_firestore.dart';
import '../offline_outbox_service.dart';
import 'api_client_base.dart';

mixin TasksCompetitionsApiMixin on ApiClientBase {
  final FirebaseFirestore _firestore = FirebaseFirestore.instance;

  // ===========================================================================
  // Competitions (المسابقات والمشاركات)
  // ===========================================================================

  Stream<List<dynamic>> streamCompetitions() {
    return _firestore.collection('competitions').snapshots().map((snapshot) {
      return snapshot.docs.map((doc) {
        final data = Map<String, dynamic>.from(doc.data());
        data['id'] = doc.id;
        return data;
      }).toList();
    });
  }

  Future<List<dynamic>> fetchCompetitions() async {
    try {
      final snapshot = await _firestore.collection('competitions').get();
      return snapshot.docs.map((doc) {
        final data = Map<String, dynamic>.from(doc.data());
        data['id'] = doc.id;
        return data;
      }).toList();
    } catch (e) {
      logApiError("FETCH_COMPETITIONS_FIRESTORE", e.toString());
      return [];
    }
  }

  Future<List<dynamic>> getCompetitions({bool forceRefresh = false}) {
    return fetchWithCache(
      cacheKey: 'CACHE_COMPETITIONS_FUTURE',
      fetcher: fetchCompetitions,
      forceRefresh: forceRefresh,
    );
  }

  Future<bool> addCompetition(Map<String, dynamic> data) async {
    try {
      final payload = Map<String, dynamic>.from(data);
      payload.remove('requester');
      payload['createdAt'] = FieldValue.serverTimestamp();
      payload['updatedAt'] = FieldValue.serverTimestamp();

      await _firestore.collection('competitions').add(payload);
      await invalidateCacheKey('CACHE_COMPETITIONS');
      await invalidateCacheKey('CACHE_COMPETITIONS_FUTURE');
      return true;
    } catch (e) {
      logApiError("ADD_COMPETITION_FIRESTORE", e.toString());
      return false;
    }
  }

  Future<bool> updateCompetition(String id, Map<String, dynamic> data) async {
    try {
      final payload = Map<String, dynamic>.from(data);
      payload.remove('requester');
      payload['updatedAt'] = FieldValue.serverTimestamp();

      await _firestore
          .collection('competitions')
          .doc(id)
          .set(payload, SetOptions(merge: true));

      await invalidateCacheKey('CACHE_COMPETITIONS');
      await invalidateCacheKey('CACHE_COMPETITIONS_FUTURE');
      return true;
    } catch (e) {
      logApiError("UPDATE_COMPETITION_FIRESTORE", e.toString());
      return false;
    }
  }

  Future<bool> deleteCompetition(String id) async {
    try {
      await _firestore.collection('competitions').doc(id).delete();
      await invalidateCacheKey('CACHE_COMPETITIONS');
      await invalidateCacheKey('CACHE_COMPETITIONS_FUTURE');
      return true;
    } catch (e) {
      logApiError("DELETE_COMPETITION_FIRESTORE", e.toString());
      return false;
    }
  }

  Stream<List<dynamic>> streamCompetitionEntries(String id) {
    return _firestore
        .collection('competition_entries')
        .where('competitionId', isEqualTo: id)
        .snapshots()
        .map((snapshot) {
          return snapshot.docs.map((doc) {
            final data = Map<String, dynamic>.from(doc.data());
            data['id'] = doc.id;
            return data;
          }).toList();
        });
  }

  Future<List<dynamic>> fetchCompetitionEntries(String id) async {
    try {
      final snapshot = await _firestore
          .collection('competition_entries')
          .where('competitionId', isEqualTo: id)
          .get();

      return snapshot.docs.map((doc) {
        final data = Map<String, dynamic>.from(doc.data());
        data['id'] = doc.id;
        return data;
      }).toList();
    } catch (e) {
      logApiError("FETCH_COMP_ENTRIES_FIRESTORE", e.toString());
      return [];
    }
  }

  Future<List<dynamic>> fetchCompetitionEntriesForTrainee(
    String traineeUid,
  ) async {
    try {
      final snapshot = await _firestore
          .collection('competition_entries')
          .where('traineeUid', isEqualTo: traineeUid)
          .get();

      return snapshot.docs.map((doc) {
        final data = Map<String, dynamic>.from(doc.data());
        data['id'] = doc.id;
        return data;
      }).toList();
    } catch (e) {
      logApiError("FETCH_TRAINEE_COMP_ENTRIES_FIRESTORE", e.toString());
      return [];
    }
  }

  Future<List<dynamic>> getCompetitionEntriesForTrainee({
    required String traineeUid,
    bool forceRefresh = false,
  }) {
    return fetchWithCache(
      cacheKey: 'CACHE_COMP_ENTRIES_TRAINEE_$traineeUid',
      fetcher: () => fetchCompetitionEntriesForTrainee(traineeUid),
      forceRefresh: forceRefresh,
    );
  }

  Future<bool> addCompetitionEntry(Map<String, dynamic> data) async {
    try {
      final payload = Map<String, dynamic>.from(data);
      payload.remove('requester');
      payload['createdAt'] = FieldValue.serverTimestamp();

      final docId =
          payload['id']?.toString() ?? payload['clientMutationId']?.toString();
      final docRef = (docId != null && docId.isNotEmpty)
          ? _firestore.collection('competition_entries').doc(docId)
          : _firestore.collection('competition_entries').doc();

      await docRef.set(payload, SetOptions(merge: true));

      await invalidateCompetitionEntriesCache(
        competitionId: data['competitionId']?.toString(),
        traineeUid: data['traineeUid']?.toString(),
      );
      return true;
    } catch (e) {
      logApiError("ADD_COMP_ENTRY_FIRESTORE", e.toString());
      return false;
    }
  }

  Future<OfflineSubmitStatus> submitCompetitionEntryWithOfflineFallback(
    Map<String, dynamic> data,
  ) async {
    final payload = Map<String, dynamic>.from(data);
    payload['clientMutationId'] ??= createClientMutationId('competition_entry');

    final saved = await addCompetitionEntry(payload);
    if (saved) {
      return OfflineSubmitStatus.synced;
    }

    await OfflineOutboxService.instance.enqueue(
      type: OfflineMutationType.addCompetitionEntry,
      payload: payload,
    );
    return OfflineSubmitStatus.queued;
  }

  // ===========================================================================
  // Tasks (الواجبات والمهام اليومية)
  // ===========================================================================

  Stream<List<dynamic>> streamTasks() {
    return _firestore.collection('tasks').snapshots().map((snapshot) {
      return snapshot.docs.map((doc) {
        final data = Map<String, dynamic>.from(doc.data());
        data['id'] = doc.id;
        return data;
      }).toList();
    });
  }

  Future<List<dynamic>> fetchTasks() async {
    try {
      final snapshot = await _firestore.collection('tasks').get();
      return snapshot.docs.map((doc) {
        final data = Map<String, dynamic>.from(doc.data());
        data['id'] = doc.id;
        return data;
      }).toList();
    } catch (e) {
      logApiError("FETCH_TASKS_FIRESTORE", e.toString());
      return [];
    }
  }

  Future<bool> addTask(Map<String, dynamic> data) async {
    try {
      final user = currentSessionUser;
      final requesterUid = user?['uid'] ?? user?['id'];
      final payload = Map<String, dynamic>.from(data);
      payload['createdBy'] = requesterUid;
      payload['createdByName'] = user?['displayName'] ?? user?['email'] ?? '';
      payload['createdAt'] = FieldValue.serverTimestamp();
      payload['updatedAt'] = FieldValue.serverTimestamp();

      await _firestore.collection('tasks').add(payload);
      await invalidateCacheKey('CACHE_TASKS');
      return true;
    } catch (e) {
      logApiError("ADD_TASK_FIRESTORE", e.toString());
      return false;
    }
  }

  Future<bool> updateTask(String id, Map<String, dynamic> data) async {
    try {
      final payload = Map<String, dynamic>.from(data);
      payload['updatedAt'] = FieldValue.serverTimestamp();

      await _firestore
          .collection('tasks')
          .doc(id)
          .set(payload, SetOptions(merge: true));

      await invalidateCacheKey('CACHE_TASKS');
      return true;
    } catch (e) {
      logApiError("UPDATE_TASK_FIRESTORE", e.toString());
      return false;
    }
  }

  Future<bool> deleteTask(String id) async {
    try {
      await _firestore.collection('tasks').doc(id).delete();
      await invalidateCacheKey('CACHE_TASKS');
      return true;
    } catch (e) {
      logApiError("DELETE_TASK_FIRESTORE", e.toString());
      return false;
    }
  }

  Future<Map<String, dynamic>> fetchTasksOverview() async {
    try {
      final tasksSnap = await _firestore.collection('tasks').get();
      final progressSnap = await _firestore.collection('task_progress').get();

      final totalTasks = tasksSnap.docs.length;
      final activeTasks = tasksSnap.docs
          .where((d) => d.data()['isActive'] == true)
          .length;

      final completedProgress = progressSnap.docs
          .where((d) => d.data()['status'] == 'completed')
          .length;
      final inProgressCount = progressSnap.docs
          .where((d) => d.data()['status'] == 'in_progress')
          .length;

      return {
        'totalTasks': totalTasks,
        'activeTasks': activeTasks,
        'completedSubmissions': completedProgress,
        'inProgressSubmissions': inProgressCount,
      };
    } catch (e) {
      logApiError("FETCH_TASKS_OVERVIEW_FIRESTORE", e.toString());
      return {};
    }
  }

  Stream<List<dynamic>> streamMyTasks(String uid) {
    return _firestore
        .collection('tasks')
        .where('isActive', isEqualTo: true)
        .snapshots()
        .map((snapshot) {
          return snapshot.docs.map((doc) {
            final data = Map<String, dynamic>.from(doc.data());
            data['id'] = doc.id;
            return data;
          }).toList();
        });
  }

  Future<List<dynamic>> fetchMyTasks(String uid) async {
    try {
      final snapshot = await _firestore
          .collection('tasks')
          .where('isActive', isEqualTo: true)
          .get();

      return snapshot.docs.map((doc) {
        final data = Map<String, dynamic>.from(doc.data());
        data['id'] = doc.id;
        return data;
      }).toList();
    } catch (e) {
      logApiError("FETCH_MY_TASKS_FIRESTORE", e.toString());
      return [];
    }
  }

  Stream<List<dynamic>> streamTaskProgressForTask(String taskId) {
    return _firestore
        .collection('task_progress')
        .where('taskId', isEqualTo: taskId)
        .snapshots()
        .map((snapshot) {
          return snapshot.docs.map((doc) {
            final data = Map<String, dynamic>.from(doc.data());
            data['id'] = doc.id;
            return data;
          }).toList();
        });
  }

  Future<List<dynamic>> fetchTaskProgressForTask(String taskId) async {
    try {
      final snapshot = await _firestore
          .collection('task_progress')
          .where('taskId', isEqualTo: taskId)
          .get();

      return snapshot.docs.map((doc) {
        final data = Map<String, dynamic>.from(doc.data());
        data['id'] = doc.id;
        return data;
      }).toList();
    } catch (e) {
      logApiError("FETCH_TASK_PROGRESS_FIRESTORE", e.toString());
      return [];
    }
  }

  Future<List<dynamic>> fetchUserTaskHistory(String uid) async {
    try {
      final snapshot = await _firestore
          .collection('task_progress')
          .where('userId', isEqualTo: uid)
          .get();

      return snapshot.docs.map((doc) {
        final data = Map<String, dynamic>.from(doc.data());
        data['id'] = doc.id;
        return data;
      }).toList();
    } catch (e) {
      logApiError("FETCH_USER_TASK_HISTORY_FIRESTORE", e.toString());
      return [];
    }
  }

  Future<List<dynamic>> fetchTaskProgressUpdates(String progressId) async {
    try {
      final snapshot = await _firestore
          .collection('task_progress')
          .doc(progressId)
          .collection('updates')
          .orderBy('timestamp', descending: true)
          .get();

      return snapshot.docs.map((doc) {
        final data = Map<String, dynamic>.from(doc.data());
        data['id'] = doc.id;
        return data;
      }).toList();
    } catch (e) {
      logApiError("FETCH_TASK_PROGRESS_UPDATES_FIRESTORE", e.toString());
      return [];
    }
  }

  Future<bool> submitTaskProgressUpdate(Map<String, dynamic> data) async {
    try {
      final progressId = data['progressId']?.toString();
      final user = currentSessionUser;
      final requesterUid = user?['uid'] ?? user?['id'];

      final updatePayload = {
        'lastUpdateAt': FieldValue.serverTimestamp(),
        'status': data['status'] ?? 'in_progress',
        'percent': data['percent'] ?? 0,
        'notes': data['notes'] ?? '',
      };

      if (progressId != null && progressId.isNotEmpty) {
        await _firestore
            .collection('task_progress')
            .doc(progressId)
            .set(updatePayload, SetOptions(merge: true));

        await _firestore
            .collection('task_progress')
            .doc(progressId)
            .collection('updates')
            .add({
              ...data,
              'timestamp': FieldValue.serverTimestamp(),
              'updatedBy': requesterUid,
            });
      }

      if (requesterUid != null) {
        await invalidateCacheKey('CACHE_MY_TASKS_$requesterUid');
      }
      return true;
    } catch (e) {
      logApiError("SUBMIT_TASK_PROGRESS_FIRESTORE", e.toString());
      return false;
    }
  }

  Future<OfflineSubmitStatus> submitTaskProgressUpdateWithOfflineFallback(
    Map<String, dynamic> data,
  ) async {
    final payload = Map<String, dynamic>.from(data);
    payload['clientMutationId'] ??= createClientMutationId(
      'task_progress_update',
    );

    final saved = await submitTaskProgressUpdate(payload);
    if (saved) {
      return OfflineSubmitStatus.synced;
    }

    await OfflineOutboxService.instance.enqueue(
      type: OfflineMutationType.addTaskProgressUpdate,
      payload: payload,
    );
    return OfflineSubmitStatus.queued;
  }
}
