import 'dart:convert';
import 'package:http/http.dart' as http;
import '../offline_outbox_service.dart';
import 'api_client_base.dart';

mixin TasksCompetitionsApiMixin on ApiClientBase {
  // ===========================================================================
  // Competitions (المسابقات والمشاركات)
  // ===========================================================================

  Stream<List<dynamic>> streamCompetitions() => createSmartStream(
        fetcher: fetchCompetitions,
        cacheKey: 'CACHE_COMPETITIONS',
      );

  Future<List<dynamic>> fetchCompetitions() async {
    try {
      final response = await http.get(
        buildUri('/competitions'),
        headers: authHeaders,
      );
      if (response.statusCode == 200) {
        return List<dynamic>.from(json.decode(response.body));
      }
      logApiError("FETCH_COMPETITIONS", "Status: ${response.statusCode}");
      return [];
    } catch (e) {
      logApiError("FETCH_COMPETITIONS", e.toString());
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
      final response = await http.post(
        buildUri('/competitions'),
        headers: authHeaders,
        body: json.encode(data),
      );
      if (response.statusCode != 200) {
        logApiError("ADD_COMPETITION", response.body);
      }
      return true;
    } catch (e) {
      logApiError("ADD_COMPETITION", e.toString());
      return false;
    }
  }

  Future<bool> updateCompetition(String id, Map<String, dynamic> data) async {
    try {
      final response = await http.put(
        buildUri('/competitions/$id'),
        headers: authHeaders,
        body: json.encode(data),
      );
      if (response.statusCode != 200) {
        logApiError("UPDATE_COMPETITION", response.body);
      }
      return true;
    } catch (e) {
      logApiError("UPDATE_COMPETITION", e.toString());
      return false;
    }
  }

  Future<bool> deleteCompetition(String id) async {
    try {
      final response = await http.delete(
        buildUri('/competitions/$id'),
        headers: authHeaders,
      );
      if (response.statusCode != 200) {
        logApiError("DELETE_COMPETITION", response.body);
      }
      return true;
    } catch (e) {
      logApiError("DELETE_COMPETITION", e.toString());
      return false;
    }
  }

  Stream<List<dynamic>> streamCompetitionEntries(String id) => createSmartStream(
        fetcher: () => fetchCompetitionEntries(id),
        cacheKey: 'CACHE_COMP_ENTRIES_$id',
      );

  Future<List<dynamic>> fetchCompetitionEntries(String id) async {
    try {
      final response = await http.get(
        buildUri('/competition_entries', {'competitionId': id}),
        headers: authHeaders,
      );
      if (response.statusCode == 200) {
        return List<dynamic>.from(json.decode(response.body));
      }
      logApiError("FETCH_COMP_ENTRIES", "Status: ${response.statusCode}");
      return [];
    } catch (e) {
      logApiError("FETCH_COMP_ENTRIES", e.toString());
      return [];
    }
  }

  Future<List<dynamic>> fetchCompetitionEntriesForTrainee(String traineeUid) async {
    try {
      final response = await http.get(
        buildUri('/competition_entries', {'traineeUid': traineeUid}),
        headers: authHeaders,
      );
      if (response.statusCode == 200) {
        return List<dynamic>.from(json.decode(response.body));
      }
      logApiError("FETCH_TRAINEE_COMP_ENTRIES", "Status: ${response.statusCode}");
      return [];
    } catch (e) {
      logApiError("FETCH_TRAINEE_COMP_ENTRIES", e.toString());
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
      final response = await http.post(
        buildUri('/competition_entries'),
        headers: authHeaders,
        body: json.encode(data),
      );
      if (response.statusCode != 200) {
        logApiError("ADD_COMP_ENTRY", response.body);
        return false;
      }

      await invalidateCompetitionEntriesCache(
        competitionId: data['competitionId']?.toString(),
        traineeUid: data['traineeUid']?.toString(),
      );
      return true;
    } catch (e) {
      logApiError("ADD_COMP_ENTRY", e.toString());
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

    final connectivity = await testServerConnectivity();
    if (connectivity['success'] == true) {
      return OfflineSubmitStatus.failed;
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

  Stream<List<dynamic>> streamTasks() => createSmartStream(
        fetcher: fetchTasks,
        cacheKey: 'CACHE_TASKS',
      );

  Future<List<dynamic>> fetchTasks() async {
    try {
      final response = await http.get(
        buildUri('/tasks'),
        headers: authHeaders,
      );
      if (response.statusCode == 200) {
        return List<dynamic>.from(json.decode(response.body));
      }
      logApiError("FETCH_TASKS", "Status: ${response.statusCode}");
      return [];
    } catch (e) {
      logApiError("FETCH_TASKS", e.toString());
      return [];
    }
  }

  Future<bool> addTask(Map<String, dynamic> data) async {
    try {
      final user = currentSessionUser;
      final requesterUid = user?['uid'] ?? user?['id'];
      final response = await http.post(
        buildUri('/tasks'),
        headers: authHeaders,
        body: json.encode({
          ...data,
          'requester': {
            'uid': requesterUid,
            'role': user?['role'] ?? '',
          },
          'createdByName': user?['displayName'] ?? user?['email'] ?? '',
        }),
      );
      if (response.statusCode != 200) {
        logApiError("ADD_TASK", response.body);
        return false;
      }
      await invalidateCacheKey('CACHE_TASKS');
      return true;
    } catch (e) {
      logApiError("ADD_TASK", e.toString());
      return false;
    }
  }

  Future<bool> updateTask(String id, Map<String, dynamic> data) async {
    try {
      final user = currentSessionUser;
      final requesterUid = user?['uid'] ?? user?['id'];
      final response = await http.put(
        buildUri('/tasks/$id'),
        headers: authHeaders,
        body: json.encode({
          ...data,
          'requester': {
            'uid': requesterUid,
            'role': user?['role'] ?? '',
          },
        }),
      );
      if (response.statusCode != 200) {
        logApiError("UPDATE_TASK", response.body);
        return false;
      }
      await invalidateCacheKey('CACHE_TASKS');
      return true;
    } catch (e) {
      logApiError("UPDATE_TASK", e.toString());
      return false;
    }
  }

  Future<bool> deleteTask(String id) async {
    try {
      final user = currentSessionUser;
      final requesterUid = user?['uid'] ?? user?['id'];
      final response = await http.delete(
        buildUri('/tasks/$id', {'requesterUid': requesterUid ?? ''}),
        headers: authHeaders,
      );
      if (response.statusCode != 200) {
        logApiError("DELETE_TASK", response.body);
        return false;
      }
      await invalidateCacheKey('CACHE_TASKS');
      return true;
    } catch (e) {
      logApiError("DELETE_TASK", e.toString());
      return false;
    }
  }

  Future<Map<String, dynamic>> fetchTasksOverview() async {
    try {
      final response = await http.get(
        buildUri('/tasks/overview'),
        headers: authHeaders,
      );
      if (response.statusCode == 200) {
        return Map<String, dynamic>.from(json.decode(response.body));
      }
      logApiError("FETCH_TASKS_OVERVIEW", "Status: ${response.statusCode}");
      return {};
    } catch (e) {
      logApiError("FETCH_TASKS_OVERVIEW", e.toString());
      return {};
    }
  }

  Stream<List<dynamic>> streamMyTasks(String uid) => createSmartStream(
        fetcher: () => fetchMyTasks(uid),
        cacheKey: 'CACHE_MY_TASKS_$uid',
        emitEmptyResults: true,
      );

  Future<List<dynamic>> fetchMyTasks(String uid) async {
    try {
      final response = await http.get(
        buildUri('/tasks/my-tasks/$uid'),
        headers: authHeaders,
      );
      if (response.statusCode == 200) {
        return List<dynamic>.from(json.decode(response.body));
      }
      logApiError("FETCH_MY_TASKS", "Status: ${response.statusCode}");
      return [];
    } catch (e) {
      logApiError("FETCH_MY_TASKS", e.toString());
      return [];
    }
  }

  Stream<List<dynamic>> streamTaskProgressForTask(String taskId) => createSmartStream(
        fetcher: () => fetchTaskProgressForTask(taskId),
        cacheKey: 'CACHE_TASK_PROGRESS_$taskId',
        emitEmptyResults: true,
      );

  Future<List<dynamic>> fetchTaskProgressForTask(String taskId) async {
    try {
      final response = await http.get(
        buildUri('/tasks/$taskId/progress'),
        headers: authHeaders,
      );
      if (response.statusCode == 200) {
        return List<dynamic>.from(json.decode(response.body));
      }
      logApiError("FETCH_TASK_PROGRESS", "Status: ${response.statusCode}");
      return [];
    } catch (e) {
      logApiError("FETCH_TASK_PROGRESS", e.toString());
      return [];
    }
  }

  Future<List<dynamic>> fetchUserTaskHistory(String uid) async {
    try {
      final response = await http.get(
        buildUri('/task_progress/user/$uid'),
        headers: authHeaders,
      );
      if (response.statusCode == 200) {
        return List<dynamic>.from(json.decode(response.body));
      }
      logApiError("FETCH_USER_TASK_HISTORY", "Status: ${response.statusCode}");
      return [];
    } catch (e) {
      logApiError("FETCH_USER_TASK_HISTORY", e.toString());
      return [];
    }
  }

  Future<List<dynamic>> fetchTaskProgressUpdates(String progressId) async {
    try {
      final response = await http.get(
        buildUri('/task_progress/$progressId/updates'),
        headers: authHeaders,
      );
      if (response.statusCode == 200) {
        return List<dynamic>.from(json.decode(response.body));
      }
      logApiError("FETCH_TASK_PROGRESS_UPDATES", "Status: ${response.statusCode}");
      return [];
    } catch (e) {
      logApiError("FETCH_TASK_PROGRESS_UPDATES", e.toString());
      return [];
    }
  }

  Future<bool> submitTaskProgressUpdate(Map<String, dynamic> data) async {
    try {
      final progressId = data['progressId'];
      final user = currentSessionUser;
      final requesterUid = user?['uid'] ?? user?['id'];
      final response = await http.post(
        buildUri('/task_progress/$progressId/update'),
        headers: authHeaders,
        body: json.encode({
          ...data,
          'requester': {'uid': requesterUid},
        }),
      );
      if (response.statusCode != 200) {
        logApiError("SUBMIT_TASK_PROGRESS", response.body);
        return false;
      }
      if (requesterUid != null) {
        await invalidateCacheKey('CACHE_MY_TASKS_$requesterUid');
      }
      return true;
    } catch (e) {
      logApiError("SUBMIT_TASK_PROGRESS", e.toString());
      return false;
    }
  }

  Future<OfflineSubmitStatus> submitTaskProgressUpdateWithOfflineFallback(
    Map<String, dynamic> data,
  ) async {
    final payload = Map<String, dynamic>.from(data);
    payload['clientMutationId'] ??= createClientMutationId('task_progress_update');

    final saved = await submitTaskProgressUpdate(payload);
    if (saved) {
      return OfflineSubmitStatus.synced;
    }

    final connectivity = await testServerConnectivity();
    if (connectivity['success'] == true) {
      return OfflineSubmitStatus.failed;
    }

    await OfflineOutboxService.instance.enqueue(
      type: OfflineMutationType.addTaskProgressUpdate,
      payload: payload,
    );
    return OfflineSubmitStatus.queued;
  }
}