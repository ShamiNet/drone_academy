import '../../models/task_model.dart';
import 'dart:async';
import '../task_progress_update.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import '../offline_outbox_service.dart';
import 'api_client_base.dart';

mixin TasksCompetitionsApiMixin on ApiClientBase {
  FirebaseFirestore get _firestore => firestore;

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

  Future<List<dynamic>> fetchCompetitions({bool throwOnError = false}) async {
    try {
      final snapshot = await _firestore.collection('competitions').get();
      return snapshot.docs.map((doc) {
        final data = Map<String, dynamic>.from(doc.data());
        data['id'] = doc.id;
        return data;
      }).toList();
    } catch (e) {
      logApiError("FETCH_COMPETITIONS_FIRESTORE", e.toString());
      if (throwOnError) rethrow;
      return [];
    }
  }

  Future<List<dynamic>> getCompetitions({bool forceRefresh = false}) {
    return fetchWithCache(
      cacheKey: 'CACHE_COMPETITIONS_FUTURE',
      fetcher: () => fetchCompetitions(throwOnError: true),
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
    String traineeUid, {
    bool throwOnError = false,
  }) async {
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
      if (throwOnError) rethrow;
      return [];
    }
  }

  Future<List<dynamic>> getCompetitionEntriesForTrainee({
    required String traineeUid,
    bool forceRefresh = false,
  }) {
    return fetchWithCache(
      cacheKey: 'CACHE_COMP_ENTRIES_TRAINEE_$traineeUid',
      fetcher: () =>
          fetchCompetitionEntriesForTrainee(traineeUid, throwOnError: true),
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
      if (data.containsKey('startDate')) {
        payload['startAtMillis'] = TaskModel.fromMap({
          'startDate': data['startDate'],
        }).startDate?.millisecondsSinceEpoch;
      }
      payload['createdBy'] = requesterUid;
      payload['isActive'] ??= true;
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
      if (data.containsKey('startDate')) {
        payload['startAtMillis'] = TaskModel.fromMap({
          'startDate': data['startDate'],
        }).startDate?.millisecondsSinceEpoch;
      }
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

  List<dynamic> _joinMyTasks(
    String uid,
    List<Map<String, dynamic>> tasks,
    List<Map<String, dynamic>> progress,
  ) {
    final now = DateTime.now();
    final today = DateTime(
      now.year,
      now.month,
      now.day,
    ).toIso8601String().split('T').first;
    final role = currentSessionUser?['role'];
    return tasks
        .where((task) {
          if (task['assignMode'] == 'users') {
            return (task['assignUserIds'] as List? ?? []).contains(uid);
          }
          if (task['assignMode'] == 'role') return task['assignRole'] == role;
          return true;
        })
        .map((task) {
          final occurrence = task['recurrence'] == 'weekly' ? today : 'once';
          final matches = progress.where(
            (p) =>
                p['taskId'] == task['id'] &&
                (p['occurrenceKey'] ?? 'once') == occurrence,
          );
          return {
            ...task,
            'progress': matches.isNotEmpty
                ? matches.first
                : {
                    'id': '${uid}_${task['id']}_$occurrence',
                    'taskId': task['id'],
                    'userId': uid,
                    'type': task['type'],
                    'targetValue': task['targetValue'] ?? 0,
                    'unit': task['unit'] ?? '',
                    'occurrenceKey': occurrence,
                  },
          };
        })
        .toList();
  }

  Stream<List<dynamic>> streamMyTasks(String uid) {
    late StreamController<List<dynamic>> controller;
    StreamSubscription? tasksSub;
    StreamSubscription? progressSub;
    List<Map<String, dynamic>>? tasks;
    List<Map<String, dynamic>>? progress;
    void emit() {
      if (!controller.isClosed && tasks != null && progress != null) {
        controller.add(_joinMyTasks(uid, tasks!, progress!));
      }
    }

    controller = StreamController<List<dynamic>>(
      onListen: () {
        tasksSub = _firestore
            .collection('tasks')
            .where('isActive', isEqualTo: true)
            .snapshots()
            .listen((snapshot) {
              tasks = snapshot.docs
                  .map((d) => {...d.data(), 'id': d.id})
                  .toList();
              emit();
            }, onError: controller.addError);
        progressSub = _firestore
            .collection('task_progress')
            .where('userId', isEqualTo: uid)
            .snapshots()
            .listen((snapshot) {
              progress = snapshot.docs
                  .map((d) => {...d.data(), 'id': d.id})
                  .toList();
              emit();
            }, onError: controller.addError);
      },
      onCancel: () async {
        await tasksSub?.cancel();
        await progressSub?.cancel();
      },
    );
    return controller.stream;
  }

  Future<List<dynamic>> fetchMyTasks(String uid) async {
    final tasks = await _firestore
        .collection('tasks')
        .where('isActive', isEqualTo: true)
        .get();
    final progress = await _firestore
        .collection('task_progress')
        .where('userId', isEqualTo: uid)
        .get();
    return _joinMyTasks(
      uid,
      tasks.docs.map((d) => {...d.data(), 'id': d.id}).toList(),
      progress.docs.map((d) => {...d.data(), 'id': d.id}).toList(),
    );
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
      final parent = await _firestore
          .collection('task_progress')
          .doc(progressId)
          .get();
      if (!parent.exists) return [];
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
      final progressId = data['progressId']?.toString() ?? '';
      final user = currentSessionUser;
      final requesterUid = user?['uid'] ?? user?['id'];
      if (progressId.isEmpty || requesterUid == null) return false;
      final ref = _firestore.collection('task_progress').doc(progressId);
      final mutationId = data['clientMutationId']?.toString();
      final updateRef = ref.collection('updates').doc(mutationId);
      await _firestore.runTransaction((transaction) async {
        final snapshot = await transaction.get(ref);
        final progress = snapshot.data() ?? <String, dynamic>{};
        final taskId = (progress['taskId'] ?? data['taskId'])?.toString();
        if (taskId == null || taskId.isEmpty) {
          throw ArgumentError('Missing task');
        }
        final taskSnapshot = await transaction.get(
          _firestore.collection('tasks').doc(taskId),
        );
        final task = taskSnapshot.data();
        if (task == null) throw ArgumentError('Task not found');
        if (progress.isNotEmpty && progress['userId'] != requesterUid) {
          throw ArgumentError('Progress belongs to another user');
        }
        final assigned = task['assignMode'] == 'users'
            ? (task['assignUserIds'] as List? ?? []).contains(requesterUid)
            : task['assignMode'] == 'role'
            ? task['assignRole'] == (user?['role'])
            : true;
        if (!assigned) throw ArgumentError('Task is not assigned to this user');
        if (mutationId != null && (await transaction.get(updateRef)).exists) {
          return;
        }
        final fields = buildTaskProgressUpdate(
          task: task,
          progress: progress,
          input: data,
          now: DateTime.now(),
        );
        transaction.set(ref, {
          if (!snapshot.exists) ...{
            'taskId': taskId,
            'taskTitle': task['title'],
            'userId': requesterUid,
            'userName': user?['displayName'] ?? '',
            'userRole': user?['role'] ?? '',
            'type': task['type'],
            'targetValue': task['targetValue'] ?? 0,
            'unit': task['unit'] ?? '',
            'occurrenceKey': data['occurrenceKey'] ?? 'once',
          },
          ...fields,
        }, SetOptions(merge: true));
        transaction.set(updateRef, {
          ...data,
          'value': fields['currentValue'] ?? 0,
          'percent': fields['percent'],
          'status': fields['status'],
          'createdAt': FieldValue.serverTimestamp(),
          'timestamp': FieldValue.serverTimestamp(),
          'createdByUid': requesterUid,
          'updatedBy': requesterUid,
        });
      });
      await invalidateCacheKey('CACHE_MY_TASKS_$requesterUid');
      return true;
    } on TaskNotStarted {
      rethrow;
    } catch (e) {
      logApiError('SUBMIT_TASK_PROGRESS_FIRESTORE', e.toString());
      return false;
    }
  }

  Future<OfflineSubmitStatus> submitTaskProgressUpdateWithOfflineFallback(
    Map<String, dynamic> data,
  ) async {
    if ((data['progressId']?.toString() ?? '').isEmpty) {
      return OfflineSubmitStatus.failed;
    }
    final payload = Map<String, dynamic>.from(data);
    payload['clientMutationId'] ??= createClientMutationId(
      'task_progress_update',
    );

    bool saved;
    try {
      saved = await submitTaskProgressUpdate(payload);
    } on TaskNotStarted {
      return OfflineSubmitStatus.failed;
    }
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
