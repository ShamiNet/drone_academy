import 'dart:convert';
import 'dart:typed_data';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:drone_academy/models/app_backup.dart';
import 'package:drone_academy/services/backup_service.dart';
import 'package:drone_academy/services/api_service.dart';
import 'package:drone_academy/utils/admin_access.dart';
import 'package:drone_academy/utils/app_permissions.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'support/firebase_fakes.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late TestFirestore db;
  late Map<String, dynamic> actor;
  late BackupService service;
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    db = TestFirestore();
    actor = {'uid': 'owner', 'role': 'owner'};
    service = BackupService.forTesting(
      firestore: db,
      authorize: () async => actor,
      projectId: 'test-project',
    );
  });
  tearDown(() async {
    ApiService.currentUser = null;
    await db.changes.close();
  });
  AppBackup backup(
    String section,
    List<BackupRecord> records, {
    String project = 'test-project',
  }) => AppBackup(projectId: project, sections: {section: records});

  test(
    'legacy shared user backups cannot overwrite other applications or regrant old ownership',
    () {
      db.documents['users/shared'] = {'role': 'owner'};
      final old = backup('users', [
        BackupRecord('users/shared', {'role': 'owner'}),
      ]);
      expect(() => service.parse(old.toBytes()), throwsFormatException);
      expect(db.documents['users/shared']?['role'], 'owner');
      expect(db.documents.keys, ['users/shared']);
    },
  );
  test('error tools propagate read and deletion failures', () async {
    final api = ApiService.forTesting(auth: TestAuth(), firestore: db);
    db.documents['system_errors/qa'] = {'error': 'QA'};
    await api.deleteErrorLog('qa');
    expect(db.documents.containsKey('system_errors/qa'), false);
    db.error = StateError('permission denied');
    await expectLater(api.deleteErrorLog('qa'), throwsStateError);
    await expectLater(api.fetchSystemErrors(), throwsStateError);
  });

  test(
    'owner counters use actual collections and propagate read failures instead of zeroes',
    () async {
      db.documents['academy_users/a'] = {};
      db.documents['academy_users/b'] = {};
      db.documents['system_errors/error'] = {};
      db.documents['quizzes/quiz'] = {};
      final api = ApiService.forTesting(auth: TestAuth(), firestore: db);
      expect(await api.fetchOwnerControlSummary(), {
        'usersCount': 2,
        'errorsCount': 1,
        'quizzesCount': 1,
      });
      db.error = StateError('offline');
      await expectLater(api.fetchOwnerControlSummary(), throwsStateError);
    },
  );

  test(
    'brigade permissions only affect matching users, preserve unrelated flags and protect owners',
    () async {
      db.documents['academy_users/u'] = {'role': 'owner'};
      db.documents['academy_users/one'] = {
        'role': 'trainee',
        'affiliation': 'A',
        'permissions': {'canViewTasks': true, 'canViewQuizzes': false},
      };
      db.documents['academy_users/two'] = {
        'role': 'trainee',
        'affiliation': 'B',
        'permissions': {'canViewQuizzes': false},
      };
      db.documents['academy_users/admin'] = {
        'role': 'admin',
        'affiliation': 'A',
      };
      db.documents['academy_users/fixed-owner'] = {
        'role': 'trainee',
        'email': 'kloklop8@gmail.com',
        'affiliation': 'A',
      };
      final api = ApiService.forTesting(
        auth: TestAuth()..currentUser = TestUser('u'),
        firestore: db,
      );
      final result = await api.updateBulkPermissions(
        targetType: 'brigade',
        targetValue: 'A',
        includeAdmins: false,
        permissions: {'canViewQuizzes': true},
      );
      expect(result['updatedCount'], 1);
      expect(db.documents['academy_users/one']!['permissions'], {
        'canViewTasks': true,
        'canViewQuizzes': true,
      });
      expect(db.documents['academy_users/two']!['permissions'], {
        'canViewQuizzes': false,
      });
      expect(db.documents['academy_users/admin']!['permissions'], isNull);
      expect(db.documents['academy_users/fixed-owner']!['permissions'], isNull);
      await expectLater(
        api.updateBulkPermissions(
          targetType: 'unknown',
          includeAdmins: true,
          permissions: {'canViewTasks': true},
        ),
        throwsArgumentError,
      );
      db.documents['academy_users/u'] = {'role': 'admin'};
      await expectLater(
        api.updateBulkPermissions(
          targetType: 'all',
          includeAdmins: true,
          permissions: {'canViewTasks': true},
        ),
        throwsStateError,
      );
    },
  );

  test(
    'round trip preserves timestamps, blobs, references, nested values and type-like maps',
    () {
      final data = <String, dynamic>{
        'date': Timestamp(1730000000, 123456789),
        'geo': const GeoPoint(33.5, 36.3),
        'blob': Blob(Uint8List.fromList([0, 1, 255])),
        'ref': db.doc('trainings/one'),
        'nested': [
          {'t': 'timestamp', 's': 1, 'n': 2},
          null,
          true,
          12,
          2.5,
          double.infinity,
        ],
      };
      final loaded = service.parse(
        backup('trainings', [BackupRecord('trainings/one', data)]).toBytes(),
      );
      final result = loaded.sections['trainings']!.single.data;
      expect(result['date'], data['date']);
      expect(result['geo'], data['geo']);
      expect((result['blob'] as Blob).bytes, [0, 1, 255]);
      expect((result['ref'] as DocumentReference).path, 'trainings/one');
      expect(result['nested'], data['nested']);
    },
  );
  test('tampered and legacy files are rejected before any writes', () {
    final bytes = backup('organization', [
      const BackupRecord('org_nodes/x', {'title': 'Original'}),
    ]).toBytes();
    final raw = jsonDecode(utf8.decode(bytes));
    raw['projectId'] = 'tampered';
    expect(
      () => service.parse(utf8.encode(jsonEncode(raw))),
      throwsFormatException,
    );
    expect(
      () => service.parse(utf8.encode('{"users":[{"name":"Old"}]}')),
      throwsFormatException,
    );
    expect(db.documents, isEmpty);
  });
  test(
    'sections cannot smuggle paths into another collection or duplicate document IDs',
    () {
      expect(
        () => service.parse(
          backup('trainings', [
            const BackupRecord('academy_users/u', {'role': 'owner'}),
          ]).toBytes(),
        ),
        throwsFormatException,
      );
      expect(
        () => service.parse(
          backup('organization', [
            const BackupRecord('org_nodes/x', {}),
            const BackupRecord('org_nodes/x', {}),
          ]).toBytes(),
        ),
        throwsFormatException,
      );
      expect(
        () => service.parse(
          backup('organization', [
            const BackupRecord('org_nodes/x/unknown/y', {}),
          ]).toBytes(),
        ),
        throwsFormatException,
      );
    },
  );
  test(
    'export paginates and preserves parent and child document IDs',
    () async {
      for (var i = 0; i < 503; i++) {
        db.documents['trainings/t$i'] = {
          'title': 'T$i',
          'createdAt': Timestamp(100, 1),
        };
      }
      db.documents['trainings/t0/steps/step-original'] = {
        'order': 0,
        'title': 'Step',
      };
      final result = await service.exportSections({'trainings'});
      expect(result.count, 504);
      expect(
        result.sections['trainings']!.map((r) => r.path).toSet().length,
        504,
      );
      expect(
        result.sections['trainings']!.any(
          (r) => r.path == 'trainings/t0/steps/step-original',
        ),
        isTrue,
      );
      expect(service.parse(result.toBytes()).count, 504);
    },
  );
  test('task history subcollections are included in the backup', () async {
    db.documents['tasks/t'] = {'title': 'Task'};
    db.documents['task_progress/p'] = {'taskId': 't'};
    db.documents['task_progress/p/updates/u'] = {'percent': 100};
    final result = await service.exportSections({'tasks'});
    expect(result.sections['tasks']!.map((r) => r.path).toSet(), {
      'tasks/t',
      'task_progress/p',
      'task_progress/p/updates/u',
    });
  });
  test(
    'missing-only restore preserves existing records and never deletes unrelated records',
    () async {
      db.documents['org_nodes/existing'] = {'title': 'Current'};
      db.documents['org_nodes/unrelated'] = {'title': 'Keep'};
      final file = backup('organization', [
        const BackupRecord('org_nodes/existing', {'title': 'Old'}),
        const BackupRecord('org_nodes/new', {'title': 'New'}),
      ]);
      final plan = await service.preview(file, {
        'organization',
      }, RestoreMode.missingOnly);
      expect(plan.existing, 1);
      expect(plan.newRecords, 1);
      expect(plan.changes, 1);
      expect(plan.skipped, 1);
      expect(
        plan.safetyBackup.sections['organization']!.single.data['title'],
        'Current',
      );
      expect(await service.restore(plan), 1);
      expect(db.documents['org_nodes/existing']?['title'], 'Current');
      expect(db.documents['org_nodes/new']?['title'], 'New');
      expect(db.documents['org_nodes/unrelated']?['title'], 'Keep');
      final retry = await service.preview(file, {
        'organization',
      }, RestoreMode.missingOnly);
      expect(await service.restore(retry), 0);
      expect(db.documents.length, 3);
    },
  );
  for (final mode in [RestoreMode.merge, RestoreMode.replace]) {
    test('$mode restores the same ID and retains a pre-restore copy', () async {
      db.documents['org_nodes/x'] = {'title': 'Current', 'extra': 12};
      final plan = await service.preview(
        backup('organization', [
          const BackupRecord('org_nodes/x', {'title': 'Restored'}),
        ]),
        {'organization'},
        mode,
      );
      expect(plan.safetyBackup.sections['organization']!.single.data, {
        'title': 'Current',
        'extra': 12,
      });
      expect(await service.restore(plan), 1);
      expect(db.documents['org_nodes/x']?['title'], 'Restored');
      expect(
        db.documents['org_nodes/x']!.containsKey('extra'),
        mode == RestoreMode.merge,
      );
    });
  }
  test('a record modified after preview is protected from overwrite', () async {
    db.documents['org_nodes/x'] = {'title': 'Before'};
    final plan = await service.preview(
      backup('organization', [
        const BackupRecord('org_nodes/x', {'title': 'Backup'}),
      ]),
      {'organization'},
      RestoreMode.replace,
    );
    db.documents['org_nodes/x'] = {'title': 'Concurrent edit'};
    await expectLater(
      service.restore(plan),
      throwsA(isA<RestoreFailure>().having((e) => e.completed, 'completed', 0)),
    );
    expect(db.documents['org_nodes/x']?['title'], 'Concurrent edit');
  });
  test(
    'partial restore reports committed batches and can resume without duplication',
    () async {
      final file = backup(
        'organization',
        List.generate(205, (i) => BackupRecord('org_nodes/n$i', {'n': i})),
      );
      final plan = await service.preview(file, {
        'organization',
      }, RestoreMode.missingOnly);
      await expectLater(
        service.restore(
          plan,
          onProgress: (done, total) {
            if (done == 100) db.failCommit = true;
          },
        ),
        throwsA(
          isA<RestoreFailure>().having((e) => e.completed, 'completed', 100),
        ),
      );
      expect(db.documents.length, 100);
      db.failCommit = false;
      final retry = await service.preview(file, {
        'organization',
      }, RestoreMode.missingOnly);
      expect(retry.skipped, 100);
      expect(await service.restore(retry), 105);
      expect(db.documents.length, 205);
    },
  );
  test(
    'project mismatch and revoked or changed actor stop restoration',
    () async {
      final file = backup('organization', [
        const BackupRecord('org_nodes/x', {}),
      ]);
      await expectLater(
        service.preview(
          backup('organization', [], project: 'another-project'),
          {'organization'},
          RestoreMode.merge,
        ),
        throwsStateError,
      );
      final plan = await service.preview(file, {
        'organization',
      }, RestoreMode.replace);
      actor = {'uid': 'another', 'role': 'owner'};
      await expectLater(service.restore(plan), throwsA(isA<RestoreFailure>()));
      expect(db.documents, isEmpty);
      actor = {'uid': 'owner', 'role': 'trainee'};
      await expectLater(service.restore(plan), throwsA(isA<RestoreFailure>()));
      expect(db.documents, isEmpty);
    },
  );
  test(
    'admin cannot export or restore owner-only sections and trainee cannot export',
    () async {
      actor = {'uid': 'admin', 'role': 'admin'};
      await expectLater(service.exportSections({'users'}), throwsStateError);
      await expectLater(
        service.preview(backup('system', []), {'system'}, RestoreMode.replace),
        throwsStateError,
      );
      actor = {'uid': 'trainee', 'role': 'trainee'};
      await expectLater(
        service.exportSections({'trainings'}),
        throwsStateError,
      );
    },
  );
  test(
    'designated owner retains absolute access even when the profile role differs',
    () async {
      actor = {
        'uid': 'owner',
        'role': 'trainee',
        'email': AdminAccess.ownerEmail,
      };
      final result = await service.exportSections(
        BackupSection.all.map((s) => s.id).toSet(),
      );
      expect(result.sections.length, BackupSection.all.length);
      expect(
        AppPermissions.hasForUser(actor, AppPermissions.viewTasks),
        isTrue,
      );
    },
  );
  test('unauthorized AI calls never fabricate grades or create quizzes', () async {
    final api = ApiService.forTesting(
      auth: TestAuth()..currentUser = TestUser('u'),
      firestore: db,
    );
    await expectLater(
      api.getAiGradingForText(
        questionText: 'Q',
        traineeAnswer: 'Wrong',
        maxPoints: 10,
      ),
      throwsStateError,
    );
    await expectLater(
      api.sendAiAdminQuery(
        question: 'Create quiz',
        mode: 'add_quiz',
        scope: {},
      ),
      throwsStateError,
    );
    expect(db.documents, isEmpty);
  });
  test(
    'an editable profile email cannot impersonate the fixed owner in a session',
    () async {
      final auth = TestAuth()..currentUser = TestUser('u');
      db.documents['academy_users/u'] = {
        'role': 'trainee',
        'email': AdminAccess.ownerEmail,
      };
      final api = ApiService.forTesting(auth: auth, firestore: db);
      expect(await api.tryAutoLogin(), isTrue);
      expect(ApiService.currentUser?['email'], 'u@example.com');
      expect(AdminAccess.isOwner(ApiService.currentUser), isFalse);
    },
  );
  test(
    'new task is active by default and explicit inactive state is preserved',
    () async {
      final api = ApiService.forTesting(
        auth: TestAuth()..currentUser = TestUser('u'),
        firestore: db,
      );
      ApiService.currentUser = {'uid': 'a', 'role': 'admin'};
      expect(await api.addTask({'title': 'Active'}), isTrue);
      expect(
        await api.addTask({'title': 'Inactive', 'isActive': false}),
        isTrue,
      );
      final values = db.documents.entries
          .where((e) => e.key.startsWith('tasks/'))
          .map((e) => e.value)
          .toList();
      expect(
        values.where((v) => v['title'] == 'Active').single['isActive'],
        isTrue,
      );
      expect(
        values.where((v) => v['title'] == 'Inactive').single['isActive'],
        isFalse,
      );
    },
  );
}
