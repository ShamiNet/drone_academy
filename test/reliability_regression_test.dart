import 'package:firebase_auth/firebase_auth.dart';
import 'dart:convert';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:drone_academy/services/api_service.dart';
import 'package:drone_academy/services/firebase_json.dart';
import 'package:drone_academy/services/offline_outbox_service.dart';
import 'package:drone_academy/services/task_progress_update.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'support/firebase_fakes.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late TestAuth auth;
  late TestFirestore db;
  late ApiService api;
  late DateTime now;
  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    auth = TestAuth();
    db = TestFirestore();
    now = DateTime.utc(2026, 11, 4);
    api = ApiService.forTesting(auth: auth, firestore: db, now: () => now);
    ApiService.currentUser = null;
    await OfflineOutboxService.instance.clear();
  });
  tearDown(() async {
    ApiService.currentUser = null;
    await db.changes.close();
  });

  test(
    'logout signs out Firebase and removes session/cache but retains device preferences',
    () async {
      auth.currentUser = TestUser('u');
      ApiService.currentUser = {'uid': 'u'};
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString('cached_user_data', '{"uid":"u"}');
      await prefs.setString('CACHED_CURRENT_USER', '{"uid":"u"}');
      await prefs.setString('CACHE_ACADEMY_USERS_V1', '[]');
      await prefs.setString('app_language', 'ar');
      await api.logout();
      expect(auth.currentUser, isNull);
      expect(auth.signOutCalls, 1);
      expect(ApiService.currentUser, isNull);
      expect(prefs.getString('cached_user_data'), isNull);
      expect(prefs.getString('CACHED_CURRENT_USER'), isNull);
      expect(prefs.getString('CACHE_ACADEMY_USERS_V1'), isNull);
      expect(prefs.getString('app_language'), 'ar');
    },
  );
  test(
    'logout clears local access even when Firebase signout fails and reports the failure',
    () async {
      auth.signOutError = StateError('signout failed');
      ApiService.currentUser = {'uid': 'u'};
      await api.saveUserToPrefs({'uid': 'u'});
      await expectLater(api.logout(), throwsStateError);
      expect(ApiService.currentUser, isNull);
      expect(
        (await SharedPreferences.getInstance()).containsKey('cached_user_data'),
        isFalse,
      );
    },
  );
  test(
    'login persists nested Firestore timestamps and permits a fresh app to restore the account',
    () async {
      final stamp = Timestamp.fromDate(now);
      db.documents['academy_users/u'] = {
        'role': 'trainee',
        'createdAt': stamp,
        'nested': {
          'dates': [stamp],
        },
      };
      expect((await api.login('u@example.com', 'password'))['success'], isTrue);
      final stored = jsonDecode(
        (await SharedPreferences.getInstance()).getString('cached_user_data')!,
      );
      expect(stored['createdAt'], now.toIso8601String());
      expect(stored['nested']['dates'], [now.toIso8601String()]);
      final restarted = ApiService.forTesting(auth: auth, firestore: db);
      expect(await restarted.tryAutoLogin(), isTrue);
      expect(ApiService.currentUser?['uid'], 'u');
    },
  );
  test('cached owner without a Firebase session cannot auto login', () async {
    await api.saveUserToPrefs({'uid': 'old', 'role': 'owner'});
    expect(await api.tryAutoLogin(), isFalse);
    expect(ApiService.currentUser, isNull);
  });
  test(
    'auto login verifies server profile and refreshes cached role',
    () async {
      final user = TestUser('u');
      auth.currentUser = user;
      await api.saveUserToPrefs({'uid': 'old', 'role': 'owner'});
      db.documents['academy_users/u'] = {'role': 'trainee', 'isBlocked': false};
      expect(await api.tryAutoLogin(), isTrue);
      expect(user.refreshed, isTrue);
      expect(db.reads.last?.source, Source.server);
      expect(ApiService.currentUser?['role'], 'trainee');
      expect(ApiService.currentUser?['uid'], 'u');
    },
  );
  for (final state in ['blocked', 'deleted', 'unavailable', 'disabled']) {
    test(
      'auto login rejects $state accounts without falling back to cached permissions',
      () async {
        final user = TestUser('u');
        auth.currentUser = user;
        await api.saveUserToPrefs({'uid': 'u', 'role': 'owner'});
        if (state != 'deleted') {
          db.documents['academy_users/u'] = {
            'role': 'owner',
            'isBlocked': state == 'blocked',
          };
        }
        if (state == 'unavailable') db.error = StateError('offline');
        if (state == 'disabled') {
          user.tokenError = FirebaseAuthException(code: 'user-disabled');
        }
        if (state == 'unavailable') {
          await expectLater(
            api.tryAutoLogin(),
            throwsA(isA<SessionRestoreUnavailable>()),
          );
          expect(auth.currentUser?.uid, 'u');
          expect(ApiService.currentUser, isNull);
          expect(
            (await SharedPreferences.getInstance()).containsKey(
              'cached_user_data',
            ),
            isTrue,
          );
          return;
        }
        expect(await api.tryAutoLogin(), isFalse);
        expect(ApiService.currentUser, isNull);
        expect(auth.currentUser, isNull);
        expect(
          (await SharedPreferences.getInstance()).containsKey(
            'cached_user_data',
          ),
          isFalse,
        );
      },
    );
  }
  test(
    'cache keeps original expiry across restarts, refreshes when stale and stores empty responses',
    () async {
      var calls = 0;
      Future<List<dynamic>> fetch() async => [++calls];
      expect(await api.fetchWithCache(cacheKey: 'CACHE_TEST', fetcher: fetch), [
        1,
      ]);
      now = now.add(const Duration(minutes: 4));
      final restarted = ApiService.forTesting(
        auth: auth,
        firestore: db,
        now: () => now,
      );
      expect(
        await restarted.fetchWithCache(cacheKey: 'CACHE_TEST', fetcher: fetch),
        [1],
      );
      now = now.add(const Duration(minutes: 2));
      expect(
        await restarted.fetchWithCache(cacheKey: 'CACHE_TEST', fetcher: fetch),
        [2],
      );
      expect(
        await restarted.fetchWithCache(
          cacheKey: 'CACHE_TEST',
          fetcher: () async => [],
          forceRefresh: true,
        ),
        isEmpty,
      );
      expect(
        await restarted.fetchWithCache(cacheKey: 'CACHE_TEST', fetcher: fetch),
        isEmpty,
      );
      expect(calls, 2);
    },
  );
  test(
    'stale and legacy cache are offline fallback, never promoted to fresh',
    () async {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString('CACHE_TEST', '["old"]');
      expect(
        await api.fetchWithCache(
          cacheKey: 'CACHE_TEST',
          fetcher: () async => throw StateError('offline'),
        ),
        ['old'],
      );
      expect(
        await api.fetchWithCache(
          cacheKey: 'CACHE_TEST',
          fetcher: () async => ['new'],
        ),
        ['new'],
      );
      now = now.add(const Duration(minutes: 6));
      expect(
        await api.fetchWithCache(
          cacheKey: 'CACHE_TEST',
          fetcher: () async => throw StateError('offline'),
        ),
        ['new'],
      );
      expect(
        await api.fetchWithCache(
          cacheKey: 'CACHE_TEST',
          fetcher: () async => ['latest'],
        ),
        ['latest'],
      );
    },
  );
  test('smart streams refresh stale disk data immediately', () async {
    await (await SharedPreferences.getInstance()).setString(
      'CACHE_STREAM',
      '["old"]',
    );
    expect(
      await api
          .createSmartStream(
            cacheKey: 'CACHE_STREAM',
            fetcher: () async => ['new'],
          )
          .take(2)
          .toList(),
      [
        ['old'],
        ['new'],
      ],
    );
  });
  test('cache accepts Firestore values recursively', () async {
    final stamp = Timestamp.fromDate(now);
    await api.fetchWithCache(
      cacheKey: 'CACHE_DATE',
      fetcher: () async => [
        {'createdAt': stamp},
      ],
    );
    final raw = (await SharedPreferences.getInstance()).getString(
      'CACHE_DATE',
    )!;
    expect(jsonDecode(raw)['data'][0]['createdAt'], now.toIso8601String());
    expect(
      jsonDecode(FirebaseJson.encode({'date': now}))['date'],
      now.toIso8601String(),
    );
  });
  test(
    'concurrent enqueues and sync removals preserve every remaining mutation',
    () async {
      final outbox = OfflineOutboxService.instance;
      final original = await outbox.enqueue(
        type: OfflineMutationType.addResult,
        payload: {'n': -1},
      );
      final added = await Future.wait(
        List.generate(
          40,
          (i) => outbox.enqueue(
            type: OfflineMutationType.addResult,
            payload: {'n': i},
          ),
        ),
      );
      await Future.wait<void>([
        outbox.remove(original.id),
        for (final item in added.take(20))
          outbox.replace(item.copyWith(attemptCount: 1)),
        for (final item in added.skip(20)) outbox.remove(item.id),
        for (var i = 40; i < 60; i++)
          outbox
              .enqueue(
                type: OfflineMutationType.addDailyNote,
                payload: {'n': i},
              )
              .then((_) {}),
      ]);
      final pending = await outbox.getPendingMutations();
      expect(pending.length, 40);
      expect(pending.map((e) => e.payload['n']).toSet(), {
        ...List.generate(20, (i) => i),
        ...List.generate(20, (i) => i + 40),
      });
      expect(
        pending
            .where((e) => e.type == OfflineMutationType.addResult)
            .every((e) => e.attemptCount == 1),
        isTrue,
      );
    },
  );
  test(
    'outbox recovers after serialization failure and never resurrects a cleared mutation',
    () async {
      final outbox = OfflineOutboxService.instance;
      await expectLater(
        outbox.enqueue(
          type: OfflineMutationType.addResult,
          payload: {'bad': Object()},
        ),
        throwsA(isA<JsonUnsupportedObjectError>()),
      );
      final entry = await outbox.enqueue(
        type: OfflineMutationType.addResult,
        payload: {'date': now},
      );
      expect(entry.payload['date'], now.toIso8601String());
      await outbox.clear();
      await outbox.replace(entry.copyWith(attemptCount: 1));
      expect(await outbox.getPendingMutations(), isEmpty);
    },
  );
  test(
    'counter, checklist and boolean progress compute completion from actual values',
    () {
      Map<String, dynamic> compute(Json task, Json input) =>
          buildTaskProgressUpdate(
            task: task,
            progress: {},
            input: input,
            now: now,
          );
      expect(
        compute(
          {'type': 'counter', 'targetValue': 10},
          {'absoluteValue': 4, 'percent': 100},
        ),
        containsPair('percent', 40),
      );
      expect(
        compute(
          {'type': 'counter', 'targetValue': 10},
          {'absoluteValue': 10},
        )['status'],
        'completed',
      );
      final checked = compute(
        {
          'type': 'checklist',
          'checklistItems': [
            {'id': 'a'},
            {'id': 'b'},
          ],
        },
        {
          'checkedItemIds': ['a', 'a'],
        },
      );
      expect(checked['checkedItemIds'], ['a']);
      expect(checked['percent'], 50);
      expect(
        compute({'type': 'boolean'}, {'isDone': true})['status'],
        'completed',
      );
      expect(compute({'type': 'boolean'}, {'isDone': false})['percent'], 0);
      expect(
        () => compute(
          {'type': 'counter', 'targetValue': 10},
          {'absoluteValue': -1},
        ),
        throwsArgumentError,
      );
      expect(
        () => compute(
          {'type': 'checklist', 'checklistItems': []},
          {
            'checkedItemIds': ['unknown'],
          },
        ),
        throwsArgumentError,
      );
    },
  );
  test(
    'undoing completion clears completedAt and restores overdue status after deadline',
    () {
      final result = buildTaskProgressUpdate(
        task: {'type': 'boolean'},
        progress: {
          'completedAt': Timestamp.fromDate(now),
          'deadlineAt': Timestamp.fromDate(
            now.subtract(const Duration(hours: 1)),
          ),
        },
        input: {'isDone': false},
        now: now,
      );
      expect(result['completedAt'], isNull);
      expect(result['status'], 'overdue');
    },
  );
  test(
    'task update atomically saves progress and history and deduplicates retries',
    () async {
      ApiService.currentUser = {'uid': 'u', 'role': 'trainee'};
      db.documents['tasks/t'] = {
        'type': 'counter',
        'targetValue': 10,
        'title': 'Task',
        'assignMode': 'all',
      };
      db.documents['task_progress/p'] = {
        'taskId': 't',
        'userId': 'u',
        'currentValue': 0,
      };
      final input = {
        'progressId': 'p',
        'absoluteValue': 10,
        'note': 'done',
        'clientMutationId': 'm',
      };
      expect(await api.submitTaskProgressUpdate(input), isTrue);
      expect(db.documents['task_progress/p']?['currentValue'], 10);
      expect(db.documents['task_progress/p']?['percent'], 100);
      expect(db.documents['task_progress/p']?['status'], 'completed');
      expect(db.documents['task_progress/p/updates/m']?['note'], 'done');
      expect(db.documents['task_progress/p/updates/m']?['createdByUid'], 'u');
      expect(await api.submitTaskProgressUpdate(input), isTrue);
      expect(db.documents.keys.where((p) => p.contains('/updates/')).length, 1);
    },
  );
  test('failed task transaction commits neither summary nor history', () async {
    ApiService.currentUser = {'uid': 'u'};
    db.documents['tasks/t'] = {'type': 'boolean', 'assignMode': 'all'};
    db.documents['task_progress/p'] = {
      'taskId': 't',
      'userId': 'u',
      'isDone': false,
    };
    db.failCommit = true;
    expect(
      await api.submitTaskProgressUpdate({'progressId': 'p', 'isDone': true}),
      isFalse,
    );
    expect(db.documents['task_progress/p']?['isDone'], isFalse);
    expect(db.documents.keys.where((p) => p.contains('/updates/')), isEmpty);
  });
  test(
    'my tasks filters assignments and supplies a usable ID for first submission',
    () async {
      ApiService.currentUser = {'uid': 'u', 'role': 'trainee'};
      db.documents['tasks/t'] = {
        'isActive': true,
        'type': 'boolean',
        'assignMode': 'users',
        'assignUserIds': ['u'],
      };
      db.documents['tasks/other'] = {
        'isActive': true,
        'type': 'boolean',
        'assignMode': 'users',
        'assignUserIds': ['other'],
      };
      final tasks = await api.fetchMyTasks('u');
      expect(tasks.length, 1);
      final progress = tasks.single['progress'] as Map;
      expect(progress['id'], isNotEmpty);
      expect(
        await api.submitTaskProgressUpdate({
          'progressId': progress['id'],
          'taskId': 't',
          'isDone': true,
        }),
        isTrue,
      );
      final updated = await api.fetchMyTasks('u');
      expect(updated.single['progress']['status'], 'completed');
    },
  );
  test(
    'missing progress ID cannot report successful synchronization',
    () async {
      expect(await api.submitTaskProgressUpdate({'isDone': true}), isFalse);
      expect(
        await api.submitTaskProgressUpdateWithOfflineFallback({'isDone': true}),
        OfflineSubmitStatus.failed,
      );
      expect(
        await OfflineOutboxService.instance.getPendingMutations(),
        isEmpty,
      );
    },
  );
  test(
    'expired user lists retain offline fallback, then reflect server deletions',
    () async {
      db.documents['academy_users/u'] = {'role': 'trainee'};
      expect(await api.getUsers(), hasLength(1));
      now = now.add(const Duration(minutes: 6));
      db.error = StateError('offline');
      expect(await api.getUsers(), hasLength(1));
      db.error = null;
      db.documents.clear();
      expect(await api.getUsers(), isEmpty);
      expect(await api.getUsers(), isEmpty);
    },
  );
  test(
    'rounding never marks a counter complete before reaching its target',
    () {
      final fields = buildTaskProgressUpdate(
        task: {'type': 'counter', 'targetValue': 200},
        progress: {},
        input: {'absoluteValue': 199},
        now: now,
      );
      expect(fields['percent'], 99);
      expect(fields['status'], 'in_progress');
    },
  );
  test(
    'live task list receives progress changes after first submission',
    () async {
      ApiService.currentUser = {'uid': 'u', 'role': 'trainee'};
      db.documents['tasks/t'] = {
        'isActive': true,
        'type': 'boolean',
        'assignMode': 'all',
      };
      final events = <List<dynamic>>[];
      final subscription = api.streamMyTasks('u').listen(events.add);
      await Future<void>.delayed(Duration.zero);
      expect(events, isNotEmpty);
      final progressId = events.last.single['progress']['id'];
      expect(
        await api.submitTaskProgressUpdate({
          'progressId': progressId,
          'taskId': 't',
          'isDone': true,
        }),
        isTrue,
      );
      await Future<void>.delayed(Duration.zero);
      expect(events.last.single['progress']['status'], 'completed');
      await subscription.cancel();
    },
  );
}
